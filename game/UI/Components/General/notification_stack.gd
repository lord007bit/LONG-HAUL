class_name NotificationStack
extends VBoxContainer
## Queue of toasts; at most max_visible on screen, the rest wait.
## Scene: notification_stack.tscn; toasts are runtime content (toast.tscn).

signal notification_shown(key: StringName)

const SCENE: String = "res://UI/Components/General/notification_stack.tscn"

@export var max_visible: int = 3
var _queue: Array[Dictionary] = []


static func create() -> NotificationStack:
	return Kit.instantiate(SCENE) as NotificationStack


func push(key: StringName, args: Dictionary = {}, severity: StatusBadge.Status = StatusBadge.Status.INFO, lifetime: float = 4.0) -> void:
	_queue.append({"key": key, "args": args, "severity": severity, "lifetime": lifetime})
	_pump()


func visible_count() -> int:
	var n: int = 0
	for c: Node in get_children():
		if c is Toast and not c.is_queued_for_deletion():
			n += 1
	return n


func queued_count() -> int:
	return _queue.size()


## The "dismiss notification" key (Stage 8 E1): closes the newest toast on
## screen, so nothing needs the mouse while driving. False if none is shown.
func dismiss_newest() -> bool:
	for i: int in range(get_child_count() - 1, -1, -1):
		var t: Toast = get_child(i) as Toast
		if t != null and not t.is_queued_for_deletion():
			t.dismiss()
			return true
	return false


func _pump() -> void:
	while visible_count() < max_visible and not _queue.is_empty():
		var d: Dictionary = _queue.pop_front()
		var t: Toast = Toast.create(d["key"], d["args"], d["severity"], d["lifetime"])
		t.dismissed.connect(func() -> void: _pump.call_deferred())
		add_child(t)
		notification_shown.emit(d["key"])
