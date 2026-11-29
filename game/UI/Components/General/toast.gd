class_name Toast
extends PanelContainer
## A single notification with severity and auto-dismiss.

signal dismissed

var badge: StatusBadge
var message: LocLabel
var close_button: LocButton
var lifetime_s: float = 4.0
var _timer: Timer


func _init(key: StringName = &"", args: Dictionary = {}, severity: StatusBadge.Status = StatusBadge.Status.INFO, p_lifetime: float = 4.0) -> void:
	theme_type_variation = &"PanelHud"
	lifetime_s = p_lifetime
	var h: HBoxContainer = Kit.hbox()
	add_child(h)
	badge = StatusBadge.new(severity, StringName("UI_COMMON_SEVERITY_%s" % StatusBadge.Status.keys()[severity]))
	h.add_child(badge)
	message = LocLabel.new(key, args)
	message.custom_minimum_size = Vector2(220, 0)
	Kit.expand(message)
	h.add_child(message)
	close_button = LocButton.new(&"UI_COMMON_DISMISS", &"ButtonGhost")
	close_button.pressed.connect(dismiss)
	h.add_child(close_button)
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.timeout.connect(dismiss)
	add_child(_timer)


func _ready() -> void:
	if lifetime_s > 0.0:
		_timer.start(lifetime_s)


func dismiss() -> void:
	if is_queued_for_deletion():
		return
	dismissed.emit()
	queue_free()
