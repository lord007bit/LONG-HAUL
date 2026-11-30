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
## Growth purchases leave this many months of obligations (EMIs, salaries,
## leases) in cash, plus the CareerBot reserve, like a careful owner would.
const RESERVE_MONTHS: float = 2.0
const MIN_PAYLOAD_KG: float = 5000.0
const GENERAL_BODIES: Array[String] = ["open_highside", "half_body", "container"]
## Cash on top of overdue instalments the bot wants after a missed EMI
## (a fuel float so the next bill is not missed too).
const RESCUE_BUFFER: int = 3000000
## Overdraft (paise) worth refinancing with a working-capital loan.
const OD_REFINANCE_MIN: int = 5_000_000

var policy: Dictionary = {}
var ending_goal: StringName = &"merge"
var choices_made: Dictionary = {}
var _skip: Dictionary = {}
var _target_place: StringName = &""
var _target_steps: int = 0
## Set when play cannot continue (no truck and no money for one).
var stuck: bool = false
## Trucks sold / working-capital loans taken to cover missed instalments.
var rescues: int = 0
var loans_taken: int = 0
## Optional observer: called with StoryViews.dialogue_vm before each dialogue
## node is answered (the Hindi playthrough test renders every line seen).
var on_dialogue_node: Callable = Callable()


static func new_campaign(seed_value: int, ending: StringName = &"merge") -> CampaignBot:
	var w: SimWorld = SimWorld.new(seed_value)
	w.execute(FleetCommands.SetupStarterCareer.new())
	w.execute(StoryCommands.StartStory.new())
	var b: CampaignBot = CampaignBot.new(w)
	b.ending_goal = ending
	b.policy = POLICIES.get(ending, {})
	return b


func finished() -> bool:
	return world.story.ending != "" or stuck


## Plays until the campaign ends or `real_hours` of modelled play pass. Stops
## as stuck when modelled time stops moving (nothing left to drive).
func play_campaign(real_hours: float, max_steps: int = 20000) -> void:
	var steps: int = 0
	var idle: int = 0
	while not finished() and real_s < real_hours * 3600.0 and steps < max_steps:
		steps += 1
		var before: float = real_s
		var day0: int = world.clock.game_seconds
		step()
		idle = idle + 1 if real_s == before and world.clock.game_seconds == day0 else 0
		if idle > 40:
			stuck = true
	_story()


func step() -> void:
	_story()
	if world.fleet.trucks.is_empty():
		_buy_used_truck(true)
	_rescue()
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
		if on_dialogue_node.is_valid():
			on_dialogue_node.call(d)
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


## Cash net of the overdraft: what the bot really has to spend.
func _cash() -> int:
	return CreditLine.net_cash(world)


## Cash a growth purchase must leave behind: the CareerBot reserve plus
## RESERVE_MONTHS of loan instalments, salaries and depot leases.
func _growth_reserve(extra_month: int = 0) -> int:
	var month: int = extra_month
	for l: Variant in world.fleet.loans.values():
		month += (l as TruckLoan).emi_paise
	for d: Driver in world.business.drivers.values():
		month += d.salary_month_paise
	for id: StringName in world.business.depots.ids():
		if not bool(world.business.depots.get_depot(id).get("owned", false)):
			month += DepotRules.lease_day_paise(id) * SimClock.DAYS_PER_MONTH
	return CASH_RESERVE + int(float(month) * RESERVE_MONTHS)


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
		var best_u: StringName = &""
		var best_cost: int = 0
		for u: StringName in cat.upgrade_ids():
			var cost: int = FleetPricing.upgrade_cost(cat, t.model, u)
			if t.upgrade_problem(cat, u) == &"" and (best_u == &"" or cost < best_cost):
				best_u = u
				best_cost = cost
		if best_u != &"":
			world.execute(FleetCommands.InstallUpgrade.new(t.id, best_u))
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
		_lease_depot()
	if _active("ch5_academy"):
		for d: Driver in world.business.drivers.values():
			if d.status == Driver.IDLE and world.business.trip_for_truck(d.truck) == null:
				_fund(BusinessRules.course_cost(world, COURSE))
				if world.execute(BusinessCommands.TrainDriver.new(d.id, COURSE)).ok:
					break
	_assign_drivers()


func _most_worn(t: FleetTruck) -> StringName:
	var worst: StringName = VehicleCondition.COMPONENTS[0]
	for c: StringName in VehicleCondition.COMPONENTS:
		if t.condition.get_c(c) < t.condition.get_c(worst):
			worst = c
	return worst


## Missed instalments: pay them when the cash is there; otherwise borrow
## working capital, and only then sell the newest truck that is not the
## player's own (business-economy §11: other assets go before the original
## truck), so the bank never repossesses the fleet.
func _rescue() -> void:
	# Pay any missed instalment as soon as the cash is there (resets the
	# bank's three-strikes count).
	for l: Variant in world.fleet.loans.values():
		var tl: TruckLoan = l
		if tl.arrears_paise > 0 and world.credit.available(world) >= tl.arrears_paise:
			world.execute(FleetCommands.PayArrears.new(tl.id))
		elif world.fleet.repossession_held(tl):
			# The bank is waiting for a decision on the original truck: keep
			# it on worse terms (business-economy §11).
			world.execute(FleetCommands.RestructureLoan.new(tl.id))
	var owed: int = 0
	for l: Variant in world.fleet.loans.values():
		if (l as TruckLoan).missed > 0:
			owed += (l as TruckLoan).arrears_paise + (l as TruckLoan).emi_paise
	if owed == 0:
		_refinance_overdraft()
		return
	if _cash() >= owed + RESCUE_BUFFER:
		return
	# First a working-capital loan (cash for the arrears and a fuel float),
	# then, if the bank says no, a truck sale.
	if world.business.registered:
		var want: int = owed + 2 * RESCUE_BUFFER - _cash()
		var top: int = BusinessLoans.limit(world, &"working_capital")
		var step_p: int = 500000
		var amount: int = mini(maxi(int(ceil(float(want) / float(step_p))) * step_p, 2500000), top / step_p * step_p)
		if amount > 0 and world.execute(BusinessCommands.TakeLoan.new(&"working_capital", amount, 12)).ok:
			loans_taken += 1
			return
	if _cash() >= owed or world.fleet.trucks.size() <= 1:
		return
	var ids: Array[StringName] = world.fleet.truck_ids()
	for i: int in range(ids.size() - 1, -1, -1):
		if ids[i] == world.fleet.active_truck or ids[i] == ids[0]:
			continue
		if world.execute(FleetCommands.SellTruck.new(ids[i])).ok:
			rescues += 1
			return


## A company living on the bank's overdraft swaps it for a cheaper-to-plan
## 12-month working-capital loan (as an owner refinances a CC account that
## has turned into hard-core borrowing), so growth decisions see real cash.
func _refinance_overdraft() -> void:
	var od: int = CreditLine.drawn(world)
	if od < OD_REFINANCE_MIN or _cash() >= 0 or not world.business.registered:
		return
	var step_p: int = 500000
	var top: int = BusinessLoans.limit(world, &"working_capital") / step_p * step_p
	var amount: int = mini(int(ceil(float(od + 2 * RESCUE_BUFFER) / float(step_p))) * step_p, top)
	if amount >= OD_REFINANCE_MIN and world.execute(BusinessCommands.TakeLoan.new(&"working_capital", amount, 12)).ok:
		loans_taken += 1


## Story spending the company cannot put on the overdraft (training, a
## depot lease): borrow working capital for it when the cash is not there.
func _fund(amount: int) -> void:
	if world.ledger.balance(&"cash") >= amount + CASH_RESERVE or not world.business.registered:
		return
	var step_p: int = 500000
	var need: int = amount + CASH_RESERVE + CreditLine.drawn(world) - world.ledger.balance(&"cash")
	var top: int = BusinessLoans.limit(world, &"working_capital") / step_p * step_p
	var loan: int = mini(maxi(int(ceil(float(need) / float(step_p))) * step_p, BusinessLoans.min_paise(&"working_capital")), top)
	if loan > 0 and world.execute(BusinessCommands.TakeLoan.new(&"working_capital", loan, 12)).ok:
		loans_taken += 1


## Leases the cheapest depot the company may open.
func _lease_depot() -> void:
	var best: StringName = &""
	for id: StringName in BusinessData.shared().depot_ids():
		if not DepotRules.region_allowed(world, id):
			continue
		if best == &"" or DepotRules.lease_day_paise(id) < DepotRules.lease_day_paise(best):
			best = id
	if best == &"":
		return
	# A lease is a small running cost (no loan): the basic reserve and a
	# second month in hand are enough.
	var month: int = DepotRules.lease_day_paise(best) * SimClock.DAYS_PER_MONTH
	if _cash() - month < CASH_RESERVE + month:
		_fund(2 * month)
	if _cash() - month >= CASH_RESERVE + month or world.ledger.balance(&"cash") >= 2 * month + CASH_RESERVE:
		world.execute(BusinessCommands.AcquireDepot.new(best, false))


func _buy_used_truck(replace: bool = false) -> void:
	var cat: TruckCatalog = TruckCatalog.shared()
	for dealer: StringName in FleetState.DEALERS:
		# The cheapest truck that carries at least the starter's payload (a
		# company truck has to earn its EMI on real loads).
		# A truck the story set aside comes first; otherwise general-purpose
		# bodies only (a tipper or tanker finds few loads).
		var best: Dictionary = {}
		for item: Variant in world.fleet.dealer_listings(dealer):
			var it: Dictionary = item
			if it.has("story"):
				best = it
				break
			if cat.spec(StringName(it["model"])).max_payload_kg() < MIN_PAYLOAD_KG or not GENERAL_BODIES.has(String(it.get("body", ""))):
				continue
			if best.is_empty() or int(it["price"]) < int(best["price"]):
				best = it
		if best.is_empty():
			continue
		var price: int = int(best["price"])
		var tenure: int = int((cat.finance()["tenures_months"] as Array).back())
		var down: int = FleetPricing.min_down_paise(cat, price, true)
		var emi: int = FleetPricing.emi(price - down, roundi(float(cat.finance()["used_apr"]) * 10000.0), tenure)
		if _cash() - down < (CASH_RESERVE / 4 if replace else _growth_reserve(emi)):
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
		# The truck's own town first, then the boards of the nearest hubs (the
		# driver runs empty to the pickup).
		var places: Array[StringName] = [t.location]
		for h: StringName in _near_hubs(t.location):
			if not places.has(h):
				places.append(h)
		var sent: bool = false
		for place: StringName in places:
			world.execute(ContractCommands.OpenJobBoard.new(place))
			for c: Contract in world.contracts.offers(place):
				if c.expires_at <= world.clock.game_seconds or c.has_tag(&"story"):
					continue
				if FleetSim.dispatch_problem(world, c, t, d).is_empty() and world.execute(BusinessCommands.DispatchContract.new(c.id, tid, d.id)).ok:
					sent = true
					break
			if sent:
				break


## The two hubs nearest a place by road.
func _near_hubs(place: StringName) -> Array[StringName]:
	var hubs: Array[StringName] = CareerBot.hub_places()
	var near: Array[StringName] = []
	for _i: int in 2:
		var best: StringName = &""
		var best_km: float = INF
		for h: StringName in hubs:
			var km_h: float = ContractRoutes.econ_km(place, h)
			if h != place and not near.has(h) and km_h > 0.0 and km_h < best_km:
				best = h
				best_km = km_h
		if best != &"":
			near.append(best)
	return near
