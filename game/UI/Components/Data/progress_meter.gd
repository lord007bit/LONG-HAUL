class_name ProgressMeter
extends VBoxContainer
## Labelled progress bar with warn/error thresholds (fuel, condition, capacity).
## Values are integers (e.g. per-mille, litres) supplied by view-models.

signal threshold_crossed(level: StatusBadge.Status)

var label: LocLabel
var bar: ProgressBar
var value_label: LocLabel
var warn_below: float = -INF
var error_below: float = -INF
var invert: bool = false   # true: high values are bad (fatigue, utilisation)
var level: StatusBadge.Status = StatusBadge.Status.OK


func _init(p_key: StringName = &"", max_value: float = 100.0) -> void:
	var head: HBoxContainer = Kit.hbox()
	add_child(head)
	label = LocLabel.new(p_key, {}, &"LabelCaption")
	Kit.expand(label)
	head.add_child(label)
	value_label = LocLabel.new(&"", {}, &"LabelCaption")
	value_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	head.add_child(value_label)
	bar = ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = max_value
	bar.custom_minimum_size = Vector2(0, 8)
	add_child(bar)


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
