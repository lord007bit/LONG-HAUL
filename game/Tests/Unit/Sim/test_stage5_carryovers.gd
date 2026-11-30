extends GutTest
## Stage 4 carry-overs fixed in Stage 5: the "cheapest" route planner mode,
## a job on every town board, deadline realism and the wear retune.

const PAIRS: Array = [[&"dharashiv", &"vashi"], [&"pune", &"nashik"], [&"solapur", &"hyderabad"], [&"kolhapur", &"jnpa"],
	[&"latur", &"bhiwandi"], [&"nagpur", &"jalgaon"], [&"ahmedabad", &"hazira"], [&"beed", &"chakan"]]


func _cost(r: RoadRoute) -> float:
	return r.real_km * RoadRouter.COST_DIESEL_PAISE_PER_KM + float(_tolls(r)) + r.hours * RoadRouter.COST_TIME_PAISE_PER_H


func _tolls(r: RoadRoute) -> int:
	var t: int = 0
	for sid: int in r.segments:
		t += int(ContractRoutes.router().toll_by_segment.get(sid, 0))
	return t


# --- carry-over 7: cheapest planner mode ------------------------------------------

func test_cheapest_route_never_costs_more_than_fastest_or_shortest() -> void:
	var differs: int = 0
	for pr: Array in PAIRS:
		var fast: RoadRoute = ContractRoutes.route(pr[0], pr[1], &"fastest")
		var short: RoadRoute = ContractRoutes.route(pr[0], pr[1], &"shortest")
		var cheap: RoadRoute = ContractRoutes.route(pr[0], pr[1], &"cheapest")
		assert_true(fast.found and short.found and cheap.found, "%s-%s routed" % pr)
		# Dijkstra on the cost metric: optimal up to rounding of the per-segment sums.
		assert_true(_cost(cheap) <= _cost(fast) + 1.0, "%s-%s cheapest <= fastest (%d vs %d)" % [pr[0], pr[1], _cost(cheap), _cost(fast)])
		assert_true(_cost(cheap) <= _cost(short) + 1.0, "%s-%s cheapest <= shortest" % pr)
		if cheap.segments != fast.segments:
			differs += 1
	gut.p("cheapest differs from fastest on %d of %d pairs" % [differs, PAIRS.size()])


func test_cheapest_mode_is_offered_at_route_planning_2() -> void:
	var w: SimWorld = SimWorld.new(77)
	w.execute(FleetCommands.SetupStarterCareer.new())
	assert_false(DriveAids.planner_modes(w.profile).has(&"cheapest"))
	w.profile.skills[&"route_planning"] = 2
	assert_true(DriveAids.planner_modes(w.profile).has(&"cheapest"), "rank 2 opens the cheapest mode")


# --- carry-over 2: a job on every board ---------------------------------------------

func _fit_count(w: SimWorld, place: StringName) -> int:
	w.contracts.refresh_board(w, place)
	var n: int = 0
	for c: Contract in w.contracts.offers(place):
		if ContractRules.eligibility(w, c, w.fleet.active()).is_empty():
			n += 1
	return n


func test_every_board_has_a_job_the_truck_can_take() -> void:
	# Level 4 opens long-haul loads; every board then lists at least one
	# load the starter truck may take (from its own shippers or, when they
	# only ship gated cargo, a pickup in a town within NEARBY_PICKUP_KM).
	var empty: Array[String] = []
	for s: int in 12:
		var w: SimWorld = SimWorld.new(1000 + s * 7)
		w.execute(FleetCommands.SetupStarterCareer.new())
		w.profile.level = 4
		for p: StringName in BusinessRules.board_places():
			if _fit_count(w, p) == 0:
				empty.append("%s (seed %d)" % [p, 1000 + s * 7])
	assert_eq(empty, [] as Array[String], "boards without a takeable job")


func test_home_region_boards_have_jobs_at_level_1() -> void:
	var empty: Array[String] = []
	for s: int in 12:
		var w: SimWorld = SimWorld.new(2000 + s * 11)
		w.execute(FleetCommands.SetupStarterCareer.new())
		for p: StringName in BusinessRules.board_places():
			if [&"marathwada", &"desh", &"konkan"].has(ContractRoutes.region_of(p)) and _fit_count(w, p) == 0:
				empty.append("%s (seed %d)" % [p, 2000 + s * 11])
	assert_eq(empty, [] as Array[String], "a level-1 career never stalls at home")


func test_morbi_lists_a_nearby_pickup() -> void:
	# Morbi only ships fragile tiles (tier 2); with tier 1 its board offers a
	# load from a nearby port instead of nothing.
	var w: SimWorld = SimWorld.new(1000)
	w.execute(FleetCommands.SetupStarterCareer.new())
	w.profile.level = 4
	assert_gt(_fit_count(w, &"morbi"), 0)
	var origins: Dictionary = {}
	for c: Contract in w.contracts.offers(&"morbi"):
		if ContractRules.eligibility(w, c, w.fleet.active()).is_empty():
			origins[c.origin_place] = true
	for o: Variant in origins:
		assert_true(StringName(o) == &"morbi" or ContractRoutes.econ_km(&"morbi", StringName(o)) <= ContractState.NEARBY_PICKUP_KM)


func test_nearby_pickup_is_collected_in_the_other_town_and_delivered() -> void:
	var w: SimWorld = SimWorld.new(1000)
	w.execute(FleetCommands.SetupStarterCareer.new())
	w.profile.level = 4
	var t: FleetTruck = w.fleet.active()
	t.location = &"morbi"
	w.execute(ContractCommands.OpenJobBoard.new(&"morbi"))
	var pick: Contract = null
	for c: Contract in w.contracts.offers(&"morbi"):
		if c.origin_place != &"morbi" and ContractRules.eligibility(w, c, t).is_empty():
			pick = c
			break
	assert_not_null(pick, "Morbi's board has a load picked up elsewhere")
	if pick == null:
		return
	var origin: StringName = pick.origin_place
	assert_true(w.execute(ContractCommands.AcceptContract.new(pick.id)).ok, "accepted at Morbi")
	var c2: Contract = w.contracts.get_active(pick.id)
	assert_eq(ContractViews.next_step(c2)["place"], origin, "first step: drive to the pickup town")
	assert_false(w.execute(ContractCommands.PickUpCargo.new(c2.id, &"morbi")).ok, "cannot load at Morbi")
	var s: Dictionary = ContractAutopilot.run(w, c2.id)
	assert_true(bool(s.get("ok", false)), "autopilot drives empty to %s, loads, delivers" % origin)
	assert_null(w.contracts.get_active(c2.id), "delivered")
	assert_eq(t.location, c2.dest_place, "the truck ends at the consignee")
	var paid: int = 0
	for e: SimEvent in s["events"]:
		if e.type == &"contract_completed":
			paid = int(e.payload.get("payment", 0))
	assert_gt(paid, 0, "the consignee pays")
	assert_gt(float(s["km"]), float(ContractRoutes.econ_km(origin, c2.dest_place)) * 0.9, "includes the empty run")
	assert_eq(w.ledger.trial_balance_difference(), 0)


# --- carry-over 4: wear over 4,000 km ------------------------------------------------

func test_wear_over_4000_km_is_noticeable() -> void:
	var v: VehicleCondition = VehicleCondition.new()
	var wi: VehicleCondition.WearInput = VehicleCondition.WearInput.new()
	wi.km = 4000.0
	wi.road_roughness = 1.0
	wi.overload_ratio = 1.0
	v.apply(wi, null)
	# Brakes and tyres lose ~7 % in 4,000 nominal km (a set lasts ~50,000 km
	# to the 10 % service threshold band); engine about 2.5 %.
	assert_between(1.0 - v.get_c(&"brakes"), 0.06, 0.09, "brakes")
	assert_between(1.0 - v.get_c(&"tyres"), 0.06, 0.09, "tyres")
	assert_between(1.0 - v.get_c(&"engine"), 0.02, 0.03, "engine")


# --- carry-over 3: deadlines allow for the legal rest stops -----------------------

## Stage 4 probes saw payouts near the 50 % late cap on long jobs: deadlines
## did not allow for the driver's rest. The longest eligible job on several
## seeded boards, driven by the autopilot (which rests like the bot), must
## arrive in time for the late penalty never to reach its cap.
func test_long_jobs_can_be_delivered_without_hitting_the_late_cap() -> void:
	var cap_h: float = 0.5 / 0.10   # late_penalty_cap / late_penalty_per_h
	var runs: int = 0
	var late: int = 0
	var longest_h: float = 0.0
	for seed_value: int in [11, 23, 37, 41, 59, 73]:
		var w: SimWorld = SimWorld.new(seed_value)
		assert_true(w.execute(FleetCommands.SetupStarterCareer.new()).ok)
		w.profile.level = 8
		w.ledger.post(&"cash", &"owner_equity", 50_000_000, &"test", w.clock.game_seconds, &"FIN_MEMO_STARTING_CAPITAL")
		var best: Contract = null
		for place: StringName in [&"dharashiv", &"solapur", &"pune"]:
			if w.fleet.active().location != place:
				continue
			w.execute(ContractCommands.OpenJobBoard.new(place))
			for c: Contract in w.contracts.offers(place):
				if ContractRules.eligibility(w, c, w.fleet.active()).is_empty() and (best == null or c.route_hours > best.route_hours):
					best = c
		if best == null:
			continue
		assert_true(w.execute(ContractCommands.AcceptContract.new(best.id)).ok)
		var sm: Dictionary = ContractAutopilot.run(w, best.id)
		assert_true(bool(sm["ok"]), "seed %d delivered: %s" % [seed_value, sm.get("error", "")])
		runs += 1
		longest_h = maxf(longest_h, best.route_hours)
		var late_h: float = float(best.delivered_at - best.deadline_at) / 3600.0
		if late_h > 0.0:
			late += 1
		assert_lt(late_h, cap_h, "seed %d: %.1f h route, %d rests, late %.1f h (cap %.0f h)" % [seed_value, best.route_hours, int(sm["rests"]), late_h, cap_h])
	gut.p("deadline realism: %d long jobs (longest %.1f h driving), %d late" % [runs, longest_h, late])
	assert_gt(runs, 3, "most seeds offered an eligible job")
	assert_lt(late, 2, "at most one of the longest jobs arrives late at all")
