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


## Stage 8 E5 (G1, G2, G6, G7): gauge cluster, mini-map, active contract card,
## F1 help toggle, and contextual Pehla Load tutorial steps.
func test_stage8_hud_cluster_contract_minimap_and_tutorial() -> void:
	var dhud: DrivingHud = DrivingHud.create()
	add_child_autofree(dhud)
	dhud.set_dev_rows(false)
	assert_false(dhud.dev_box.visible, "raw dev rows hidden during normal play")
	dhud.show_telemetry({
		"speed_kmh": 62.4, "rpm": 1480.0, "redline_rpm": 2600.0, "idle_rpm": 700.0,
		"gear": 0, "target_gear": 5, "shift_from": 4, "shifting": true,
		"fuel_l": 140.0, "fuel_tank_l": 200.0, "air_bar": 7.8,
		"indicator": -1, "hazard": false, "blinker_lit": true,
		"headlights": &"high", "wipers": &"on", "cruise_kmh": 60.0,
	}, &"HUD_MODEL_CUSTOM_RIGID", 34.0)
	assert_eq(dhud.cluster.speed_value.text, "62")
	assert_eq(dhud.cluster.gear_value.text, "4→5")
	assert_true(dhud.cluster.cruise_label.visible)
	assert_true(dhud.cluster.fatigue_label.visible)

	var whud: WorldHud = WorldHud.create()
	add_child_autofree(whud)
	whud.set_loading(false)
	var net: RoadNetwork = RoadNetwork.shared()
	var route: RoadRoute = RoadRouter.new(net).find_places(&"dharashiv", &"solapur")
	whud.update_minimap(net, WorldData.shared().places[&"dharashiv"]["pos"], 0.4, route)
	assert_true(whud.mini_map.visible, "mini-map visible once road network is supplied")
	assert_false(whud.help_panel.visible, "controls wall hidden until F1")
	assert_true(whud.toggle_help(), "F1 opens help panel")
	assert_true(whud.help_panel.visible)
	assert_false(whud.toggle_help(), "second F1 hides help panel")

	var w: SimWorld = SimWorld.new(4242, 6 * SimClock.SECONDS_PER_HOUR)
	w.execute(StoryCommands.StartStory.new())
	var tut_call: Dictionary = OpenWorld.tutorial_view_model(w, false, false)
	assert_eq(StringName(tut_call["key"]), &"HUD_TUT_CALL", "starts by prompting Raju's waiting call")
	# Advance through ch1_keys dialogue so the player reaches the job step.
	var guard: int = 0
	while (not w.story.current_node().is_empty() or not w.story.queue.is_empty()) and guard < 20:
		guard += 1
		var opts: Array = w.story.current_node().get("choices", []) as Array
		w.execute(StoryCommands.AdvanceDialogue.new(0 if not opts.is_empty() else -1))
	var tut_jobs: Dictionary = OpenWorld.tutorial_view_model(w, false, false)
	assert_eq(StringName(tut_jobs["key"]), &"HUD_TUT_JOBS", "prompts Job Board when no contract active")

	whud.show_world({
		"game_seconds": 28800, "season": &"winter", "weather": &"clear",
		"road_key": &"MAP_CORRIDOR_C4", "near_key": &"MAP_CITY_DHARASHIV",
		"contract": {"cargo_key": &"CARGO_GRAIN_BAGS", "to_key": &"MAP_CITY_SOLAPUR",
			"step_key": &"CON_STEP_PICKUP", "step_args": {"place": &"MAP_CITY_DHARASHIV"},
			"hours_left": 6.5},
		"tutorial": tut_jobs,
	})
	assert_true(whud.contract_panel.visible, "active contract card shown")
	assert_true(whud.tutorial_panel.visible, "Pehla Load tutorial banner shown")
