class_name PerfHud
extends PanelContainer
## Performance overlay (F3): Godot Performance monitors (verified enum names).
## Scene: perf_hud.tscn holds one KeyValueRow per monitor, in MONITORS order,
## under `rows_box`; this script samples and writes the values.

const SCENE: String = "res://UI/Screens/perf_hud.tscn"
const MONITORS: Array[Array] = [
	[&"PERF_FPS", Performance.TIME_FPS],
	[&"PERF_FRAME_MS", Performance.TIME_PROCESS],
	[&"PERF_PHYSICS_MS", Performance.TIME_PHYSICS_PROCESS],
	[&"PERF_DRAW_CALLS", Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME],
	[&"PERF_OBJECTS", Performance.RENDER_TOTAL_OBJECTS_IN_FRAME],
	[&"PERF_VIDEO_MEM_MB", Performance.RENDER_VIDEO_MEM_USED],
	[&"PERF_STATIC_MEM_MB", Performance.MEMORY_STATIC],
]

@export var rows_box: VBoxContainer
var rows: Dictionary = {}


static func create() -> PerfHud:
	return Kit.instantiate(SCENE) as PerfHud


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


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		# The scene's rows must match MONITORS one-to-one (checked by test_components).
		for r: Node in rows_box.get_children():
			var row: KeyValueRow = r as KeyValueRow
			if row != null:
				rows[row.label_key] = row
