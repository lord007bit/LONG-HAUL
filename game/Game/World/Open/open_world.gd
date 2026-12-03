class_name OpenWorld
extends Node3D
## Stage 2 open world: the streamed road network with the player's truck,
## traffic, time of day, weather, signage and the world map. Same pattern as
## VerificationArea (truck + ChaseCamera + HUDs on a CanvasLayer).
## Reads the Sim (SimHost.world: clock, weather, traffic macro) and the
## shared world data; never changes business state.

signal exit_requested
signal notify(key: StringName, args: Dictionary)
## Asks AppRoot to leave the road for a career screen (garage, dealer, ...).
signal screen_requested(id: StringName, params: Dictionary)

enum Phase { LOADING_DATA, LOADING_TILES, PLAYING }

const START_PLACE: StringName = &"dharashiv"
## Spawn distance along the first corridor leaving the start town.
const SPAWN_ALONG: float = 140.0
const ENV_REFRESH: float = 0.5
const PROMOTE_EVERY: int = 4
const ARRIVE_RADIUS: float = 250.0
## Stage 6 C: a dock step runs once the truck has stood still in the yard for
## this many environment checks (ENV_REFRESH each), so turning in slowly does
## not unload before the player has reversed into the bay.
const YARD_DWELL_CHECKS: int = 4
const YARD_STILL_MPS: float = 0.3
## Garage-key screen per yard role.
const YARD_SCREENS: Dictionary = {&"workshop": [&"workshop", {}], &"dealer": [&"dealer", {}], &"depot": [&"business", {"tab": &"depots"}]}

var phase: Phase = Phase.LOADING_DATA
var network: RoadNetwork
var relief: MacroRelief
var world_data: WorldData
var kit: WorldKit
var streamer: WorldStreamer
var traffic: TrafficSystem
var sky: SkyController
var truck: TruckBody
var _driven_truck: StringName = &""
var camera: ChaseCamera
var ui_layer: CanvasLayer
## Open pause menu (Esc / Start), or null.
var pause_menu: PauseMenu
var _pause_layer: CanvasLayer
var _pause_was_paused: bool = false
var hud: DrivingHud
var world_hud: WorldHud
var perf: PerfHud
var map_panel: WorldMapPanel
## Stage 6 C: the yard the truck stands in ({} = none) and how it stands
## (YardRules.stand).
var yard_here: Dictionary = {}
var yard_stand: Dictionary = {}
var _yard_still: int = 0
var router: RoadRouter
var spawn_game: Transform3D
var region: StringName = &"marathwada"
var route: RoadRoute = null
var route_place: StringName = &""
## Limp-to-workshop guide after a breakdown without Roadside Rescue (Stage 6,
## A5): {poi: RoadPoi, place, real_km}; the GPS route points at it and the
## map highlights the workshop until the truck is repaired or arrives.
var workshop_guide: Dictionary = {}
## Last town the truck entered (ArriveAt fires once per entry).
var _last_town: StringName = &""
var start_place: StringName = START_PLACE
const RESCUE_SKILL: StringName = &"roadside_rescue"
## Theme for the HUD/map controls (the app's screen theme).
var ui_theme: Theme = null
## Longest main-thread streaming slice seen while playing (hitch probe).
var worst_stream_usec: int = 0
var frame_parts: Dictionary = {}
var _data_task: int = -1
var _env_timer: float = 0.0
var _promote_count: int = 0
## DriveAids context (weather, cargo, eco band), refreshed with the environment.
var _aid_ctx: Dictionary = {}
## Career bridge (cargo, diesel, tolls, weighbridges, contract steps).
var career: CareerDrive = null
var mirror_rig: CabMirrorRig = null
var _headlights: Array[SpotLight3D] = []
var _night_env: bool = false
var _has_driven: bool = false
var _minimap_timer: float = 0.0


func _init(p_start_place: StringName = START_PLACE) -> void:
	start_place = p_start_place
	name = "OpenWorld"


func _ready() -> void:
	kit = WorldKit.shared()
	kit.request()
	sky = SkyController.new()
	add_child(sky)
	SettingsService.setting_changed.connect(_on_setting_changed)
	ui_layer = CanvasLayer.new()
	add_child(ui_layer)
	world_hud = WorldHud.create()
	_add_ui(world_hud)
	world_hud.set_loading(true, 0)
	hud = DrivingHud.create()
	hud.visible = false
	# One control-hint line (the world HUD's) and no developer rows unless
	# F3 is on (item-e-audit G2).
	hud.hint.visible = false
	hud.set_dev_rows(false)
	_add_ui(hud)
	perf = PerfHud.create()
	perf.visible = false
	_add_ui(perf)
	# Road network build + relief load take ~1-2 s: off the main thread.
	_data_task = WorkerThreadPool.add_task(OpenWorld._load_data, false, "world data")
	SimHost.sim_event.connect(_on_story_event)


## Story events while driving become HUD toasts; a waiting conversation or a
## new message adds the journal key hint (calls are taken when parked).
func _on_story_event(e: SimEvent) -> void:
	var list: Array[Array] = StoryViews.toasts(e)
	list.append_array(FinanceNotices.toasts(SimHost.world, e))
	for t: Array in list:
		notify.emit(StringName(t[0]), t[1] as Dictionary)
	if e.type == &"dialogue_opened" or e.type == &"message_received":
		notify.emit(&"HUD_JOURNAL_HINT", {"key": OS.get_keycode_string(InputSetup.key_for(&"open_journal"))})


func _add_ui(c: Control) -> void:
	if ui_theme != null:
		c.theme = ui_theme
	ui_layer.add_child(c)


static func _load_data() -> void:
	WorldData.shared()
	MacroRelief.shared()
	RoadNetwork.shared()


## Stage 8 E2: a graphics-tier change while driving reaches the sun
## shadows, the tile draw distances and the traffic draw distance now (the
## viewport part is SettingsService's).
func _on_setting_changed(section: String, key: String, _value: Variant) -> void:
	if section != "graphics" or key != "tier":
		return
	if sky != null:
		sky.apply_tier()
	if streamer != null:
		streamer.rescale_tiles()
	if traffic != null:
		traffic.rescale()
	if mirror_rig != null:
		mirror_rig.apply_tier()


func _exit_tree() -> void:
	DriveMouse.release()
	if SettingsService.setting_changed.is_connected(_on_setting_changed):
		SettingsService.setting_changed.disconnect(_on_setting_changed)
	if pause_menu != null:
		close_pause_menu()
	record_truck_use()
	if SimHost.sim_event.is_connected(_on_story_event):
		SimHost.sim_event.disconnect(_on_story_event)
	if _data_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_data_task)
		_data_task = -1


func _process(delta: float) -> void:
	match phase:
		Phase.LOADING_DATA:
			if _data_task >= 0 and WorkerThreadPool.is_task_completed(_data_task):
				WorkerThreadPool.wait_for_task_completion(_data_task)
				_data_task = -1
				_on_data_ready()
		Phase.LOADING_TILES:
			kit.poll()
			streamer.update_focus(Vector3.ZERO)
			var want: int = streamer.wanted_tiles(streamer.focus_tile, 1).size()
			var built: int = 0
			for t: Vector2i in streamer.wanted_tiles(streamer.focus_tile, 1):
				if streamer.is_tile_built(t):
					built += 1
			world_hud.set_loading(true, int(100.0 * float(built) / float(maxi(want, 1))))
			if kit.is_loaded() and streamer.is_area_ready(1):
				_start_playing()
		Phase.PLAYING:
			_play(delta)
	_update_mouse()


## Hidden / captured cursor while driving, visible otherwise (DriveMouse).
func _update_mouse() -> void:
	var driving: bool = phase == Phase.PLAYING and camera != null and not map_panel.visible and pause_menu == null \
		and get_window() != null and get_window().has_focus()
	DriveMouse.apply(DriveMouse.wanted(driving, camera))
	if camera != null:
		camera.input_enabled = driving


func _on_data_ready() -> void:
	network = RoadNetwork.shared()
	relief = MacroRelief.shared()
	world_data = WorldData.shared()
	router = RoadRouter.new(network)
	streamer = WorldStreamer.new(network, relief, world_data, kit)
	add_child(streamer)
	spawn_game = spawn_transform(network, start_place)
	streamer.reset_origin(Vector2(spawn_game.origin.x, spawn_game.origin.z))
	streamer.rebased.connect(_on_rebased)
	phase = Phase.LOADING_TILES
	# Initial focus = spawn point (scene space).
	streamer.focus_tile = Vector2i(1 << 20, 0)
	streamer.update_focus(streamer.to_scene(spawn_game.origin))


## Spawn on the left lane of the first main corridor leaving `place`,
## facing away from the town (game space).
static func spawn_transform(net: RoadNetwork, place: StringName) -> Transform3D:
	var n: RoadNode = net.node(place)
	var best: RoadSegment = null
	if n != null:
		for sid: int in n.segments:
			var s: RoadSegment = net.segments[sid]
			if s.is_local or s.length < SPAWN_ALONG * 2.0:
				continue
			if best == null or s.lanes_per_dir > best.lanes_per_dir or (s.lanes_per_dir == best.lanes_per_dir and s.length > best.length):
				best = s
	if best == null:
		best = net.segments[0]
		n = net.nodes[best.a]
	var dir: int = 1 if best.a == n.id else -1
	var s_at: float = SPAWN_ALONG if dir > 0 else best.length - SPAWN_ALONG
	var fwd2: Vector2 = best.tangent_at(s_at) * float(dir)
	var p: Vector3 = best.world_at(s_at, best.lane_offset(dir, 0))
	p.y += 1.2
	var basis: Basis = Basis.looking_at(-Vector3(fwd2.x, 0, fwd2.y), Vector3.UP)
	return Transform3D(basis, p)


func _start_playing() -> void:
	world_hud.set_loading(false)
	truck = _career_truck()
	truck.player_controlled = true
	# Long-distance driving: automatic gear changes (Q/E still override).
	truck.auto_shift = true
	add_child(truck)
	truck.global_transform = Transform3D(spawn_game.basis, streamer.to_scene(spawn_game.origin))
	_last_town = start_place
	if _driven_truck != &"":
		career = CareerDrive.new(_driven_truck)
		career.set_network(network)
		career.apply_to_body(SimHost.world, truck)
	truck.vehicle_event.connect(_on_vehicle_event)
	TruckAudio.attach(truck)
	_add_headlights()
	camera = ChaseCamera.new()
	camera.target = truck
	camera.current = true
	add_child(camera)
	camera.global_position = truck.global_position - truck.global_transform.basis.z * 14.0 + Vector3.UP * 5.0
	mirror_rig = CabMirrorRig.attach(truck, camera)
	sky.camera = camera
	# Agent RNG is presentation-only: seeded from the clock, never from the
	# Sim's RNG streams (that would change the deterministic sim state).
	var sim: TrafficSim = TrafficSim.new(network, SimHost.world.traffic if SimHost.has_world() else TrafficMacro.new(world_data), relief,
		(SimHost.world.clock.game_seconds if SimHost.has_world() else 0) + 7)
	traffic = TrafficSystem.new()
	traffic.setup(sim, streamer, kit)
	add_child(traffic)
	hud.visible = true
	world_hud.set_dev_rows(false)
	map_panel = WorldMapPanel.create()
	map_panel.visible = false
	_add_ui(map_panel)
	map_panel.setup(network, world_data, quote_to)
	map_panel.route_chosen.connect(_on_route_chosen)
	map_panel.route_cleared.connect(func() -> void:
		route = null
		route_place = &"")
	streamer.max_frame_build_usec = 0
	phase = Phase.PLAYING
	var gp0: Vector3 = player_game_position()
	var fwd0: Vector3 = truck.global_transform.basis.z
	world_hud.update_minimap(network, Vector2(gp0.x, gp0.z), atan2(fwd0.x, -fwd0.z), route)
	_refresh_environment()
	# A new career's Chapter 1 opening (chapter card, the waiting call)
	# shows now that the road is on screen (item-e-audit G1).
	SimHost.flush_start_events()


func _add_headlights() -> void:
	for x: float in [-0.75, 0.75]:
		var l: SpotLight3D = SpotLight3D.new()
		l.position = Vector3(x, 0.4, 3.4)
		l.rotation = Vector3(deg_to_rad(-6.0), PI, 0)  # face +Z (truck forward)
		l.spot_range = 60.0
		l.spot_angle = 28.0
		l.light_energy = 3.0
		l.light_color = Color("fff3d6")
		l.shadow_enabled = false
		l.visible = false
		truck.add_child(l)
		_headlights.append(l)


func _apply_headlights() -> void:
	var mode: StringName = truck.headlight_mode if truck != null else &"auto"
	var on: bool = _night_env if mode == &"auto" else (mode != &"off")
	var high: bool = mode == &"high"
	for l: SpotLight3D in _headlights:
		l.visible = on
		l.spot_range = 105.0 if high else 60.0
		l.spot_angle = 32.0 if high else 28.0
		l.light_energy = 5.0 if high else 3.0


func player_game_position() -> Vector3:
	return truck.global_position + streamer.origin_offset


func _play(delta: float) -> void:
	var t0: int = Time.get_ticks_usec()
	kit.poll()
	streamer.update_focus(truck.global_position)
	worst_stream_usec = maxi(worst_stream_usec, streamer.last_frame_build_usec)
	var t1: int = Time.get_ticks_usec()
	var gp: Vector3 = player_game_position()
	var fwd: Vector3 = truck.global_transform.basis.z
	traffic.advance(delta, gp, fwd, truck.linear_velocity.dot(fwd))
	var t2: int = Time.get_ticks_usec()
	var t: Dictionary = truck.telemetry()
	var spd: float = absf(truck.speed_ms())
	if spd > 1.8:
		_has_driven = true
	if career != null:
		career.accumulate(delta, spd)
	var fat: float = SimHost.world.profile.fatigue if SimHost.has_world() else -1.0
	hud.show_telemetry(t, &"HUD_MODEL_CUSTOM_RIGID", fat)
	if SimHost.has_world():
		hud.show_aids(DriveAids.readouts(SimHost.world.profile, t, _aid_ctx))
	_minimap_timer += delta
	if _minimap_timer >= 0.16:
		_minimap_timer = 0.0
		world_hud.update_minimap(network, Vector2(gp.x, gp.z), atan2(fwd.x, -fwd.z), route)
	_env_timer += delta
	var env: bool = _env_timer >= ENV_REFRESH
	if env:
		_env_timer = 0.0
		_refresh_environment()
	var t3: int = Time.get_ticks_usec()
	# Per-frame cost breakdown (perf HUD, hitch probe attribution).
	frame_parts = {"stream_us": t1 - t0, "traffic_us": t2 - t1, "hud_env_us": t3 - t2, "env_refresh": env}
	perf.feed_parts(frame_parts)


func _refresh_environment() -> void:
	var gp: Vector3 = player_game_position()
	var g2: Vector2 = Vector2(gp.x, gp.z)
	region = relief.region_at(g2)
	var w: SimWorld = SimHost.world if SimHost.has_world() else null
	if w != null:
		sky.apply(w, region)
		streamer.set_wet(w.weather.asphalt_surface(region) == &"asphalt_wet")
		kit.set_wetness(w.weather.wetness_at(region))
		var rains: Dictionary = {}
		for r: StringName in WorldData.REGIONS:
			rains[r] = w.weather.rain_intensity(r)
		traffic.sim.set_conditions(w.clock.hour_of_day(), rains, w.clock.is_cane_season())
		# Physical promotion: company trucks driving nearby join the traffic
		# (every PROMOTE_EVERY refreshes; the query walks every active trip).
		_promote_count += 1
		if _promote_count % PROMOTE_EVERY == 0:
			traffic.sim.sync_fleet(FleetSim.promotion_candidates(w, g2))
		_night_env = SkyController.is_night(sky.hour_f) or sky.visibility_m < 600.0
		_apply_headlights()
		_aid_ctx = aid_context(w, region, _night_env)
	world_hud.show_world(world_view_model(g2, w))
	_check_arrival(g2)
	_check_yard(g2)
	if career != null and w != null and _driven_truck != &"":
		_toasts(career.roadside(w, network, g2, truck.linear_velocity.length(), truck, region))


## DriveAids context for the driven truck in the given region.
func aid_context(w: SimWorld, p_region: StringName, night: bool) -> Dictionary:
	var e: EngineModel = truck.spec.engine
	return {"weather": w.weather.condition_id(p_region), "visibility_m": w.weather.visibility_m(p_region), "night": night,
		"cargo_class": truck.cargo.cls if truck.cargo != null else &"", "tractor": truck.spec.is_tractor(),
		"eco_rpm": DriveAids.eco_band(e.idle_rpm, e.redline_rpm),
		"odc_dims": truck.cargo.odc_dims if truck.cargo != null else Vector3.ZERO}


## Stage 8 E5 (G1): contextual tutorial banner during Chapter 1's Pehla Load.
static func tutorial_view_model(w: SimWorld, has_route: bool, has_driven: bool) -> Dictionary:
	if w == null or w.story.quest_state(&"ch1_pehla_load") != StoryState.ACTIVE:
		return {}
	var k_journal: String = OS.get_keycode_string(InputSetup.key_for(&"open_journal"))
	var k_jobs: String = OS.get_keycode_string(InputSetup.key_for(&"open_jobs"))
	var k_map: String = OS.get_keycode_string(InputSetup.key_for(&"open_map"))
	var k_cam: String = OS.get_keycode_string(InputSetup.key_for(&"camera_next"))
	var k_help: String = OS.get_keycode_string(InputSetup.key_for(&"toggle_help"))
	if not w.story.current_node().is_empty() or not w.story.queue.is_empty():
		return {"key": &"HUD_TUT_CALL", "args": {"journal": k_journal}}
	if w.contracts.active_list().is_empty():
		return {"key": &"HUD_TUT_JOBS", "args": {"jobs": k_jobs, "journal": k_journal}}
	if not has_driven:
		return {"key": &"HUD_TUT_DRIVE", "args": {
			"park": OS.get_keycode_string(InputSetup.key_for(&"parking_brake")),
			"acc": OS.get_keycode_string(InputSetup.key_for(&"accelerate")),
			"brake": OS.get_keycode_string(InputSetup.key_for(&"brake")),
			"left": OS.get_keycode_string(InputSetup.key_for(&"steer_left")),
			"right": OS.get_keycode_string(InputSetup.key_for(&"steer_right")),
			"map": k_map,
		}}
	if not has_route:
		return {"key": &"HUD_TUT_ROUTE", "args": {"map": k_map, "cam": k_cam, "help": k_help}}
	return {"key": &"HUD_TUT_HAUL", "args": {"help": k_help, "journal": k_journal}}


## HUD view-model for a game-space position.
func world_view_model(g2: Vector2, w: SimWorld) -> Dictionary:
	var vm: Dictionary = {"traffic": traffic.agent_count() if traffic != null else 0,
		"help_key": OS.get_keycode_string(InputSetup.key_for(&"toggle_help"))}
	if w != null:
		vm["game_seconds"] = w.clock.game_seconds
		vm["season"] = w.clock.season()
		vm["weather"] = w.weather.condition_id(region)
		var active: Array[Dictionary] = ContractViews.active(w)
		if not active.is_empty():
			var ac: Dictionary = active[0]
			var card: Dictionary = ac["card"] as Dictionary
			vm["contract"] = {"cargo_key": card["cargo_key"], "to_key": card["to_key"],
				"step_key": ac["step_key"], "step_args": ac["step_args"], "hours_left": ac["hours_left"]}
		vm["tutorial"] = tutorial_view_model(w, route != null, _has_driven)
	var near: Dictionary = network.nearest(g2, 30.0)
	if not near.is_empty():
		var s: RoadSegment = network.segments[int(near["seg"])]
		vm["road_key"] = s.label_key if s.label_key != &"" else StringName(_corridor_name(s.corridor))
	var place: StringName = nearest_place(g2, 3000.0)
	if place != &"":
		vm["near_key"] = StringName(world_data.places[place]["name_key"])
	if route != null and route_place != &"":
		vm["route_key"] = StringName(world_data.places[route_place]["name_key"])
		vm["route_km"] = remaining_route_km(g2)
		vm["route_workshop"] = not workshop_guide.is_empty() and StringName(workshop_guide["place"]) == route_place
	return vm


func _corridor_name(corridor: StringName) -> String:
	for c: Variant in world_data.corridors_doc.get("corridors", []):
		var d: Dictionary = c
		if StringName(str(d.get("id", ""))) == corridor:
			return str(d.get("name_key", ""))
	return ""


func nearest_place(g2: Vector2, max_dist: float) -> StringName:
	var best: StringName = &""
	var best_d: float = max_dist
	for id: StringName in world_data.place_order:
		var pl: Dictionary = world_data.places[id]
		if String(pl["name_key"]) == "" or String(pl["kind"]) == "waypoint":
			continue
		var d: float = (pl["pos"] as Vector2).distance_to(g2)
		if d < best_d:
			best_d = d
			best = id
	return best


## Real-world km left on the active route from the nearest point on it.
func remaining_route_km(g2: Vector2) -> int:
	if route == null:
		return 0
	var best_i: int = -1
	var best_d: float = INF
	var best_frac: float = 0.0
	for i: int in route.segments.size():
		var s: RoadSegment = network.segments[route.segments[i]]
		var near: Dictionary = _nearest_on(s, g2)
		if float(near["dist"]) < best_d:
			best_d = float(near["dist"])
			best_i = i
			var frac: float = float(near["s"]) / maxf(s.length, 1.0)
			best_frac = frac if route.directions[i] > 0 else 1.0 - frac
	if best_i < 0:
		return 0
	var km: float = network.segments[route.segments[best_i]].real_km * (1.0 - best_frac)
	for j: int in range(best_i + 1, route.segments.size()):
		km += network.segments[route.segments[j]].real_km
	return roundi(km)


static func _nearest_on(s: RoadSegment, p: Vector2) -> Dictionary:
	var best: float = INF
	var best_s: float = 0.0
	var stride: int = maxi(1, s.points.size() / 40)
	for i: int in range(0, s.points.size(), stride):
		var d: float = s.points[i].distance_to(p)
		if d < best:
			best = d
			best_s = s.cum[i]
	return {"dist": best, "s": best_s}


func _check_arrival(g2: Vector2) -> void:
	_check_town(g2)
	if route_place == &"":
		return
	if (world_data.places[route_place]["pos"] as Vector2).distance_to(g2) < ARRIVE_RADIUS:
		if not workshop_guide.is_empty() and StringName(workshop_guide["place"]) == route_place:
			notify.emit(&"HUD_ROADSIDE_WORKSHOP_ARRIVED", {"place": StringName(world_data.places[route_place]["name_key"]),
				"key": OS.get_keycode_string(InputSetup.key_for(&"open_garage"))})
			_clear_workshop_guide()
		else:
			notify.emit(&"HUD_WORLD_ROUTE_ARRIVED", {"place": StringName(world_data.places[route_place]["name_key"])})
		route = null
		route_place = &""


## Stage 6 C: the yard the truck is in (workshop, dealer, depot plot, dock).
## Entering one says what it offers; standing still in a dock yard runs the
## contract steps waiting there, with `docked` when reversed into the bay.
func _check_yard(g2: Vector2) -> void:
	if career == null or _driven_truck == &"" or not SimHost.has_world():
		if camera != null:
			camera.parking_allowed = false
		return
	var y: Dictionary = YardRules.yard_at(career.yards(), g2)
	if camera != null:
		camera.parking_allowed = not y.is_empty()
	if y.is_empty():
		yard_here = {}
		return
	var fwd3: Vector3 = truck.global_transform.basis.z
	yard_stand = YardRules.stand(y, g2, Vector2(fwd3.x, fwd3.z), truck.spec.length_m * 0.5)
	var w: SimWorld = SimHost.world
	var waiting: bool = career.pending_docks(w).has(int(y["poi"]))
	if yard_here.is_empty() or int(yard_here["poi"]) != int(y["poi"]):
		yard_here = y
		_yard_still = 0
		_yard_hint(y, waiting)
	if not waiting:
		return
	_yard_still = _yard_still + 1 if absf(truck.speed_ms()) < YARD_STILL_MPS else 0
	if _yard_still >= YARD_DWELL_CHECKS:
		_yard_still = 0
		record_truck_use()
		_toasts(career.at_yard(w, y, yard_stand, truck, region))
		if career.pending_docks(w).is_empty():
			map_panel.map_view.highlight_poi(-1)


func _yard_hint(y: Dictionary, waiting: bool) -> void:
	var key: String = OS.get_keycode_string(InputSetup.key_for(&"open_garage"))
	var site: StringName = StringName(y["name_key"])
	match StringName(y["role"]):
		&"workshop":
			notify.emit(&"HUD_YARD_WORKSHOP", {"key": key})
		&"dealer":
			notify.emit(&"HUD_YARD_DEALER", {"key": key})
		&"depot":
			var own: StringName = _company_depot_at(StringName(y["place"]))
			if own != &"":
				notify.emit(&"HUD_YARD_DEPOT_OWN", {"depot": StringName(BusinessData.shared().depot(own)["name_key"]), "key": key})
			else:
				notify.emit(&"HUD_YARD_DEPOT", {"key": key})
		&"dock":
			if waiting:
				notify.emit(&"HUD_DOCK_REVERSE", {"site": site})


## The company's depot (leased or owned) in a town, or &"".
func _company_depot_at(place: StringName) -> StringName:
	if not SimHost.has_world():
		return &""
	for id: StringName in BusinessData.shared().depot_ids():
		if StringName(str(BusinessData.shared().depot(id).get("place", ""))) == place and SimHost.world.business.depots.has_depot(id):
			return id
	return &""


## Entering a town with a career truck: the wear so far is recorded and
## FleetCommands.ArriveAt moves the truck there (location for job boards,
## first-visit exploration XP).
func _check_town(g2: Vector2) -> void:
	var here: StringName = nearest_place(g2, ARRIVE_RADIUS)
	if here == &"" or here == _last_town:
		return
	_last_town = here
	if _driven_truck == &"" or not SimHost.has_world():
		return
	record_truck_use()
	SimHost.execute(FleetCommands.ArriveAt.new(_driven_truck, here))
	if career != null:
		_toasts(career.arrive(SimHost.world, here, truck, region))
		var docks: PackedInt32Array = career.pending_docks(SimHost.world, here)
		if not docks.is_empty() and workshop_guide.is_empty():
			map_panel.map_view.highlight_poi(docks[0])


## Roadside events: a failure on the road is reported to the Sim at once
## and the HUD says what to do (CareerDrive.on_failure).
func _on_vehicle_event(id: StringName) -> void:
	if String(id).begins_with("lights_"):
		_apply_headlights()
		notify.emit(StringName("HUD_" + String(id).to_upper()), {})
		return
	if String(id).begins_with("wipers_"):
		notify.emit(StringName("HUD_" + String(id).to_upper()), {})
		return
	if id == &"cruise_set":
		notify.emit(&"HUD_CRUISE_SET", {"kmh": int(round(truck.cruise_kmh))})
		return
	if id == &"cruise_off":
		notify.emit(&"HUD_CRUISE_OFF", {})
		return
	if career == null or not String(id).begins_with("failure_") or not SimHost.has_world():
		return
	record_truck_use()
	var key: String = OS.get_keycode_string(InputSetup.key_for(&"roadside_fix"))
	_toasts(career.on_failure(StringName(String(id).trim_prefix("failure_")), key, SimHost.world,
		OS.get_keycode_string(InputSetup.key_for(&"open_skills"))))
	if career.needs_workshop(SimHost.world):
		guide_to_workshop()


## Breakdown without Roadside Rescue: route the GPS to the nearest workshop
## by driving time and highlight it on the map (ServiceFinder). Returns the
## guide ({} when none is reachable).
func guide_to_workshop() -> Dictionary:
	var gp: Vector3 = player_game_position()
	var g2: Vector2 = Vector2(gp.x, gp.z)
	var found: Dictionary = ServiceFinder.nearest(network, router, nearest_node(g2), g2)
	if found.is_empty():
		notify.emit(&"HUD_ROADSIDE_NO_WORKSHOP", {})
		return {}
	workshop_guide = found
	route = found["route"]
	route_place = StringName(found["place"])
	map_panel.map_view.highlight_poi((found["poi"] as RoadPoi).id)
	notify.emit(&"HUD_ROADSIDE_WORKSHOP_GPS", {"place": StringName(world_data.places[route_place]["name_key"]),
		"km": maxi(1, roundi(float(found["real_km"])))})
	return found


func _clear_workshop_guide() -> void:
	workshop_guide = {}
	map_panel.map_view.highlight_poi(-1)


## Photo mode (Stage 6 F): freezes the world and flies a free camera around
## the truck; the HUD hides until it closes.
func open_photo_mode() -> PhotoMode:
	DriveMouse.release()
	var hide: Array[Node] = [ui_layer]
	var pm: PhotoMode = PhotoMode.new(truck, sky, camera, hide)
	pm.ui_theme = ui_theme
	add_child(pm)
	pm.announce.connect(func(key: StringName, args: Dictionary) -> void: notify.emit(key, args))
	pm.closed.connect(pm.queue_free)
	pm.enter()
	return pm


## The pause menu (Stage 7): pauses the tree (and so the Sim clock) and
## waits for Resume / Save / Settings / Exit / Quit.
func open_pause_menu() -> PauseMenu:
	if pause_menu != null:
		return pause_menu
	DriveMouse.release()
	_pause_was_paused = get_tree().paused
	get_tree().paused = true
	_pause_layer = CanvasLayer.new()
	_pause_layer.name = &"PauseLayer"
	_pause_layer.layer = 9
	_pause_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_pause_layer)
	pause_menu = PauseMenu.create()
	if ui_theme != null:
		pause_menu.theme = ui_theme
	_pause_layer.add_child(pause_menu)
	pause_menu.set_saveable(SimHost.career_id != "")
	pause_menu.resume_requested.connect(close_pause_menu)
	pause_menu.save_requested.connect(save_now)
	pause_menu.settings_requested.connect(func() -> void: _leave_for(&"settings"))
	pause_menu.exit_requested.connect(func() -> void:
		close_pause_menu()
		exit_requested.emit())
	pause_menu.quit_requested.connect(func() -> void: _leave_for(&"quit"))
	return pause_menu


func close_pause_menu() -> void:
	if pause_menu == null:
		return
	_pause_layer.queue_free()
	_pause_layer = null
	pause_menu = null
	get_tree().paused = _pause_was_paused


## Manual save (pause menu): the truck's use is recorded first so the save
## holds the wear, fuel and odometer of this drive.
func save_now() -> Error:
	record_truck_use()
	var err: Error = SaveService.save_active(&"manual")
	if err == OK:
		notify.emit(&"HUD_GAME_SAVED", {})
	else:
		notify.emit(&"ERR_SAVE_FAILED", {})
	return err


func _leave_for(screen: StringName) -> void:
	DriveMouse.release()
	close_pause_menu()
	record_truck_use()
	_driven_truck = &""
	screen_requested.emit(screen, {})


func _toasts(list: Array) -> void:
	for t: Variant in list:
		var pair: Array = t
		notify.emit(StringName(pair[0]), pair[1] as Dictionary)


## Route + RoutePanel view-model from the player to a place (map provider).
func quote_to(place_id: StringName) -> Dictionary:
	var gp: Vector3 = player_game_position()
	var from_node: int = nearest_node(Vector2(gp.x, gp.z))
	var to: RoadNode = network.node(place_id)
	if from_node < 0 or to == null:
		return {}
	var r: RoadRoute = router.find(from_node, to.id, RoadRouter.Metric.TIME)
	if not r.found:
		notify.emit(&"MAP_WORLD_NO_ROUTE_FOUND", {"place": StringName(world_data.places[place_id]["name_key"])})
		return {}
	var here: StringName = nearest_place(Vector2(gp.x, gp.z), 6000.0)
	var from_key: StringName = StringName(world_data.places[here]["name_key"]) if here != &"" else &"MAP_WORLD_YOU_ARE_HERE"
	var vm: Dictionary = r.quote(world_data.poi_rules(), TollTariff.AxleClass.TWO_AXLE, from_key, StringName(world_data.places[place_id]["name_key"]))
	return {"route": r, "vm": vm}


func nearest_node(g2: Vector2) -> int:
	var near: Dictionary = network.nearest(g2, 400.0)
	if near.is_empty():
		var best: int = -1
		var best_d: float = INF
		for n: RoadNode in network.nodes:
			var d: float = n.pos.distance_to(g2)
			if d < best_d:
				best_d = d
				best = n.id
		return best
	var s: RoadSegment = network.segments[int(near["seg"])]
	return s.b if float(near["s"]) > s.length * 0.5 else s.a


func _on_route_chosen(place_id: StringName, r: RoadRoute) -> void:
	route = r
	route_place = place_id
	notify.emit(&"HUD_WORLD_ROUTE_SET", {"place": StringName(world_data.places[place_id]["name_key"]), "km": roundi(r.real_km)})


func _on_rebased(delta: Vector3) -> void:
	if truck != null:
		var xf: Transform3D = truck.global_transform
		xf.origin -= delta
		var lv: Vector3 = truck.linear_velocity
		var av: Vector3 = truck.angular_velocity
		truck.global_transform = xf
		truck.linear_velocity = lv
		truck.angular_velocity = av
		truck.reset_physics_interpolation()
	if camera != null:
		camera.global_position -= delta
		camera.reset_physics_interpolation()


## Puts the truck back on the nearest lane, facing along the road.
## Puts the truck back on the nearest road lane. `force_dir` (+1/-1) picks
## the travel direction along the segment; 0 keeps the current heading.
func reset_to_road(force_dir: int = 0) -> void:
	var gp: Vector3 = player_game_position()
	var near: Dictionary = network.nearest(Vector2(gp.x, gp.z), 2000.0)
	if near.is_empty():
		truck.reset_to(Transform3D(spawn_game.basis, streamer.to_scene(spawn_game.origin)))
		return
	var s: RoadSegment = network.segments[int(near["seg"])]
	var t: Vector2 = s.tangent_at(float(near["s"]))
	var fwd: Vector3 = truck.global_transform.basis.z
	var dir: int = 1 if Vector2(fwd.x, fwd.z).dot(t) >= 0.0 else -1
	if force_dir != 0:
		dir = signi(force_dir)
	var p: Vector3 = s.world_at(float(near["s"]), s.lane_offset(dir, 0))
	p.y += 1.2
	var f2: Vector2 = t * float(dir)
	truck.reset_to(Transform3D(Basis.looking_at(-Vector3(f2.x, 0, f2.y), Vector3.UP), streamer.to_scene(p)))


## The career's active truck (spec with its body and fitted upgrades, its
## worn condition and paint) or, with no career, the LP1109 demo truck.
func _career_truck() -> TruckBody:
	var ft: FleetTruck = SimHost.world.fleet.active() if SimHost.has_world() else null
	if ft == null:
		return TruckBody.new(TruckSpec.sahyadri_lp1109(3000.0))
	var cat: TruckCatalog = TruckCatalog.shared()
	# Empty deck; CareerDrive.apply_to_body loads the contract cargo (and the
	# career's diesel) once the body is in the tree.
	var s: TruckSpec = ft.build_spec(cat)
	var body: TruckBody = TruckBody.new(s)
	body.condition = VehicleCondition.deserialize(ft.condition.serialize())
	body.paint = Color(ft.paint_hex(cat))
	body.look = TruckLook.from_fleet(ft, s)
	if s.has_meta(&"limiter_kmh"):
		body.speed_limit_kmh = float(s.get_meta(&"limiter_kmh"))
	body.exhaust_blend = DriveAids.exhaust_blend(SimHost.world.profile)
	_driven_truck = ft.id
	return body


## Writes the truck's wear and odometer back to the career (Sim command, so
## it is validated, journaled and saved like any other change).
func record_truck_use() -> void:
	if _driven_truck == &"" or truck == null or not SimHost.has_world():
		return
	var ft: FleetTruck = SimHost.world.fleet.truck(_driven_truck)
	if ft == null:
		return
	var use: Dictionary = career.take_use(truck) if career != null else {}
	SimHost.execute(FleetCommands.RecordTruckUse.new(_driven_truck, truck.condition.serialize(), use))
	if career != null and truck.powertrain != null:
		# Skills (fuel_mul) can make the Sim burn less than the gauge did.
		truck.powertrain.fuel_l = clampf(ft.fuel_l, 0.0, truck.spec.fuel_tank_l)


func _unhandled_input(event: InputEvent) -> void:
	if phase != Phase.PLAYING:
		if event.is_action_pressed(&"pause_menu"):
			exit_requested.emit()
		return
	if map_panel.visible:
		return
	if event.is_action_pressed(&"camera_next"):
		camera.cycle_mode()
	elif event.is_action_pressed(&"toggle_help"):
		world_hud.toggle_help()
	elif event.is_action_pressed(&"reset_vehicle"):
		reset_to_road()
	elif event.is_action_pressed(&"toggle_perf_hud"):
		perf.visible = not perf.visible
		hud.set_dev_rows(perf.visible)
		world_hud.set_dev_rows(perf.visible)
	elif event.is_action_pressed(&"photo_mode"):
		open_photo_mode()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"open_map"):
		var gp: Vector3 = player_game_position()
		var fwd: Vector3 = truck.global_transform.basis.z
		if SimHost.has_world():
			map_panel.map_view.set_story_targets(StoryViews.map_targets(SimHost.world))
		map_panel.open_at(Vector2(gp.x, gp.z), atan2(fwd.x, -fwd.z), route.segments if route != null else PackedInt32Array())
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"open_garage") and _driven_truck != &"":
		# In a workshop, dealer or depot yard the key opens that service
		# (Stage 6 C); elsewhere it opens the garage.
		record_truck_use()
		_driven_truck = &""
		var pick: Array = YARD_SCREENS.get(yard_here.get("role", &""), [&"garage", {}])
		screen_requested.emit(StringName(pick[0]), (pick[1] as Dictionary).duplicate())
	elif _driven_truck != &"" and (event.is_action_pressed(&"open_jobs") or event.is_action_pressed(&"open_skills")
			or event.is_action_pressed(&"open_profile") or event.is_action_pressed(&"open_journal")):
		# Career screens: the truck parks where it stands (its town is the
		# board shown) and the drive resumes from the yard with "Drive".
		var target: StringName = &"job_board"
		if event.is_action_pressed(&"open_skills"):
			target = &"skills"
		elif event.is_action_pressed(&"open_profile"):
			target = &"profile"
		elif event.is_action_pressed(&"open_journal"):
			target = &"dialogue"
		record_truck_use()
		_driven_truck = &""
		# After a breakdown without Roadside Rescue the skill tree opens on it.
		var params: Dictionary = {"focus_skill": RESCUE_SKILL} if target == &"skills" and not workshop_guide.is_empty() else {}
		screen_requested.emit(target, params)
	elif event.is_action_pressed(&"roadside_fix") and career != null and SimHost.has_world():
		record_truck_use()
		_toasts(career.roadside_fix(SimHost.world, truck, truck.speed_ms()))
		if career.needs_workshop(SimHost.world):
			if workshop_guide.is_empty():
				guide_to_workshop()
		elif not workshop_guide.is_empty():
			_clear_workshop_guide()
	elif event.is_action_pressed(&"rest_stop") and career != null and SimHost.has_world():
		var gp2: Vector3 = player_game_position()
		record_truck_use()
		_toasts(career.rest(SimHost.world, network, Vector2(gp2.x, gp2.z), truck.speed_ms(), region))
	elif event.is_action_pressed(&"pause_menu"):
		open_pause_menu()
		get_viewport().set_input_as_handled()
