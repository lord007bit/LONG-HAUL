extends GutTest
## Road-graph validation (stage-0 report section 10): connectivity, all six
## regions, grade limits, no un-junctioned overlaps, POI targets, routing,
## determinism.


func test_validator_reports_no_errors() -> void:
	var errs: PackedStringArray = RoadNetworkValidator.new(WorldData.shared(), RoadNetwork.shared(), MacroRelief.shared()).validate()
	assert_eq(errs, PackedStringArray(), "road network is valid")


func test_network_is_one_component_spanning_all_regions() -> void:
	var net: RoadNetwork = RoadNetwork.shared()
	assert_eq(net.components().size(), 1)
	var regions: Dictionary = {}
	for n: RoadNode in net.nodes:
		if n.place_id != &"":
			regions[WorldData.shared().places[n.place_id]["region"]] = true
	assert_eq(regions.size(), 6, "all six regions reached")


func test_budget_matches_world_geography() -> void:
	# world-geography section 2.3: ~312 game km primary/secondary, ~430 km total.
	var net: RoadNetwork = RoadNetwork.shared()
	var main_km: float = net.total_length(false) / 1000.0
	var total_km: float = net.total_length(true) / 1000.0
	assert_between(main_km, 280.0, 360.0, "corridor length %.1f km" % main_km)
	assert_between(total_km, 400.0, 500.0, "total length %.1f km" % total_km)


func test_ghat_grades_within_spec() -> void:
	var ghats: Dictionary = WorldData.shared().corridors_doc["ghats"]
	var seen: Dictionary = {}
	for s: RoadSegment in RoadNetwork.shared().segments:
		if s.ghat == &"":
			continue
		seen[s.ghat] = true
		var g: float = s.max_grade()
		assert_lt(g, float(ghats[String(s.ghat)]["max_grade"]) * 1.05, "%s grade %.3f" % [s.ghat, g])
		# world-geography section 1.1: ghats read as real climbs. Legs whose
		# authored ends are steep (|dh| / distance >= 5 %) must climb at least
		# 4 %; a long plateau descent (Khambatki to Satara) may be gentler.
		var pa: Dictionary = WorldData.shared().places.get(RoadNetwork.shared().nodes[s.a].place_id, {})
		var pb: Dictionary = WorldData.shared().places.get(RoadNetwork.shared().nodes[s.b].place_id, {})
		if not pa.is_empty() and not pb.is_empty():
			var authored: float = absf(float(pb["elev_m"]) - float(pa["elev_m"])) * WorldData.shared().projection.elev_scale / (pa["pos"] as Vector2).distance_to(pb["pos"])
			if authored >= 0.05:
				assert_gt(g, 0.04, "%s is a real climb (%.3f)" % [s.ghat, g])
	for id: String in ["bhor", "kasara", "igatpuri", "amba", "autram"]:
		assert_true(seen.has(StringName(id)), "ghat %s built" % id)


func test_rebuild_is_deterministic() -> void:
	var a: RoadNetwork = RoadNetworkBuilder.new(WorldData.shared(), MacroRelief.shared()).build()
	assert_eq(a.fingerprint(), RoadNetwork.shared().fingerprint(), "same inputs, same network")


func test_nearest_road_query() -> void:
	var net: RoadNetwork = RoadNetwork.shared()
	var p: Vector2 = net.node(&"dharashiv").pos + Vector2(15, 10)
	var hit: Dictionary = net.nearest(p, 200.0)
	assert_false(hit.is_empty(), "a road near Dharashiv centre")
	assert_lt(float(hit.get("dist", 999.0)), 60.0)
