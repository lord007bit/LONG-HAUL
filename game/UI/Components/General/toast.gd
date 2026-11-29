class_name Toast
extends PanelContainer
## A single notification with severity and auto-dismiss.
## Scene: toast.tscn (close button and lifetime timer wired there).

signal dismissed

const SCENE: String = "res://UI/Components/General/toast.tscn"

@export var badge: StatusBadge
@export var message: LocLabel
@export var close_button: LocButton
@export var lifetime_timer: Timer
@export var lifetime_s: float = 4.0


static func create(key: StringName = &"", args: Dictionary = {}, severity: StatusBadge.Status = StatusBadge.Status.INFO, p_lifetime: float = 4.0) -> Toast:
	var t: Toast = Kit.instantiate(SCENE) as Toast
	t.lifetime_s = p_lifetime
	t.badge.set_status(severity, StringName("UI_COMMON_SEVERITY_%s" % StatusBadge.Status.keys()[severity]))
	t.message.set_key(key, args)
	return t


func _ready() -> void:
	if lifetime_s > 0.0:
		lifetime_timer.start(lifetime_s)


func dismiss() -> void:
	if is_queued_for_deletion():
		return
	dismissed.emit()
	queue_free()
