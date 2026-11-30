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
	# Stage 6 (A5): a highlighted workshop stays visible at any zoom.
	var ws: RoadPoi = net.pois_of_kind(&"workshop")[3]
	panel.map_view.zoom = WorldMapView.ZOOM_MIN
	panel.map_view.highlight_poi(ws.id)
	var shown: Array[MapPin] = []
	for pin: MapPin in panel.map_view.poi_pins:
		if pin.visible:
			shown.append(pin)
	assert_eq(shown.size(), 1, "zoomed out: only the highlighted POI pin shows")
	assert_eq(int(shown[0].get_meta(&"poi_id")), ws.id)
	assert_eq(shown[0].pin_type, MapPin.PinType.WORKSHOP)
	panel.map_view.highlight_poi(-1)
	for pin2: MapPin in panel.map_view.poi_pins:
		assert_false(pin2.visible)


## Stage 6 B: towns the story points to get a ring and a quest line in
## their tooltip; clearing the targets removes both.
func test_world_map_marks_story_towns() -> void:
	var view: WorldMapView = WorldMapView.create()
	add_child_autofree(view)
	view.setup(RoadNetwork.shared(), WorldData.shared())
	var rows: Array[Dictionary] = [
		{"place": &"solapur", "main": true, "lines": [{"key": &"MAP_PIN_STORY_PICKUP", "args": {"quest": &"MAP_CITY_SOLAPUR"}}] as Array[Dictionary]},
		{"place": &"latur", "main": false, "lines": [{"key": &"MAP_PIN_STORY_LEAD", "args": {"quest": &"MAP_CITY_LATUR"}}] as Array[Dictionary]},
	]
	view.set_story_targets(rows)
	assert_eq(view.story_places, {&"solapur": true, &"latur": false})
	var pin: MapPin = view.city_pins[&"solapur"]
	assert_eq(pin.detail_lines.size(), 1)
	assert_eq(pin.detail_lines[0]["key"], &"MAP_PIN_STORY_PICKUP")
	pin.show_tooltip()
	assert_true(pin.is_tooltip_visible())
	view.set_story_targets([] as Array[Dictionary])
	assert_true(view.story_places.is_empty())
	assert_eq(pin.detail_lines.size(), 0)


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
	hud.show_world({"route_key": &"MAP_CITY_LATUR", "route_km": 21, "route_workshop": true})
	assert_eq(hud.route_row.value_label.text, LocaleService.text(&"HUD_WORLD_ROUTE_WORKSHOP", {"place": &"MAP_CITY_LATUR", "km": 21}),
		"GPS row names the workshop")
