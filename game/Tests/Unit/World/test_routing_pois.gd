extends GutTest
## Routing (Dijkstra on real km / truck time), roadside POIs and tolls.


func _router() -> RoadRouter:
	return RoadRouter.new(RoadNetwork.shared())


func test_routes_between_region_hubs() -> void:
	var r: RoadRoute = _router().find_places(&"dharashiv", &"pune", RoadRouter.Metric.DISTANCE)
	assert_true(r.found)
	# Real road distance Dharashiv-Pune is ~300 km via Solapur/NH65.
	assert_between(r.real_km, 260.0, 360.0, "Dharashiv-Pune %.0f real km" % r.real_km)
	var m: RoadRoute = _router().find_places(&"mumbai", &"ahmedabad")
	assert_true(m.found)
	assert_between(m.real_km, 440.0, 580.0, "Mumbai-Ahmedabad %.0f real km" % m.real_km)


func test_route_chain_is_continuous() -> void:
	var net: RoadNetwork = RoadNetwork.shared()
	var r: RoadRoute = _router().find_places(&"dharashiv", &"nagpur")
	assert_true(r.found)
	assert_eq(r.nodes.size(), r.segments.size() + 1)
	for i: int in r.segments.size():
		var s: RoadSegment = net.segments[r.segments[i]]
		var from: int = s.a if r.directions[i] > 0 else s.b
		var to: int = s.b if r.directions[i] > 0 else s.a
		assert_eq(from, r.nodes[i])
		assert_eq(to, r.nodes[i + 1])


func test_distance_metric_never_longer_than_time_metric() -> void:
	var a: RoadRoute = _router().find_places(&"solapur", &"hyderabad", RoadRouter.Metric.DISTANCE)
	var b: RoadRoute = _router().find_places(&"solapur", &"hyderabad", RoadRouter.Metric.TIME)
	assert_true(a.real_km <= b.real_km + 1e-6)
	assert_true(b.hours <= a.hours + 1e-6)


func test_no_turn_junctions_are_respected() -> void:
	var net: RoadNetwork = RoadNetwork.shared()
	for target: StringName in [&"mumbai", &"nagpur", &"hubballi", &"mundra"]:
		var r: RoadRoute = _router().find_places(&"dharashiv", target)
		for i: int in range(1, r.segments.size()):
			var n: RoadNode = net.nodes[r.nodes[i]]
			if n.no_turn:
				assert_eq(net.segments[r.segments[i]].proto, net.segments[r.segments[i - 1]].proto, "straight on at %s" % n.key)


func test_poi_targets_and_placement() -> void:
	var net: RoadNetwork = RoadNetwork.shared()
	var counts: Dictionary = {}
	for p: RoadPoi in net.pois:
		counts[p.kind] = int(counts.get(p.kind, 0)) + 1
		var seg: RoadSegment = net.segments[p.segment]
		var dist: float = seg.point_at(p.s).distance_to(p.pos)
		if p.side == 0:
			assert_lt(dist, 0.5, "%s spans the road" % p.kind)
		else:
			assert_between(dist, seg.half_width() + 10.0, seg.half_width() + 40.0, "%s beside the road" % p.kind)
		if p.kind == RoadPoi.KIND_TOLL:
			assert_eq(seg.ghat, &"", "no toll plaza on a ghat")
	# world-geography section 3 launch targets.
	assert_between(int(counts.get(&"toll", 0)), 16, 26)
	assert_between(int(counts.get(&"dhaba", 0)), 34, 48)
	assert_between(int(counts.get(&"fuel", 0)), 38, 54)
	assert_eq(int(counts.get(&"workshop", 0)), 20)
	assert_eq(int(counts.get(&"dealership", 0)), 8)
	assert_eq(int(counts.get(&"depot_plot", 0)), 10)
	assert_eq(int(counts.get(&"vishram_ghar", 0)), 10)


func test_start_region_has_hero_sites() -> void:
	var kinds: Dictionary = {}
	for p: RoadPoi in RoadNetwork.shared().pois:
		if p.place_id == &"dharashiv":
			kinds[p.kind] = true
	for k: StringName in [&"depot_plot", &"dealership", &"workshop", &"freight_site"]:
		assert_true(kinds.has(k), "Dharashiv has a %s" % k)


func test_toll_tariff() -> void:
	var rules: Dictionary = WorldData.shared().poi_rules()
	var poi: RoadPoi = RoadPoi.new()
	poi.kind = RoadPoi.KIND_TOLL
	poi.charge_real_km = 100.0
	poi.road_class = &"nh4"
	assert_eq(TollTariff.charge_paise(rules, poi, TollTariff.AxleClass.TWO_AXLE), 50000, "Rs 5/km [R9]")
	assert_eq(TollTariff.charge_paise(rules, poi, TollTariff.AxleClass.MULTI_AXLE), 80000, "Rs 8/km [R9]")
	assert_eq(TollTariff.charge_paise(rules, poi, TollTariff.AxleClass.TWO_AXLE, false), 62500, "1.25x without FASTag")
	poi.road_class = &"expressway"
	poi.charge_real_km = 94.5
	# MPEW 2-axle Rs 685 for the full length [R9]; rounded to Rs 5.
	assert_eq(TollTariff.charge_paise(rules, poi, TollTariff.AxleClass.TWO_AXLE), 68500)
	assert_eq(TollTariff.axle_class_for(2), TollTariff.AxleClass.TWO_AXLE)
	assert_eq(TollTariff.axle_class_for(6), TollTariff.AxleClass.MULTI_AXLE)


func test_route_toll_total_is_plausible() -> void:
	var r: RoadRoute = _router().find_places(&"pune", &"mumbai", RoadRouter.Metric.DISTANCE)
	assert_true(r.found)
	assert_gt(r.toll_plazas().size(), 0, "Mumbai-Pune is tolled")
	var rs: int = r.toll_paise(WorldData.shared().poi_rules(), TollTariff.AxleClass.TWO_AXLE) / 100
	assert_between(rs, 300, 1500, "Pune-Mumbai 2-axle toll Rs %d" % rs)


# --- nearest workshop (Stage 6, A5) ------------------------------------------

func test_nearest_workshop_is_the_quickest_by_road() -> void:
	var net: RoadNetwork = RoadNetwork.shared()
	var router: RoadRouter = _router()
	var workshops: Array[RoadPoi] = net.pois_of_kind(&"workshop")
	assert_eq(workshops.size(), 20, "one workshop per sites.json row")
	for from_place: StringName in [&"dharashiv", &"barshi", &"ahmednagar", &"wardha"]:
		var from_node: RoadNode = net.node(from_place)
		if from_node == null:
			continue
		var g2: Vector2 = WorldData.shared().places[from_place]["pos"]
		var got: Dictionary = ServiceFinder.nearest(net, router, from_node.id, g2)
		assert_false(got.is_empty(), "a workshop is reachable from %s" % from_place)
		# Brute force over every workshop: none is quicker by road.
		var best_h: float = INF
		for poi: RoadPoi in workshops:
			var to: RoadNode = net.node(poi.place_id)
			var h: float = 0.0 if to.id == from_node.id else router.find(from_node.id, to.id, RoadRouter.Metric.TIME).hours
			best_h = minf(best_h, h)
		assert_almost_eq(float(got["hours"]), best_h, 1e-6, "%s: quickest workshop (%s)" % [from_place, got["place"]])
	var home: Dictionary = ServiceFinder.nearest(net, router, net.node(&"dharashiv").id, WorldData.shared().places[&"dharashiv"]["pos"])
	assert_eq(StringName(home["place"]), &"dharashiv", "a town with a workshop routes to its own")
	assert_eq(float(home["real_km"]), 0.0)
	assert_true(ServiceFinder.nearest(net, router, -1, Vector2.ZERO).is_empty(), "off the network: nothing")
