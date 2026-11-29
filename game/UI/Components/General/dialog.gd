class_name KitDialog
extends PanelContainer
## Modal dialog: title, content slot, button row. Esc / ui_cancel closes with
## the cancel result. Named KitDialog to avoid confusion with Godot's
## AcceptDialog window classes; it is an in-tree Control so it composes with
## screens and is testable headless.

signal closed(result: StringName)

const RESULT_CANCEL: StringName = &"cancel"

var title_label: LocLabel
var content: VBoxContainer
var button_row: HBoxContainer
var _buttons: Dictionary = {}   # result -> LocButton
var is_open: bool = false


func _init(title_key: StringName = &"") -> void:
	theme_type_variation = &"PanelCard"
	custom_minimum_size = Vector2(360, 0)
	visible = false
	var v: VBoxContainer = Kit.vbox(12)
	add_child(v)
	title_label = LocLabel.new(title_key, {}, &"LabelHeading")
	v.add_child(title_label)
	content = Kit.vbox()
	v.add_child(content)
	button_row = Kit.hbox()
	button_row.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(button_row)


func set_title(key: StringName, args: Dictionary = {}) -> void:
	title_label.set_key(key, args)


func add_button(result: StringName, key: StringName, variation: StringName = &"ButtonSecondary") -> LocButton:
	var b: LocButton = LocButton.new(key, variation)
	b.pressed.connect(close.bind(result))
	button_row.add_child(b)
	_buttons[result] = b
	return b


func get_button(result: StringName) -> LocButton:
	return _buttons.get(result)


func open(default_focus: StringName = RESULT_CANCEL) -> void:
	visible = true
	is_open = true
	var b: LocButton = _buttons.get(default_focus)
	if b != null and b.is_inside_tree():
		b.grab_focus()


func close(result: StringName = RESULT_CANCEL) -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	closed.emit(result)


func _unhandled_input(event: InputEvent) -> void:
	if is_open and event.is_action_pressed(&"ui_cancel"):
		close(RESULT_CANCEL)
		get_viewport().set_input_as_handled()
