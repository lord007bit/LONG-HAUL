class_name BenchRoute
extends Node
## Stage 7 S7-F: the benchmark route (performance-strategy: Pune -> Solapur).
## Start the game with
##   -- --bench-route [--bench-speed-kmh=90] [--bench-max-s=0] [--bench-tier=low|medium|high|ultra]
## and it opens the real open world at Pune at dusk in light rain with dense
## traffic, sets the route to Solapur and
## carries the player's truck along it at a steady speed (kinematic, so every
## run is identical) with streaming, traffic, weather, sky and HUD all live.
## Frame times are measured for the whole run; the report (average fps, 1 %
## and 0.1 % lows, worst frame, hitches, stream / traffic cost, memory) is
## printed and written to user://bench/route_<time>.json, then the game quits.
## Targets (performance-strategy): low / medium tier = Minimum (30 fps,
## 1 % low >= 24); high / ultra = Recommended (60 fps, 1 % low >= 45).
## --bench-max-s=0 drives the whole route.

const ARG: String = "--bench-route"
const FROM: StringName = &"pune"
const TO: StringName = &"solapur"
const LOAD_TIMEOUT_S: float = 300.0
const SAMPLE_SPACING_M: float = 2.0
const HITCH_MS: float = 50.0
## Conditions (performance-strategy §5): dusk to night, light rain, dense
## traffic. The game clock runs from START_HOUR to END_HOUR over the drive.
const START_HOUR: float = 18.5
const END_HOUR: float = 20.5
const RAIN: StringName = &"rain"
const TARGETS: Dictionary = {
	"low": {"name": "Minimum", "fps": 30.0, "p1": 24.0}, "medium": {"name": "Minimum", "fps": 30.0, "p1": 24.0},
	"high": {"name": "Recommended", "fps": 60.0, "p1": 45.0}, "ultra": {"name": "Recommended", "fps": 60.0, "p1": 45.0},
}
## Stage 8 item E (owner-approved 2026-12-01, item-e-audit section 2): per-tier
## targets on the integrated-GPU test machine, alongside the D-4 class above.
## Ultra has no iGPU target (its look stays unchanged). Every tier: no frame
## over HITCH_MS once the world has loaded.
const IGPU_TARGETS: Dictionary = {
	"low": {"fps": 60.0, "p1": 45.0}, "medium": {"fps": 45.0, "p1": 30.0}, "high": {"fps": 30.0, "p1": 24.0},
}

var app: AppRoot
var speed_mps: float = 90.0 / 3.6
var max_s: float = 0.0
var tier: String = ""
var world: OpenWorld
var path: PackedVector3Array = []
var cum: PackedFloat64Array = []
var dist: float = 0.0
var running: bool = false
var frames_ms: PackedFloat32Array = []
var stream_us: PackedInt32Array = []
var traffic_us: PackedInt32Array = []
var _last_usec: int = 0
var _start_usec: int = 0
var _idx: int = 0
var _mem_peak: float = 0.0
var _vram_peak: float = 0.0


static func requested() -> bool:
	return OS.get_cmdline_user_args().has(ARG)


static func arg_value(name: String, fallback: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(name + "="):
			return a.substr(name.length() + 1)
	return fallback


func _init(p_app: AppRoot) -> void:
	app = p_app
	name = &"BenchRoute"
	speed_mps = float(arg_value("--bench-speed-kmh", "90")) / 3.6
	max_s = float(arg_value("--bench-max-s", "0"))
	tier = arg_value("--bench-tier", "")


func _ready() -> void:
	_run.call_deferred()


func _say(msg: String) -> void:
	print("BENCH_ROUTE ", msg)


func _run() -> void:
	if tier != "":
		SettingsService.apply_graphics_tier(tier)
	else:
		tier = String(SettingsService.get_value("graphics", "tier"))
	_say("start: Godot %s, %s, renderer %s, GPU %s, tier %s" % [Engine.get_version_info()["string"], OS.get_name(),
		RenderingServer.get_current_rendering_method(), RenderingServer.get_video_adapter_name(), tier])
	# A throwaway starter career that is never saved; the Sim clock stays
	# paused so no story event or phone call interrupts the run.
	SimHost.new_career(4242)
	SimHost.career_id = ""
	set_conditions(SimHost.world)
	world = OpenWorld.new(FROM)
	app._enter_world(world)
	SimHost.paused = true
	var t0: int = Time.get_ticks_msec()
	while world.phase != OpenWorld.Phase.PLAYING and Time.get_ticks_msec() - t0 < int(LOAD_TIMEOUT_S * 1000.0):
		await get_tree().process_frame
	if world.phase != OpenWorld.Phase.PLAYING:
		_say("FAIL open world did not load")
		get_tree().quit(1)
		return
	_say("loaded in %d ms" % (Time.get_ticks_msec() - t0))
	var vm: Dictionary = world.quote_to(TO)
	if vm.is_empty():
		_say("FAIL no route %s -> %s" % [FROM, TO])
		get_tree().quit(1)
		return
	var route: RoadRoute = vm["route"]
	world._on_route_chosen(TO, route)
	build_path(world.network, route)
	_say("route: %d segments, %.1f game km (%.0f real km), %d samples" % [route.segments.size(), cum[cum.size() - 1] / 1000.0, route.real_km, path.size()])
	world.truck.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	world.truck.freeze = true
	running = true
	_start_usec = Time.get_ticks_usec()
	_last_usec = _start_usec


## Samples the route (game coordinates, driving lane) every SAMPLE_SPACING_M.
func build_path(net: RoadNetwork, route: RoadRoute) -> void:
	path.clear()
	cum.clear()
	var total: float = 0.0
	for i: int in route.segments.size():
		var seg: RoadSegment = net.segments[route.segments[i]]
		var dir: int = route.directions[i] if i < route.directions.size() else 1
		var n: int = maxi(1, ceili(seg.length / SAMPLE_SPACING_M))
		for k: int in n + 1:
			var s: float = seg.length * float(k) / float(n)
			if dir < 0:
				s = seg.length - s
			var p: Vector3 = seg.world_at(s, seg.lane_offset(dir, 0))
			if not path.is_empty():
				var d: float = Vector2(p.x, p.z).distance_to(Vector2(path[path.size() - 1].x, path[path.size() - 1].z))
				if d < 0.01:
					continue
				total += d
			path.append(p)
			cum.append(total)


## Dusk on the throwaway world, light rain in every region (held for the run:
## the Sim is paused, so the weather never steps) and the busiest regional
## congestion.
static func set_conditions(w: SimWorld) -> void:
	var day_start: int = w.clock.game_seconds - w.clock.game_seconds % SimClock.SECONDS_PER_DAY
	var dusk: int = day_start + int(START_HOUR * SimClock.SECONDS_PER_HOUR)
	if dusk < w.clock.game_seconds:
		dusk += SimClock.SECONDS_PER_DAY
	w.clock.advance(dusk - w.clock.game_seconds)
	var rain: int = WeatherState.CONDITION_IDS.find(RAIN)
	for r: int in w.weather.condition.size():
		w.weather.force(r, rain)
	for r2: int in w.traffic.congestion.size():
		w.traffic.congestion[r2] = TrafficMacro.CONGESTION_MAX


## Moves the game clock along with the drive (dusk -> night).
func _advance_clock(progress: float) -> void:
	var w: SimWorld = SimHost.world
	var day_start: int = w.clock.game_seconds - w.clock.game_seconds % SimClock.SECONDS_PER_DAY
	var want: int = day_start + int(lerpf(START_HOUR, END_HOUR, clampf(progress, 0.0, 1.0)) * SimClock.SECONDS_PER_HOUR)
	if want > w.clock.game_seconds:
		w.clock.advance(want - w.clock.game_seconds)


func _physics_process(delta: float) -> void:
	if not running:
		return
	dist += speed_mps * delta
	var end: float = cum[cum.size() - 1]
	var elapsed: float = float(Time.get_ticks_usec() - _start_usec) / 1e6
	if dist >= end or (max_s > 0.0 and elapsed >= max_s):
		_finish()
		return
	_advance_clock(elapsed / max_s if max_s > 0.0 else dist / end)
	while _idx < cum.size() - 2 and cum[_idx + 1] < dist:
		_idx += 1
	var a: Vector3 = path[_idx]
	var b: Vector3 = path[_idx + 1]
	var t: float = clampf((dist - cum[_idx]) / maxf(cum[_idx + 1] - cum[_idx], 0.001), 0.0, 1.0)
	var p: Vector3 = a.lerp(b, t)
	p.y += 1.2
	var f: Vector3 = Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
	world.truck.global_transform = Transform3D(Basis.looking_at(-f, Vector3.UP), world.streamer.to_scene(p))


func _process(_delta: float) -> void:
	if not running:
		return
	var now: int = Time.get_ticks_usec()
	frames_ms.append(float(now - _last_usec) / 1000.0)
	_last_usec = now
	stream_us.append(int(world.frame_parts.get("stream_us", 0)))
	traffic_us.append(int(world.frame_parts.get("traffic_us", 0)))
	_mem_peak = maxf(_mem_peak, Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0)
	_vram_peak = maxf(_vram_peak, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0)


## Frames per second of the slowest `frac` of frames (1 % low = 0.01).
static func low_fps(ms: PackedFloat32Array, frac: float) -> float:
	if ms.is_empty():
		return 0.0
	var sorted: PackedFloat32Array = ms.duplicate()
	sorted.sort()
	var n: int = maxi(1, int(ceil(float(sorted.size()) * frac)))
	var total: float = 0.0
	for i: int in n:
		total += sorted[sorted.size() - 1 - i]
	return 1000.0 / (total / float(n))


static func max_i(v: PackedInt32Array) -> int:
	var m: int = 0
	for x: int in v:
		m = maxi(m, x)
	return m


## The iGPU verdict for a tier: null when the tier has no iGPU target.
static func igpu_verdict(p_tier: String, avg: float, p1: float, worst_ms: float) -> Variant:
	if not IGPU_TARGETS.has(p_tier):
		return null
	var t: Dictionary = IGPU_TARGETS[p_tier]
	return avg >= float(t["fps"]) and p1 >= float(t["p1"]) and worst_ms <= HITCH_MS


static func mean_i(v: PackedInt32Array) -> float:
	var s: float = 0.0
	for x: int in v:
		s += x
	return s / maxf(1.0, float(v.size()))


func report() -> Dictionary:
	var total_ms: float = 0.0
	var worst: float = 0.0
	var hitches: int = 0
	for m: float in frames_ms:
		total_ms += m
		worst = maxf(worst, m)
		if m > HITCH_MS:
			hitches += 1
	var target: Dictionary = TARGETS.get(tier, TARGETS["medium"])
	var avg: float = 1000.0 * frames_ms.size() / maxf(total_ms, 0.001)
	var p1: float = low_fps(frames_ms, 0.01)
	return {
		"route": "%s -> %s" % [FROM, TO], "speed_kmh": speed_mps * 3.6, "km_driven": dist / 1000.0,
		"route_km": cum[cum.size() - 1] / 1000.0 if not cum.is_empty() else 0.0,
		"seconds": total_ms / 1000.0, "frames": frames_ms.size(),
		"avg_fps": avg, "p1_low_fps": p1, "p01_low_fps": low_fps(frames_ms, 0.001),
		"worst_frame_ms": worst, "hitches_over_50ms": hitches,
		"stream_us_avg": mean_i(stream_us), "traffic_us_avg": mean_i(traffic_us),
		"stream_us_max": max_i(stream_us), "traffic_us_max": max_i(traffic_us),
		# Static memory is tracked only by debug builds (0 in release): null there.
		"static_mem_peak_mb": _mem_peak if PerfHud.memory_available() else null, "video_mem_peak_mb": _vram_peak,
		"tier": tier, "target": target, "meets_target": avg >= float(target["fps"]) and p1 >= float(target["p1"]),
		"igpu_target": IGPU_TARGETS.get(tier, null), "meets_igpu_target": igpu_verdict(tier, avg, p1, worst),
		"godot": Engine.get_version_info()["string"], "os": OS.get_name(), "renderer": RenderingServer.get_current_rendering_method(),
		"gpu": RenderingServer.get_video_adapter_name(), "cpu": OS.get_processor_name(), "cores": OS.get_processor_count(),
		"headless": DisplayServer.get_name() == "headless",
		"conditions": {"hours": [START_HOUR, END_HOUR], "weather": String(RAIN), "congestion": TrafficMacro.CONGESTION_MAX,
			"hour_at_end": SimHost.world.clock.hour_of_day() if SimHost.has_world() else -1},
		"window": str(get_viewport().get_visible_rect().size),
	}


func _finish() -> void:
	running = false
	var r: Dictionary = report()
	DirAccess.make_dir_recursive_absolute("user://bench")
	var file: String = "user://bench/route_%s.json" % Time.get_datetime_string_from_system().replace(":", "-")
	var f: FileAccess = FileAccess.open(file, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(r, "  ", true) + "\n")
		f.close()
	_say("result %s" % JSON.stringify(r, "", true))
	_say("avg %.1f fps, 1%% low %.1f, 0.1%% low %.1f, worst %.1f ms, %d hitches > 50 ms; %s target (%s) %s; report %s" % [
		r["avg_fps"], r["p1_low_fps"], r["p01_low_fps"], r["worst_frame_ms"], r["hitches_over_50ms"], r["target"]["name"], tier,
		"MET" if r["meets_target"] else "NOT MET", ProjectSettings.globalize_path(file)])
	_say("report=%s" % ProjectSettings.globalize_path(file))
	app.show_screen(&"quit")
