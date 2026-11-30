extends GutTest
## Stage 5 physical promotion: company trucks driving near the player join
## the traffic simulation as truck agents on their real route, leave when out
## of range, are never culled by the traffic-mix rules, and promotion is a
## pure presentation query (the sim state hash does not change).


func _traffic(seed_value: int = 5) -> TrafficSim:
	return TrafficSim.new(RoadNetwork.shared(), TrafficMacro.new(WorldData.shared()), MacroRelief.shared(), seed_value)


## A company with one truck mid-way along a leg, and that truck's spot.
func _moving_company() -> Array:
	var w: SimWorld = FleetFixture.company()
	var t: FleetTruck = FleetFixture.add_truck(w, &"lp1109", &"dharashiv")
	var d: Driver = FleetFixture.add_driver(w, t, 5)
	var c: Contract = FleetFixture.contract(w, &"dharashiv", &"pune", 6000)
	FleetFixture.start(w, t, d, c)
	for i: int in 48:
		w.tick(SimClock.SECONDS_PER_HOUR)
		var trip: FleetTrip = w.business.trips.values()[0] if not w.business.trips.is_empty() else null
		if trip != null and not FleetSim.position(trip).is_empty():
			return [w, t, FleetSim.position(trip)]
	return [w, t, {}]


func _game_pos(pos: Dictionary) -> Vector2:
	var seg: RoadSegment = RoadNetwork.shared().segments[int(pos["segment"])]
	return seg.point_at(float(pos["s"]))


func test_candidates_near_a_moving_company_truck() -> void:
	var m: Array = _moving_company()
	var w: SimWorld = m[0]
	var pos: Dictionary = m[2]
	assert_false(pos.is_empty(), "the trip reaches a driving phase")
	var here: Vector2 = _game_pos(pos)
	var hash_before: String = w.state_hash()
	var near: Array[Dictionary] = FleetSim.promotion_candidates(w, here)
	assert_eq(near.size(), 1)
	assert_eq(near[0]["truck"], (m[1] as FleetTruck).id)
	assert_true((near[0]["path"] as Array).size() > 0, "the remaining route goes with the candidate")
	var far: Array[Dictionary] = FleetSim.promotion_candidates(w, here + Vector2(50_000.0, 50_000.0))
	assert_eq(far.size(), 0, "nothing promoted far from the player")
	assert_eq(w.state_hash(), hash_before, "promotion is a pure query")


func test_sync_adds_follows_route_and_removes() -> void:
	var m: Array = _moving_company()
	var w: SimWorld = m[0]
	var here: Vector2 = _game_pos(m[2])
	var ts: TrafficSim = _traffic()
	ts.focus = here
	var cands: Array[Dictionary] = FleetSim.promotion_candidates(w, here)
	assert_eq(ts.sync_fleet(cands), 1)
	var agents: Dictionary = ts.fleet_agents()
	assert_eq(agents.size(), 1)
	var a: TrafficAgent = agents.values()[0]
	assert_eq(a.cls, TrafficMacro.Kind.TRUCK)
	var first_path: Array = cands[0]["path"]
	assert_eq(a.next_seg, int((first_path[0] as Array)[0]), "the agent heads down its real route")
	# Re-sync keeps the same agent (no snapping, no duplicates).
	assert_eq(ts.sync_fleet(cands), 0)
	assert_eq(ts.fleet_agents().size(), 1)
	# It drives with the traffic and stays on its route at junctions.
	var route_segs: Dictionary = {int(cands[0]["segment"]): true}
	for pr: Variant in first_path:
		route_segs[int((pr as Array)[0])] = true
	for i: int in 400:
		ts.step(0.05)
		var cur: Dictionary = ts.fleet_agents()
		if cur.is_empty():
			break
		assert_true(route_segs.has((cur.values()[0] as TrafficAgent).seg), "never leaves the route")
	# Out of range -> removed.
	ts.sync_fleet([])
	assert_eq(ts.fleet_agents().size(), 0)


func test_promoted_trucks_survive_mix_turnover_and_despawn() -> void:
	var m: Array = _moving_company()
	var w: SimWorld = m[0]
	var here: Vector2 = _game_pos(m[2])
	var ts: TrafficSim = _traffic()
	ts.focus = here + Vector2(5000.0, 0.0)   # player far away: despawn radius
	ts.sync_fleet(FleetSim.promotion_candidates(w, here))
	for i: int in 40:
		ts.step(0.05)
	assert_eq(ts.fleet_agents().size(), 1, "only sync_fleet removes a promoted truck")
