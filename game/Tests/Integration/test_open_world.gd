extends GutTest
## Open world end to end, headless: data load off the main thread, first
## tiles, truck spawned on a Dharashiv corridor lane and resting on the road
## collider, traffic running, world HUD showing the view model, route to
## Solapur set through the map, weather reaching the road surfaces.

var world: OpenWorld


func before_all() -> void:
	if not SimHost.has_world():
		SimHost.new_world(20261129, Money.rupees(500000))
	SimHost.paused = false
	world = OpenWorld.new(&"dharashiv")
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


func test_monsoon_rain_wets_the_road() -> void:
	var any_tile: WorldTile = world.streamer.tiles.values()[0]
	any_tile.apply_wetness(true)
	var wet: int = 0
	for b: StaticBody3D in any_tile.colliders:
		if SurfaceTags.surface_of(b) == &"asphalt_wet" or SurfaceTags.surface_of(b) == &"mud":
			wet += 1
	assert_gt(wet, 0)
	any_tile.apply_wetness(false)
