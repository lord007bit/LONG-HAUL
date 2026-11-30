class_name CampaignBot
extends CareerBot
## Full-campaign autopilot (Stage 6, B6): a CareerBot that follows the quest
## journal like a player would. It answers dialogue by a scripted choice
## policy (one per ending), drives to the journal's targets (leads waiting in
## a town, story loads waiting on a board), and grows the company when the
## story asks for it (registration, an upgrade, a second truck with Sandy at
## the wheel, a depot, training, company deliveries). Plays only through
## commands; deterministic for a seed and policy.

## Choice per dialogue id, by ending. Unlisted dialogues take the first
## choice whose conditions hold.
const POLICIES: Dictionary = {
	&"merge": {},
	&"independent": {"ch1_patil": 1, "ch6_final": 1},
	&"patil": {"ch1_patil": 1, "ch3_confront": 1, "ch6_final": 2},
}
const COURSE: StringName = &"defensive"
## Company trucks the bot keeps for the tender (player truck + this many).
const FLEET_TRUCKS: int = 2

var policy: Dictionary = {}
var ending_goal: StringName = &"merge"
var choices_made: Dictionary = {}
var _skip: Dictionary = {}
var _target_place: StringName = &""
var _target_steps: int = 0


static func new_campaign(seed_value: int, ending: StringName = &"merge") -> CampaignBot:
	var w: SimWorld = SimWorld.new(seed_value)
	w.execute(FleetCommands.SetupStarterCareer.new())
	w.execute(StoryCommands.StartStory.new())
	var b: CampaignBot = CampaignBot.new(w)
	b.ending_goal = ending
	b.policy = POLICIES.get(ending, {})
	return b


func finished() -> bool:
	return world.story.ending != ""


## Plays until the campaign ends or `real_hours` of modelled play pass.
func play_campaign(real_hours: float, max_steps: int = 20000) -> void:
	var steps: int = 0
	while not finished() and real_s < real_hours * 3600.0 and steps < max_steps:
		steps += 1
		step()
	_story()


func step() -> void:
	_story()
	_grow()
	_dispatch_fleet()
	var t: FleetTruck = world.fleet.active()
	if t != null:
		var goal: StringName = _goal_place()
		if goal != &"" and goal != t.location:
			_drive_to(t, goal)
			_story()
	super.step()


func _story() -> void:
	var guard: int = 0
	while not world.story.dialogue.is_empty() and guard < 60:
		guard += 1
		var did: String = String(world.story.dialogue.get("id", ""))
		var d: Dictionary = StoryViews.dialogue_vm(world)
		var choice: int = -1
		var choices: Array = d.get("choices", [])
		if not choices.is_empty():
			choice = -1
			var want: int = int(policy.get(did, -1))
			if want >= 0 and want < choices.size() and bool((choices[want] as Dictionary)["enabled"]):
				choice = want
			else:
				for ch: Variant in choices:
					if bool((ch as Dictionary)["enabled"]):
						choice = int((ch as Dictionary)["index"])
						break
			choices_made[did] = choice
		if not world.execute(StoryCommands.AdvanceDialogue.new(choice)).ok:
			break


## The first main-quest target (a lead town or a story load's pickup town).
## A target that stays put for many steps (an offer the truck cannot take)
## is skipped so the bot keeps earning.
func _goal_place() -> StringName:
	for tg: Dictionary in world.story.targets(world):
		var qid: StringName = StringName(tg["quest"])
		if String(CareerData.shared().quest(qid).get("kind", "main")) != "main":
			continue
		var key: String = String(tg.get("contract", tg["quest"]))
		if _skip.has(key):
			continue
		var place: StringName = StringName(tg["place"])
		if place == _target_place:
			_target_steps += 1
			if _target_steps > 6:
				_skip[key] = true
				_target_steps = 0
				continue
		else:
			_target_place = place
			_target_steps = 0
		return place
	return &""


func _drive_to(t: FleetTruck, place: StringName) -> void:
	if ContractRoutes.econ_km(t.location, place) <= 0:
		return
	var s: Dictionary = ContractAutopilot.new_summary()
	ContractAutopilot.drive_leg(world, t, t.location, place, 0.0, s)
	_tally(s)
	real_s += float(s["drive_s"]) / TIME_SCALE + REAL_S_REST * float(s["rests"])
	_sample()


## Story loads that advance a main quest go first, even when the deadline
## estimate is tight; otherwise the CareerBot's profit pick.
func _pick(t: FleetTruck, place: StringName) -> Contract:
	for c: Contract in world.contracts.offers(place):
		if c.expires_at <= world.clock.game_seconds or not c.has_tag(&"story") or not world.story.advances_quest(c):
			continue
		if ContractRules.eligibility(world, c, t).is_empty():
			return c
	return super._pick(t, place)


func _active(q: String) -> bool:
	return world.story.quest_state(StringName(q)) == StoryState.ACTIVE


func _cash() -> int:
	return world.ledger.balance(&"cash")


## Company growth as the story asks for it.
func _grow() -> void:
	var t: FleetTruck = world.fleet.active()
	var co: Dictionary = BusinessData.shared().company()
	if not world.business.registered and world.profile.level >= int(co["registration_min_level"]) \
			and _cash() > int(co["registration_fee_inr"]) * 100 + CASH_RESERVE:
		world.execute(BusinessCommands.RegisterCompany.new())
	if t != null and _active("ch1_anwars_garage"):
		world.execute(FleetCommands.InspectTruck.new(t.id, WORKSHOP_TIER))
		world.execute(FleetCommands.RepairComponent.new(t.id, _most_worn(t), WORKSHOP_TIER, false))
	if t != null and _active("ch2_upgrade"):
		var cat: TruckCatalog = TruckCatalog.shared()
		var ids: Array[StringName] = cat.upgrade_ids()
		ids.sort_custom(func(a: StringName, b: StringName) -> bool:
			return FleetPricing.upgrade_cost(cat, t.model, a) < FleetPricing.upgrade_cost(cat, t.model, b))
		for u: StringName in ids:
			if t.upgrade_problem(cat, u) == &"" and world.execute(FleetCommands.InstallUpgrade.new(t.id, u)).ok:
				break
	var want_trucks: int = 0
	if world.story.quest_state(&"ch4_second_truck") != StoryState.LOCKED:
		want_trucks = 2
	if world.story.quest_state(&"ch6_tender") == StoryState.ACTIVE:
		want_trucks = 1 + FLEET_TRUCKS
	if world.fleet.trucks.size() < want_trucks:
		_buy_used_truck()
	if world.business.registered and world.fleet.trucks.size() > 1 and world.business.drivers.size() < world.fleet.trucks.size() - 1 \
			and world.story.flag("driver_sandy") == 1:
		_hire_driver()
	if world.business.registered and world.business.depots.depots.is_empty() and world.story.quest_state(&"ch5_depot") == StoryState.ACTIVE:
		for id: StringName in BusinessData.shared().depot_ids():
			if world.execute(BusinessCommands.AcquireDepot.new(id, false)).ok:
				break
	if _active("ch5_academy"):
		for d: Driver in world.business.drivers.values():
			if d.status == Driver.IDLE and world.business.trip_for_truck(d.truck) == null:
				if world.execute(BusinessCommands.TrainDriver.new(d.id, COURSE)).ok:
					break
	_assign_drivers()


func _most_worn(t: FleetTruck) -> StringName:
	var worst: StringName = VehicleCondition.COMPONENTS[0]
	for c: StringName in VehicleCondition.COMPONENTS:
		if t.condition.get_c(c) < t.condition.get_c(worst):
			worst = c
	return worst


func _buy_used_truck() -> void:
	var cat: TruckCatalog = TruckCatalog.shared()
	for dealer: StringName in FleetState.DEALERS:
		var best: Dictionary = {}
		for item: Variant in world.fleet.dealer_listings(dealer):
			var it: Dictionary = item
			if best.is_empty() or int(it["price"]) < int(best["price"]):
				best = it
		if best.is_empty():
			continue
		var price: int = int(best["price"])
		var tenure: int = int((cat.finance()["tenures_months"] as Array).back())
		var down: int = FleetPricing.min_down_paise(cat, price, true)
		if _cash() - down < CASH_RESERVE / 2:
			continue
		if world.execute(FleetCommands.BuyUsedTruck.new(dealer, int(best["listing"]), down, tenure)).ok:
			return


func _hire_driver() -> void:
	for place: StringName in BusinessRules.candidate_places():
		if not world.execute(BusinessCommands.OpenRecruitment.new(place)).ok:
			continue
		for c: Driver in (world.business.candidates.get(place, []) as Array).duplicate():
			if world.execute(BusinessCommands.HireDriver.new(place, c.id)).ok:
				return


## Every idle driver without a truck takes a company truck that is not the
## player's.
func _assign_drivers() -> void:
	var active_id: StringName = world.fleet.active_truck
	for d: Driver in world.business.drivers.values():
		if d.truck != &"" or d.status != Driver.IDLE:
			continue
		for tid: StringName in world.fleet.truck_ids():
			if tid == active_id or world.business.driver_for_truck(tid) != null:
				continue
			world.execute(BusinessCommands.AssignDriver.new(d.id, tid))
			break


## Dispatches every idle company truck on the best offer at its location.
func _dispatch_fleet() -> void:
	var act: FleetTruck = world.fleet.active()
	for tid: StringName in world.fleet.truck_ids():
		if act != null and tid == act.id:
			continue
		var d: Driver = world.business.driver_for_truck(tid)
		if d == null or d.status != Driver.IDLE or world.business.trip_for_truck(tid) != null:
			continue
		var t: FleetTruck = world.fleet.truck(tid)
		if not t.condition.failures.is_empty():
			world.execute(FleetCommands.InspectTruck.new(tid, WORKSHOP_TIER))
			for c: Variant in t.condition.failures.keys():
				world.execute(FleetCommands.RepairComponent.new(tid, c as StringName, WORKSHOP_TIER, false))
		world.execute(ContractCommands.OpenJobBoard.new(t.location))
		for c: Contract in world.contracts.offers(t.location):
			if c.expires_at <= world.clock.game_seconds or c.has_tag(&"story"):
				continue
			if FleetSim.dispatch_problem(world, c, t, d).is_empty() and world.execute(BusinessCommands.DispatchContract.new(c.id, tid, d.id)).ok:
				break
