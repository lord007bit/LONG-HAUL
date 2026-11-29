class_name TabNav
extends HBoxContainer
## Tab strip (String-ID captions). Left/right keys move between tabs.

signal tab_changed(index: int, tab_id: StringName)

var current: int = -1
var _ids: Array[StringName] = []
var _buttons: Array[LocButton] = []
var _group: ButtonGroup = ButtonGroup.new()


func set_tabs(tabs: Array[Dictionary]) -> void:   # [{id, key}]
	for b: LocButton in _buttons:
		b.queue_free()
		remove_child(b)
	_buttons.clear()
	_ids.clear()
	for t: Dictionary in tabs:
		var b: LocButton = LocButton.new(t["key"], &"ButtonGhost")
		b.toggle_mode = true
		b.button_group = _group
		var idx: int = _buttons.size()
		b.pressed.connect(select.bind(idx))
		add_child(b)
		_buttons.append(b)
		_ids.append(t["id"])
	current = -1
	if not _buttons.is_empty():
		select(0)


func select(index: int) -> void:
	if index < 0 or index >= _buttons.size() or index == current:
		return
	current = index
	_buttons[index].set_pressed_no_signal(true)
	tab_changed.emit(index, _ids[index])


func tab_count() -> int:
	return _buttons.size()


func _gui_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_right"):
		select(mini(current + 1, _buttons.size() - 1))
		accept_event()
	elif event.is_action_pressed(&"ui_left"):
		select(maxi(current - 1, 0))
		accept_event()
