class_name NotificationStack
extends VBoxContainer
## Queue of toasts; at most max_visible on screen, the rest wait.

signal notification_shown(key: StringName)

var max_visible: int = 3
var _queue: Array[Dictionary] = []


func _init() -> void:
	alignment = BoxContainer.ALIGNMENT_END
	mouse_filter = Control.MOUSE_FILTER_IGNORE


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


func _pump() -> void:
	while visible_count() < max_visible and not _queue.is_empty():
		var d: Dictionary = _queue.pop_front()
		var t: Toast = Toast.new(d["key"], d["args"], d["severity"], d["lifetime"])
		t.dismissed.connect(func() -> void: _pump.call_deferred())
		add_child(t)
		notification_shown.emit(d["key"])
