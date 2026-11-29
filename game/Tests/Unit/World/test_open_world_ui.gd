extends GutTest
## Open-world UI pieces: route quote view-model (Sim side), RoutePanel
## binding through the world map, and the world HUD.


func test_route_quote_view_model() -> void:
	var r: RoadRoute = RoadRouter.new(RoadNetwork.shared()).find_places(&"dharashiv", &"pune")
	assert_true(r.found)
	var vm: Dictionary = r.quote(WorldData.shared().poi_rules(), TollTariff.AxleClass.TWO_AXLE, &"MAP_CITY_DHARASHIV", &"MAP_CITY_PUNE")
	assert_eq(int(vm["econ_km"]), roundi(r.real_km))
	assert_eq(int(vm["fuel_litres"]), ceili(r.real_km / 5.5))
	assert_eq(int(vm["fuel_paise"]), Money.mul_ratio(Money.rupees(int(vm["fuel_litres"])), RoadRoute.DIESEL_PAISE_PER_LITRE, 100))
	assert_eq(int(vm["total_paise"]), int(vm["toll_paise"]) + int(vm["fuel_paise"]))
	assert_eq(int(vm["toll_paise"]), r.toll_paise(WorldData.shared().poi_rules(), TollTariff.AxleClass.TWO_AXLE))
	assert_gt(int(vm["minutes"]), 120)


func test_world_map_panel_routes_through_provider() -> void:
	var panel: WorldMapPanel = WorldMapPanel.create()
	add_child_autofree(panel)
	var net: RoadNetwork = RoadNetwork.shared()
	var calls: Array[StringName] = []
	panel.setup(net, WorldData.shared(), func(place: StringName) -> Dictionary:
		calls.append(place)
		var r: RoadRoute = RoadRouter.new(net).find_places(&"dharashiv", place)
		return {"route": r, "vm": r.quote(WorldData.shared().poi_rules(), TollTariff.AxleClass.TWO_AXLE, &"MAP_CITY_DHARASHIV", &"MAP_CITY_SOLAPUR")})
	assert_true(panel.map_view.city_pins.has(&"solapur"), "city pins built")
	assert_gt(panel.map_view.poi_pins.size(), 100, "roadside POI pins")
	panel.open_at(WorldData.shared().places[&"dharashiv"]["pos"], 0.0, PackedInt32Array())
	var chosen: Array = []
	panel.route_chosen.connect(func(p: StringName, r: RoadRoute) -> void: chosen.append([p, r]))
	(panel.map_view.city_pins[&"solapur"] as MapPin).pin_selected.emit(&"solapur", MapPin.PinType.CITY)
	assert_eq(calls, [&"solapur"] as Array[StringName])
	assert_true(panel.route_panel.visible, "route panel shows the quote")
	assert_gt(panel.map_view.route_segments.size(), 0, "route drawn")
	panel.route_panel.route_confirmed.emit()
	assert_eq(chosen.size(), 1)
	assert_eq(chosen[0][0], &"solapur")


func test_world_hud_renders_view_model() -> void:
	var hud: WorldHud = WorldHud.create()
	add_child_autofree(hud)
	hud.set_loading(true, 40)
	assert_true(hud.loading_panel.visible)
	hud.set_loading(false)
	hud.show_world({"game_seconds": 3600 * 30 + 60 * 5, "season": &"monsoon", "weather": &"heavy_rain",
		"road_key": &"MAP_CORRIDOR_C4", "near_key": &"MAP_CITY_DHARASHIV", "route_key": &"MAP_CITY_SOLAPUR", "route_km": 68, "traffic": 41})
	assert_true(hud.info_panel.visible)
	assert_eq(hud.weather_row.value_label.text, tr(&"HUD_WEATHER_HEAVY_RAIN"))
	assert_string_contains(hud.route_row.value_label.text, "68")
	assert_string_contains(hud.time_row.value_label.text, "06:05")
