class_name PerfHud
extends PanelContainer
## Performance overlay (F3). Scene: perf_hud.tscn holds one KeyValueRow per
## entry of ROWS under `rows_box`; this script samples and writes the values.
##
## Stage 8 E1 (item-e-audit P7): Godot's TIME_PROCESS is the *slowest*
## process+render step of the last second without physics, and
## TIME_PHYSICS_PROCESS is the slowest single physics step, so the overlay
## measures frame times itself over a one-second window (average and worst),
## reads the GPU and CPU render times of the viewport (measure-render-time,
## on only while the overlay is shown) and shows physics as "slowest step"
## plus "steps per frame". Static memory exists only in debug builds
## (Performance.MEMORY_STATIC is 0 in release), so that row is hidden there.
## The open world feeds its per-frame streaming / traffic cost (frame_parts)
## through feed_parts(); those rows stay hidden elsewhere.

const SCENE: String = "res://UI/Screens/perf_hud.tscn"
const ROWS: Array[StringName] = [
	&"PERF_FPS", &"PERF_FRAME_AVG_MS", &"PERF_FRAME_WORST_MS", &"PERF_GPU_MS", &"PERF_CPU_RENDER_MS",
	&"PERF_PHYSICS_STEP_MS", &"PERF_PHYSICS_STEPS", &"PERF_STREAM_MS", &"PERF_TRAFFIC_MS",
	&"PERF_DRAW_CALLS", &"PERF_OBJECTS", &"PERF_VIDEO_MEM_MB", &"PERF_STATIC_MEM_MB",
]
## Rows that need the open world's frame_parts.
const WORLD_ROWS: Array[StringName] = [&"PERF_STREAM_MS", &"PERF_TRAFFIC_MS"]
const WINDOW_S: float = 1.0

@export var rows_box: VBoxContainer
var rows: Dictionary = {}

## Rolling one-second window (frame times in ms) and the last finished one.
var _win_time: float = 0.0
var _win_frames: int = 0
var _win_sum_ms: float = 0.0
var _win_worst_ms: float = 0.0
var _win_stream_ms: float = 0.0
var _win_traffic_ms: float = 0.0
var _win_steps: int = 0
var _last_physics_frame: int = -1
var _last: Dictionary = {"avg": 0.0, "worst": 0.0, "stream": 0.0, "traffic": 0.0, "steps": 0.0}
var _has_parts: bool = false
var _measuring: bool = false


static func create() -> PerfHud:
	return Kit.instantiate(SCENE) as PerfHud


## Static memory is tracked only by debug builds of the engine.
static func memory_available() -> bool:
	return OS.is_debug_build()


## Per-frame cost breakdown from OpenWorld (stream_us, traffic_us).
func feed_parts(parts: Dictionary) -> void:
	_has_parts = true
	_win_stream_ms = maxf(_win_stream_ms, float(parts.get("stream_us", 0)) / 1000.0)
	_win_traffic_ms = maxf(_win_traffic_ms, float(parts.get("traffic_us", 0)) / 1000.0)


## Adds one frame to the window; rolls the window every WINDOW_S seconds.
func add_frame(delta: float) -> void:
	var ms: float = delta * 1000.0
	# Physics steps actually run this frame (capped by the project's
	# max_physics_steps_per_frame), counted, not estimated from fps.
	var pf: int = Engine.get_physics_frames()
	if _last_physics_frame >= 0:
		_win_steps += pf - _last_physics_frame
	_last_physics_frame = pf
	_win_time += delta
	_win_frames += 1
	_win_sum_ms += ms
	_win_worst_ms = maxf(_win_worst_ms, ms)
	if _win_time >= WINDOW_S:
		_last = {"avg": _win_sum_ms / float(maxi(_win_frames, 1)), "worst": _win_worst_ms,
			"stream": _win_stream_ms, "traffic": _win_traffic_ms, "steps": float(_win_steps) / float(maxi(_win_frames, 1))}
		_win_steps = 0
		_win_time = 0.0
		_win_frames = 0
		_win_sum_ms = 0.0
		_win_worst_ms = 0.0
		_win_stream_ms = 0.0
		_win_traffic_ms = 0.0


func sample() -> Dictionary:
	var fps: float = Performance.get_monitor(Performance.TIME_FPS)
	var out: Dictionary = {
		&"PERF_FPS": fps,
		&"PERF_FRAME_AVG_MS": float(_last["avg"]),
		&"PERF_FRAME_WORST_MS": float(_last["worst"]),
		&"PERF_GPU_MS": 0.0,
		&"PERF_CPU_RENDER_MS": 0.0,
		&"PERF_PHYSICS_STEP_MS": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		&"PERF_PHYSICS_STEPS": float(_last["steps"]),
		&"PERF_STREAM_MS": float(_last["stream"]),
		&"PERF_TRAFFIC_MS": float(_last["traffic"]),
		&"PERF_DRAW_CALLS": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		&"PERF_OBJECTS": Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		&"PERF_VIDEO_MEM_MB": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		&"PERF_STATIC_MEM_MB": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
	}
	if is_inside_tree():
		var vp: RID = get_viewport().get_viewport_rid()
		out[&"PERF_GPU_MS"] = RenderingServer.viewport_get_measured_render_time_gpu(vp)
		out[&"PERF_CPU_RENDER_MS"] = RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
	return out


func _process(delta: float) -> void:
	add_frame(delta)
	_set_measuring(visible)
	if not visible:
		return
	(rows[&"PERF_STATIC_MEM_MB"] as KeyValueRow).visible = memory_available()
	for k: StringName in WORLD_ROWS:
		(rows[k] as KeyValueRow).visible = _has_parts
	var s: Dictionary = sample()
	for k: StringName in s.keys():
		(rows[k] as KeyValueRow).set_value(&"UI_COMMON_DECIMAL_VALUE", {"value": "%.1f" % float(s[k])})


## Render-time measurement costs a little, so it runs only while shown.
func _set_measuring(on: bool) -> void:
	if on == _measuring or not is_inside_tree():
		return
	_measuring = on
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), on)


func _exit_tree() -> void:
	_set_measuring(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		# The scene's rows must match ROWS one-to-one (checked by test_scene_contract).
		for r: Node in rows_box.get_children():
			var row: KeyValueRow = r as KeyValueRow
			if row != null:
				rows[row.label_key] = row
