class_name ProgressMeter
extends VBoxContainer
## Labelled progress bar with warn/error thresholds (fuel, condition, capacity).
## Values are integers (e.g. per-mille, litres) supplied by view-models.
## Scene: progress_meter.tscn; label, range and thresholds are Inspector properties.

signal threshold_crossed(level: StatusBadge.Status)

const SCENE: String = "res://UI/Components/Data/progress_meter.tscn"

@export var label: LocLabel
@export var bar: ProgressBar
@export var value_label: LocLabel
@export var label_key: StringName = &"":
	set(v):
		label_key = v
		if label != null:
			label.key = v
@export var max_value: float = 100.0:
	set(v):
		max_value = v
		if bar != null:
			bar.max_value = v
@export var warn_below: float = -INF
@export var error_below: float = -INF
## true: high values are bad (fatigue, utilisation).
@export var invert: bool = false
var level: StatusBadge.Status = StatusBadge.Status.OK


static func create(p_key: StringName = &"", p_max_value: float = 100.0) -> ProgressMeter:
	var m: ProgressMeter = Kit.instantiate(SCENE) as ProgressMeter
	m.label_key = p_key
	m.max_value = p_max_value
	return m


func set_thresholds(p_warn: float, p_error: float, p_invert: bool = false) -> void:
	warn_below = p_warn
	error_below = p_error
	invert = p_invert
	_update_level()


func set_value(v: float, value_key: StringName = &"UI_COMMON_PERCENT_VALUE", value_args: Dictionary = {}) -> void:
	bar.value = clampf(v, bar.min_value, bar.max_value)
	var a: Dictionary = value_args.duplicate()
	if a.is_empty():
		a = {"value": int(round(bar.value / bar.max_value * 100.0))}
	value_label.set_key(value_key, a)
	_update_level()


func ratio() -> float:
	return bar.value / bar.max_value if bar.max_value > 0.0 else 0.0


func _update_level() -> void:
	var v: float = bar.value
	var new_level: StatusBadge.Status = StatusBadge.Status.OK
	if invert:
		if v >= error_below:
			new_level = StatusBadge.Status.ERROR
		elif v >= warn_below:
			new_level = StatusBadge.Status.WARN
	else:
		if v <= error_below:
			new_level = StatusBadge.Status.ERROR
		elif v <= warn_below:
			new_level = StatusBadge.Status.WARN
	var fill_name: StringName = &"accent"
	if new_level == StatusBadge.Status.WARN:
		fill_name = &"warn"
	elif new_level == StatusBadge.Status.ERROR:
		fill_name = &"error"
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = ThemeFactory.color(self, fill_name)
	sb.set_corner_radius_all(UiTokens.RADIUS[&"sm"])
	bar.add_theme_stylebox_override("fill", sb)
	if new_level != level:
		level = new_level
		threshold_crossed.emit(level)


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		label_key = label_key
		max_value = max_value
		_update_level()
