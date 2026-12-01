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


## Stage 6 D2: a promoted truck wears the company livery (the owner's own
## truck paint) and carries its model, body and driver's name into traffic.
func test_promoted_truck_wears_the_company_livery() -> void:
	var m: Array = _moving_company()
	var w: SimWorld = m[0]
	var t: FleetTruck = m[1]
	var owner: FleetTruck = w.fleet.active()
	assert_not_null(owner, "the owner drives a truck of their own")
	t.paint = &"mustard"
	owner.paint = &"ganga_blue"
	var cands: Array[Dictionary] = FleetSim.promotion_candidates(w, _game_pos(m[2]))
	var c: Dictionary = cands[0]
	assert_eq(String(c["livery"]), owner.paint_hex(TruckCatalog.shared()), "company colours = the owner's paint")
	assert_eq(StringName(c["model"]), &"lp1109")
	assert_eq(StringName(c["body"]), t.body_id)
	var d: Driver = w.business.driver_for_truck(t.id)
	assert_eq(String(c["driver"]), d.name)
	var ts: TrafficSim = _traffic()
	ts.focus = _game_pos(m[2])
	ts.sync_fleet(cands)
	var a: TrafficAgent = ts.fleet_agents().values()[0]
	assert_eq(a.color, Color(String(c["livery"])))
	assert_eq(a.fleet_model, &"lp1109")
	assert_eq(a.driver_name, d.name)


func test_livery_visual_is_the_real_model_with_band_and_name_tags() -> void:
	var dark: TruckVisual = FleetLivery.build(&"signa_3523", &"container", Color("1e4f9a"), "Imran Shaikh")
	add_child(dark)
	assert_true(dark.has_model, "the production model, not the traffic kit truck")
	assert_false(dark.has_model_interior, "traffic leaves the cab interior out")
	var cab: MeshInstance3D = null
	for n: Node in dark.find_children("*_cab", "MeshInstance3D", true, false):
		cab = n
	var painted: bool = false
	for i: int in cab.mesh.get_surface_count():
		var m: StandardMaterial3D = cab.get_active_material(i) as StandardMaterial3D
		painted = painted or m != null and m.albedo_color == Color("1e4f9a")
	assert_true(painted, "cab in company colours")
	for tag: String in ["L", "R"]:
		var band: MeshInstance3D = dark.get_node(NodePath("LiveryBand_" + tag))
		assert_eq((band.material_override as StandardMaterial3D).albedo_color, FleetLivery.BAND_ON_DARK, "light band on a dark livery")
		var label: Label3D = dark.get_node(NodePath("NameTag_" + tag))
		assert_eq(label.text, "Imran Shaikh", "driver name tag")
		assert_gt(absf(label.position.x), 1.25, "on the outside of the cab door")
	assert_eq(FleetLivery.band_color(Color("e8dcc0")), FleetLivery.BAND_ON_LIGHT, "dark band on a cream livery")
	dark.free()
	assert_null(FleetLivery.build(&"no_such_truck", &"", Color.RED, ""), "unknown models fall back to the kit truck")


## TrafficSystem draws promoted trucks as livery models (not kit instances),
## follows the agent, and frees the model when the truck leaves.
func test_traffic_system_draws_promoted_trucks_in_livery() -> void:
	var m: Array = _moving_company()
	var w: SimWorld = m[0]
	var here: Vector2 = _game_pos(m[2])
	var ts: TrafficSim = _traffic()
	var sys: TrafficSystem = TrafficSystem.new()
	var streamer: WorldStreamer = WorldStreamer.new()
	sys.setup(ts, streamer, WorldKit.new())
	add_child(sys)
	var p3: Vector3 = Vector3(here.x, 0.0, here.y)
	ts.focus = here
	ts.sync_fleet(FleetSim.promotion_candidates(w, here))
	sys.advance(0.1, p3, Vector3.FORWARD, 0.0)
	assert_eq(sys.fleet_visual_count(), 1, "one livery model for the one promoted truck")
	var a: TrafficAgent = ts.fleet_agents().values()[0]
	var v: Node3D = sys.get_children().filter(func(n: Node) -> bool: return n is TruckVisual)[0]
	var at: Vector3 = a.game_transform(ts.network.segments[a.seg]).origin
	assert_lt(Vector2(v.position.x, v.position.z).distance_to(Vector2(at.x, at.z)), 8.0, "drawn where the agent is")
	var truck_mm: MultiMesh = null
	if sys.has_node(^"Traffic_truck"):
		truck_mm = (sys.get_node(^"Traffic_truck") as MultiMeshInstance3D).multimesh
	if truck_mm != null:
		for i: int in truck_mm.visible_instance_count:
			assert_gt(truck_mm.get_instance_transform(i).origin.distance_to(v.position), 1.0, "not also drawn as a kit truck")
	ts.sync_fleet([])
	sys.advance(0.1, p3, Vector3.FORWARD, 0.0)
	assert_eq(sys.fleet_visual_count(), 0, "the model goes when the truck leaves")
	sys.free()
	streamer.free()
