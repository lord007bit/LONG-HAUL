class_name PerfHud
extends PanelContainer
## Performance overlay (F3): Godot Performance monitors (verified enum names).

var rows: Dictionary = {}
const MONITORS: Array[Array] = [
	[&"PERF_FPS", Performance.TIME_FPS],
	[&"PERF_FRAME_MS", Performance.TIME_PROCESS],
	[&"PERF_PHYSICS_MS", Performance.TIME_PHYSICS_PROCESS],
	[&"PERF_DRAW_CALLS", Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME],
	[&"PERF_OBJECTS", Performance.RENDER_TOTAL_OBJECTS_IN_FRAME],
	[&"PERF_VIDEO_MEM_MB", Performance.RENDER_VIDEO_MEM_USED],
	[&"PERF_STATIC_MEM_MB", Performance.MEMORY_STATIC],
]


func _init() -> void:
	theme_type_variation = &"PanelHud"
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	position = Vector2(-280, 12)
	custom_minimum_size = Vector2(260, 0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	var v: VBoxContainer = Kit.vbox(2)
	add_child(v)
	for m: Array in MONITORS:
		var r: KeyValueRow = KeyValueRow.new(m[0])
		rows[m[0]] = r
		v.add_child(r)


func sample() -> Dictionary:
	var out: Dictionary = {}
	for m: Array in MONITORS:
		var val: float = Performance.get_monitor(m[1])
		if m[1] == Performance.TIME_PROCESS or m[1] == Performance.TIME_PHYSICS_PROCESS:
			val *= 1000.0
		elif m[1] == Performance.RENDER_VIDEO_MEM_USED or m[1] == Performance.MEMORY_STATIC:
			val /= 1048576.0
		out[m[0]] = val
	return out


func _process(_delta: float) -> void:
	if not visible:
		return
	var s: Dictionary = sample()
	for k: StringName in s.keys():
		(rows[k] as KeyValueRow).set_value(&"UI_COMMON_DECIMAL_VALUE", {"value": "%.1f" % float(s[k])})
