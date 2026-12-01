extends GutTest
## Open world end to end, headless: data load off the main thread, first
## tiles, truck spawned on a Dharashiv corridor lane and resting on the road
## collider, traffic running, world HUD showing the view model, route to
## Solapur set through the map, weather reaching the road surfaces.

var world: OpenWorld
var _notes: Array[StringName] = []
var _start_events_before_world: int = 0


func before_all() -> void:
	# A Stage 3 career: the open world drives the career's active truck.
	SimHost.new_career(20261129)
	_start_events_before_world = SimHost.pending_start_events()
	SimHost.paused = false
	world = OpenWorld.new(&"dharashiv")
	world.notify.connect(func(key: StringName, _args: Dictionary) -> void: _notes.append(key))
	add_child(world)
	await wait_until(func() -> bool: return world.phase == OpenWorld.Phase.PLAYING, 90.0)


func after_all() -> void:
	if world != null:
		world.streamer.wait_for_jobs()
		world.free()


func test_reaches_playing_with_ring_loaded() -> void:
	assert_eq(world.phase, OpenWorld.Phase.PLAYING)
	assert_true(world.streamer.is_area_ready(1), "3x3 tiles around the truck are built")
	assert_false(world.world_hud.loading_panel.visible, "loading panel hidden")
	assert_true(world.hud.visible, "driving HUD shown")


## Stage 8 E1 (item-e-audit G1): the Chapter 1 opening used to fire before
## the world listened; it now waits and shows once the road is on screen.
func test_story_opening_shows_when_driving_starts() -> void:
	assert_gt(_start_events_before_world, 0, "the career start kept its story events")
	assert_eq(SimHost.pending_start_events(), 0, "shown once the world was ready")
	assert_true(_notes.has(&"STORY_TOAST_CHAPTER"), "chapter card toast")
	assert_true(_notes.has(&"HUD_JOURNAL_HINT"), "the waiting call points at the journal")
	assert_eq(SimHost.flush_start_events(), 0, "only once")


## Stage 8 E1 (G2): one control-hint line, developer rows only with F3.
func test_hud_clean_and_dev_rows_follow_f3() -> void:
	assert_false(world.hud.hint.visible, "the world HUD's hint is the only one")
	assert_false(world.hud.model_row.visible, "physics model row hidden")
	world._unhandled_input(_action(&"toggle_perf_hud"))
	assert_true(world.perf.visible)
	assert_true(world.hud.model_row.visible, "developer rows with F3")
	world._unhandled_input(_action(&"toggle_perf_hud"))
	assert_false(world.hud.surface_row.visible)


func test_truck_rests_on_the_road() -> void:
	await wait_seconds(2.0)
	var gp: Vector3 = world.player_game_position()
	var near: Dictionary = world.network.nearest(Vector2(gp.x, gp.z), 15.0)
	assert_false(near.is_empty(), "truck is on a road")
	if not near.is_empty():
		var road_h: float = float(near["height"])
		assert_between(gp.y - road_h, 0.3, 1.6, "resting on its suspension above the road (%.2f m)" % (gp.y - road_h))
	assert_lt(absf(world.truck.speed_ms()), 0.5, "not sliding")
	assert_eq(StringName(world.truck.telemetry().get("surface", &"")).begins_with("asphalt"), true, "wheels read the asphalt collider")


func test_drives_the_career_truck_and_records_its_wear() -> void:
	var ft: FleetTruck = SimHost.world.fleet.active()
	assert_not_null(ft, "career has an active truck")
	assert_eq(world.truck.spec.id, ft.model, "the spawned truck is the career's active model")
	assert_almost_eq(world.truck.spec.kerb_mass_kg, ft.build_spec(TruckCatalog.shared()).kerb_mass_kg, 0.5, "with its body and upgrades")
	assert_eq(world.truck.paint, Color(ft.paint_hex(TruckCatalog.shared())), "in its paint")
	var km0: float = ft.condition.odometer_km
	# Simulated use: distance and clutch wear on the physical truck.
	world.truck.condition.odometer_km += 12.5
	world.truck.condition.condition[&"clutch"] = ft.condition.get_c(&"clutch") - 0.01
	world.record_truck_use()
	var after: FleetTruck = SimHost.world.fleet.active()
	assert_almost_eq(after.condition.odometer_km, km0 + 12.5, 0.01, "odometer written back to the career")
	assert_almost_eq(after.condition.get_c(&"clutch"), world.truck.condition.get_c(&"clutch"), 0.0001, "wear written back")


func test_traffic_is_running() -> void:
	await wait_seconds(1.0)
	assert_gt(world.traffic.agent_count(), 10, "traffic around Dharashiv")
	assert_lt(world.traffic.agent_count(), TrafficSim.MAX_AGENTS + 1)


func test_route_through_map_and_arrival_distance() -> void:
	var vm: Dictionary = world.quote_to(&"solapur")
	assert_false(vm.is_empty(), "route quote to Solapur")
	var r: RoadRoute = vm["route"]
	world._on_route_chosen(&"solapur", r)
	assert_eq(world.route_place, &"solapur")
	var gp: Vector3 = world.player_game_position()
	var km: int = world.remaining_route_km(Vector2(gp.x, gp.z))
	assert_between(km, 40, 110, "Dharashiv-Solapur remaining real km (%d)" % km)


func test_breakdown_without_rescue_guides_to_the_nearest_workshop() -> void:
	var w: SimWorld = SimHost.world
	w.profile.skills.erase(&"roadside_rescue")
	var ft: FleetTruck = w.fleet.active()
	var mode: StringName = VehicleCondition.failure_mode(&"engine")
	ft.condition.failures[&"engine"] = mode
	world.truck.condition.failures[&"engine"] = mode
	var keys: Array[StringName] = []
	var on_notify: Callable = func(k: StringName, _a: Dictionary) -> void: keys.append(k)
	world.notify.connect(on_notify)
	world._on_vehicle_event(StringName("failure_" + String(mode)))
	world.notify.disconnect(on_notify)
	assert_true(keys.has(&"HUD_ROADSIDE_NO_RESCUE"), "says why there is no rescue")
	assert_true(keys.has(&"HUD_ROADSIDE_WORKSHOP_GPS"), "and that the GPS points at a workshop")
	assert_false(world.workshop_guide.is_empty())
	var poi: RoadPoi = world.workshop_guide["poi"]
	assert_eq(poi.kind, &"workshop")
	assert_eq(world.route_place, poi.place_id, "GPS route to the workshop town")
	assert_eq(poi.place_id, &"dharashiv", "starting in Dharashiv, its own workshop is nearest")
	assert_eq(world.map_panel.map_view.highlight_poi_id, poi.id, "workshop highlighted on the map")
	var gp: Vector3 = world.player_game_position()
	assert_true(bool(world.world_view_model(Vector2(gp.x, gp.z), w).get("route_workshop", false)), "HUD route row says Workshop")
	# Repaired (a workshop or the skill): the guide clears on the next fix key.
	ft.condition.failures.clear()
	world.truck.condition.failures.clear()
	var ev: InputEventAction = InputEventAction.new()
	ev.action = &"roadside_fix"
	ev.pressed = true
	world._unhandled_input(ev)
	assert_true(world.workshop_guide.is_empty(), "guide cleared once repaired")
	assert_eq(world.map_panel.map_view.highlight_poi_id, -1)


func test_monsoon_rain_wets_the_road() -> void:
	var any_tile: WorldTile = world.streamer.tiles.values()[0]
	any_tile.apply_wetness(true)
	var wet: int = 0
	for b: StaticBody3D in any_tile.colliders:
		if SurfaceTags.surface_of(b) == &"asphalt_wet" or SurfaceTags.surface_of(b) == &"mud":
			wet += 1
	assert_gt(wet, 0)
	any_tile.apply_wetness(false)


## Stage 6 F: the photo mode key freezes the world around the real truck,
## the camera stays near it on the real terrain, and closing resumes play.
func test_photo_mode_in_the_open_world() -> void:
	var ev: InputEventAction = InputEventAction.new()
	ev.action = &"photo_mode"
	ev.pressed = true
	world._unhandled_input(ev)
	var pm: PhotoMode = world.get_node_or_null(^"PhotoMode") as PhotoMode
	assert_not_null(pm, "the key opens photo mode")
	if pm == null:
		return
	assert_true(get_tree().paused)
	assert_false(world.ui_layer.visible, "HUD hidden")
	var p: Vector3 = pm.constrain(world.truck.global_position + Vector3(0, -50, 0))
	assert_gt(p.y, world.truck.global_position.y - 6.0, "not under the terrain")
	pm.set_param(&"hour", 5.0)
	pm.leave()
	assert_false(get_tree().paused, "play resumes")
	assert_true(world.ui_layer.visible)
	assert_true(world.camera.current)
	await wait_process_frames(2)
	assert_null(world.get_node_or_null(^"PhotoMode"), "photo mode freed")


func _action(name: StringName) -> InputEventAction:
	var ev: InputEventAction = InputEventAction.new()
	ev.action = name
	ev.pressed = true
	return ev


## Stage 7: Esc / Start opens a pause menu (it no longer drops straight to
## the main menu); the Sim clock stops while it is open.
func test_pause_menu_stops_the_clock_and_resumes() -> void:
	SimHost.career_id = ""
	world._unhandled_input(_action(&"pause_menu"))
	var pm: PauseMenu = world.pause_menu
	assert_not_null(pm, "Esc opens the pause menu")
	if pm == null:
		return
	assert_true(get_tree().paused, "the game pauses")
	assert_false(pm.save_button.visible, "a world without a career id has nothing to save")
	var t0: int = SimHost.world.clock.game_seconds
	await wait_process_frames(5)
	assert_eq(SimHost.world.clock.game_seconds, t0, "game time stands still")
	pm._unhandled_input(_action(&"pause_menu"))
	assert_null(world.pause_menu, "Esc again resumes")
	assert_false(get_tree().paused, "play resumes")
	await wait_process_frames(2)
	assert_null(world.get_node_or_null(^"PauseLayer"), "menu freed")


func test_pause_menu_saves_and_exits() -> void:
	var root: String = "user://test_pause_saves_%d" % Time.get_ticks_usec()
	SaveService.root_dir = root
	SimHost.career_id = "career-1"
	var pm: PauseMenu = world.open_pause_menu()
	assert_true(pm.save_button.visible, "a career can be saved")
	world.truck.condition.odometer_km += 3.0
	var km: float = world.truck.condition.odometer_km
	watch_signals(world)
	pm.save_button.pressed.emit()
	assert_signal_emitted_with_parameters(world, "notify", [&"HUD_GAME_SAVED", {}])
	var loaded: SimWorld = SaveService.load_world("career-1")
	assert_not_null(loaded, "the save is on disk")
	if loaded != null:
		assert_almost_eq(loaded.fleet.active().condition.odometer_km, km, 0.01, "with this drive's odometer")
	assert_not_null(world.pause_menu, "saving keeps the menu open")
	pm.exit_button.pressed.emit()
	assert_signal_emitted(world, "exit_requested", "exit asks AppRoot to leave the road")
	assert_null(world.pause_menu)
	assert_false(get_tree().paused)
	SaveService.delete_career("career-1")
	DirAccess.remove_absolute(root)
	SaveService.root_dir = SaveService.ROOT
	SimHost.career_id = ""
