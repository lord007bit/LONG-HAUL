class_name CareerBot
extends RefCounted
## A scripted owner-driver for the Monte-Carlo balance runner
## (tools/balance) and the long-run tests. It plays only through commands:
## picks the best feasible job by estimated profit per hour, drives it with
## ContractAutopilot, maintains the truck, spends skill / attribute points,
## clicks through story dialogue, and deadheads to a busier town when the
## local board has nothing it can do. Deterministic for a given world seed.
##
## Real play time is modelled, not measured: driving game time / TIME_SCALE
## (1 real min = 20 game min, design §6.1) plus fixed real-time overheads
## per action (assumptions, listed below). Rest, loading and workshop time
## are time skips and cost only their overhead.

const TIME_SCALE: float = 20.0
## Real seconds per action (assumed): open/read a board, park + load at the
## pickup, park + dock at delivery, each drop, a rest stop, a workshop visit.
const REAL_S_BOARD: float = 45.0
const REAL_S_PICKUP: float = 75.0
const REAL_S_DELIVER: float = 75.0
const REAL_S_DROP: float = 45.0
const REAL_S_REST: float = 15.0
const REAL_S_WORKSHOP: float = 60.0
## Keep this much cash in hand (EMIs) before paying for optional service.
const CASH_RESERVE: int = 2500000
const SERVICE_BELOW: float = 0.45
const WORKSHOP_TIER: int = 2

## Skill priority (first allocatable wins); then any live node by id.
const SKILL_ORDER: Array[StringName] = [&"eco_driving", &"route_planning", &"smooth_operator", &"cargo_scheduling",
	&"preventive_maintenance", &"contract_negotiation", &"heavy_hauler", &"iron_body", &"brake_master"]
const ATTR_ORDER: Array[StringName] = [&"logistics", &"driving", &"endurance", &"negotiation", &"mechanical", &"business"]

var world: SimWorld
var real_s: float = 0.0
var deliveries: int = 0
var failed: int = 0
var deadheads: int = 0
## [real_s, game_seconds, cash, xp_total] after every action (net income per day).
var samples: Array[Array] = []
## Level -> real seconds when reached.
var level_at_s: Dictionary = {1: 0.0}
var log: Array[Dictionary] = []
## XP by source id (xp_gained events) and econ km driven, for the report.
var xp_sources: Dictionary = {}
var km: float = 0.0


func _init(p_world: SimWorld) -> void:
	world = p_world
	_sample()


func _sample() -> void:
	samples.append([real_s, world.clock.game_seconds, world.ledger.balance(&"cash"), world.profile.xp_total])


static func new_career(seed_value: int) -> CareerBot:
	var w: SimWorld = SimWorld.new(seed_value)
	w.execute(FleetCommands.SetupStarterCareer.new())
	w.execute(StoryCommands.StartStory.new())
	return CareerBot.new(w)


## Plays until `real_hours` of modelled play time (or `max_steps`).
func play(real_hours: float, max_steps: int = 5000) -> void:
	var steps: int = 0
	while real_s < real_hours * 3600.0 and steps < max_steps:
		steps += 1
		step()


## One decision: housekeeping, then one job (or a deadhead / wait).
func step() -> void:
	_story()
	_spend_points()
	_maintain()
	var t: FleetTruck = world.fleet.active()
	if t == null:
		return
	var place: StringName = t.location
	var r: SimResult = world.execute(ContractCommands.OpenJobBoard.new(place))
	real_s += REAL_S_BOARD
	var best: Contract = _pick(t, place) if r.ok else null
	if best == null:
		_deadhead(t, place)
		return
	var lv0: int = world.profile.level
	if not world.execute(ContractCommands.AcceptContract.new(best.id, t.id)).ok:
		_deadhead(t, place)
		return
	var s: Dictionary = ContractAutopilot.run(world, best.id)
	real_s += float(s["drive_s"]) / TIME_SCALE + REAL_S_PICKUP + REAL_S_DELIVER + REAL_S_DROP * float(best.drops.size()) \
		+ REAL_S_REST * float(s["rests"])
	_tally(s)
	if bool(s["ok"]):
		deliveries += 1
	else:
		failed += 1
	log.append({"id": String(best.id), "km": best.econ_km, "reward": best.reward, "pay": int(s.get("payment", 0)),
		"xp": int(s.get("xp", 0)), "ok": bool(s["ok"]), "real_s": real_s, "day": world.clock.day()})
	_mark(lv0)


func _mark(lv0: int) -> void:
	for l: int in range(lv0 + 1, world.profile.level + 1):
		level_at_s[l] = real_s
	_sample()


## Best eligible offer by estimated profit per game hour, if it can be
## reached and delivered before its deadline.
func _pick(t: FleetTruck, place: StringName) -> Contract:
	var best: Contract = null
	var best_score: float = -INF
	for c: Contract in world.contracts.offers(place):
		if c.expires_at <= world.clock.game_seconds:
			continue
		if not ContractRules.eligibility(world, c, t).is_empty():
			continue
		var empty_h: float = 0.0
		var empty_km: int = 0
		if c.origin_place != t.location:
			var er: RoadRoute = ContractRoutes.route(t.location, c.origin_place)
			if not er.found:
				continue
			empty_h = er.hours * ContractAutopilot.TIME_FACTOR
			empty_km = roundi(er.real_km)
		var load_h: float = ContractGenerator.loading_hours(c.cargo, c.cargo_class) * 2.0 + c.wait_h
		var loaded_h: float = c.route_hours * ContractAutopilot.TIME_FACTOR
		# Driving beyond ~9 h needs a sleep on the way.
		var rest_h: float = 8.0 * floorf((empty_h + loaded_h) / 9.0)
		if empty_h + loaded_h + load_h + rest_h > c.deadline_h * 0.95:
			continue
		var e: Dictionary = ContractViews.estimate(world, c, t)
		var empty_cost: float = float(empty_km) / ContractPricing.kmpl(&"icv", 0.0) * float(world.economy.diesel_paise(ContractRoutes.region_of(place)))
		var score: float = (float(e["profit"]) - empty_cost) / maxf(empty_h + loaded_h + load_h + rest_h + c.wait_h, 1.0)
		# The story's own loads come first, as the quest log directs.
		if c.has_tag(&"story"):
			score += 1e12
		elif world.story.advances_quest(c):
			score += 1e9
		if score > best_score:
			best_score = score
			best = c
	return best


## Drives empty to the nearest other town that has industries.
func _deadhead(t: FleetTruck, place: StringName) -> void:
	var cands: Array = []
	for p: StringName in hub_places():
		if p == place:
			continue
		var km: int = ContractRoutes.econ_km(place, p)
		if km > 0:
			cands.append([km, String(p)])
	if cands.is_empty():
		real_s += 60.0
		world.tick(6 * 3600)
		return
	cands.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]) or (int(a[0]) == int(b[0]) and String(a[1]) < String(b[1])))
	# Rotate among the three nearest so a bot does not ping-pong.
	var pick: Array = cands[deadheads % mini(3, cands.size())]
	deadheads += 1
	var s: Dictionary = ContractAutopilot.new_summary()
	ContractAutopilot.drive_leg(world, t, place, StringName(pick[1]), 0.0, s)
	_tally(s)
	real_s += float(s["drive_s"]) / TIME_SCALE + REAL_S_REST * float(s["rests"])
	_sample()


func _tally(s: Dictionary) -> void:
	km += float(s["km"])
	for e: SimEvent in s["events"]:
		if e.type == &"xp_gained":
			var src: String = String(e.payload.get("source", "?"))
			xp_sources[src] = int(xp_sources.get(src, 0)) + int(e.payload.get("amount", 0))


static func hub_places() -> Array[StringName]:
	var seen: Dictionary = {}
	for id: StringName in CareerData.shared().industry_ids():
		seen[StringName(CareerData.shared().industry(id)["place"])] = true
	var out: Array[StringName] = []
	for k: Variant in seen.keys():
		out.append(k as StringName)
	return SimSort.by_text(out)


func _story() -> void:
	var guard: int = 0
	while not world.story.dialogue.is_empty() and guard < 40:
		guard += 1
		var choice: int = -1
		for ch: Variant in StoryViews.dialogue_vm(world).get("choices", []):
			if bool((ch as Dictionary)["enabled"]):
				choice = int((ch as Dictionary)["index"])
				break
		if not world.execute(StoryCommands.AdvanceDialogue.new(choice)).ok:
			break


func _spend_points() -> void:
	var p: RpgProfile = world.profile
	var guard: int = 0
	while p.skill_points > 0 and guard < 20:
		guard += 1
		var target: StringName = &""
		for id: StringName in SKILL_ORDER:
			if RpgRules.allocate_problem(p, id).is_empty():
				target = id
				break
		if target == &"":
			for id: StringName in CareerData.shared().node_ids():
				if int(CareerData.shared().node(id).get("stage", RpgRules.LIVE_STAGE)) <= RpgRules.LIVE_STAGE and RpgRules.allocate_problem(p, id).is_empty():
					target = id
					break
		if target == &"" or not world.execute(RpgCommands.AllocateSkill.new(target)).ok:
			break
	guard = 0
	while p.attr_points > 0 and guard < 12:
		guard += 1
		var done: bool = false
		for a: StringName in ATTR_ORDER:
			if world.execute(RpgCommands.AllocateAttribute.new(a)).ok:
				done = true
				break
		if not done:
			break


## Repairs failures (inspect + repair at a tier-2 garage) and services the
## truck when it is worn and cash allows.
func _maintain() -> void:
	var t: FleetTruck = world.fleet.active()
	if t == null:
		return
	var cat: TruckCatalog = TruckCatalog.shared()
	if not t.condition.failures.is_empty():
		world.execute(FleetCommands.InspectTruck.new(t.id, WORKSHOP_TIER))
		var comps: Array[StringName] = []
		for c: Variant in t.condition.failures.keys():
			comps.append(c as StringName)
		for c: StringName in SimSort.by_text(comps):
			world.execute(FleetCommands.RepairComponent.new(t.id, c, WORKSHOP_TIER, false))
		real_s += REAL_S_WORKSHOP
	if t.condition.overall() < SERVICE_BELOW:
		var cost: int = FleetCommands.full_service_cost(world, cat, WORKSHOP_TIER)
		if world.credit.available(world) - cost >= CASH_RESERVE:    # servicing may use the bank's line
			if world.execute(FleetCommands.FullService.new(t.id, WORKSHOP_TIER)).ok:
				real_s += REAL_S_WORKSHOP


## Net cash change per game day between two modelled real-time points
## (cash after EMIs, fuel, tolls, food, repairs; the start counts from the
## new career).
func net_per_game_day(from_real_h: float, to_real_h: float) -> float:
	var a: Array = _sample_at(from_real_h * 3600.0)
	var b: Array = _sample_at(to_real_h * 3600.0)
	var days: float = (float(b[1]) - float(a[1])) / float(SimClock.SECONDS_PER_DAY)
	return float(int(b[2]) - int(a[2])) / maxf(days, 0.25)


## XP total at a modelled real-time point.
func xp_at(real_h: float) -> int:
	return int(_sample_at(real_h * 3600.0)[3])


## Last sample at or before real second `t`: [real_s, game_seconds, cash, xp].
func _sample_at(t: float) -> Array:
	var out: Array = samples[0]
	for smp: Array in samples:
		if float(smp[0]) <= t:
			out = smp
	return out
