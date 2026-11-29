class_name KitDialog
extends PanelContainer
## Modal dialog: title, content slot, button row. Esc / ui_cancel closes with
## the cancel result. Named KitDialog to avoid confusion with Godot's
## AcceptDialog window classes; it is an in-tree Control so it composes with
## screens and is testable headless. Scene: dialog.tscn.
##
## Buttons placed in the Buttons row in a scene declare their result with the
## metadata `dialog_result` (StringName) and are wired automatically; runtime
## buttons use add_button().

signal closed(result: StringName)

const SCENE: String = "res://UI/Components/General/dialog.tscn"
const RESULT_CANCEL: StringName = &"cancel"
const RESULT_META: StringName = &"dialog_result"

@export var title_label: LocLabel
@export var content: VBoxContainer
@export var button_row: HBoxContainer
@export var title_key: StringName = &"":
	set(v):
		title_key = v
		if title_label != null and v != &"":
			title_label.key = v
var _buttons: Dictionary = {}   # result -> LocButton
var is_open: bool = false


static func create(p_title_key: StringName = &"") -> KitDialog:
	var d: KitDialog = Kit.instantiate(SCENE) as KitDialog
	d.title_key = p_title_key
	return d


func set_title(key: StringName, args: Dictionary = {}) -> void:
	title_label.set_key(key, args)


func add_button(result: StringName, key: StringName, variation: StringName = &"ButtonSecondary") -> LocButton:
	var b: LocButton = LocButton.create(key, variation)
	b.set_meta(RESULT_META, result)
	button_row.add_child(b)
	_register(b)
	return b


func get_button(result: StringName) -> LocButton:
	_register_scene_buttons()
	return _buttons.get(result)


func open(default_focus: StringName = RESULT_CANCEL) -> void:
	_register_scene_buttons()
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


func _register(b: LocButton) -> void:
	var result: StringName = StringName(b.get_meta(RESULT_META))
	if _buttons.get(result) == b:
		return
	_buttons[result] = b
	b.pressed.connect(close.bind(result))


func _register_scene_buttons() -> void:
	for c: Node in button_row.get_children():
		if c is LocButton and c.has_meta(RESULT_META):
			_register(c as LocButton)


func _ready() -> void:
	_register_scene_buttons()


func _unhandled_input(event: InputEvent) -> void:
	if is_open and event.is_action_pressed(&"ui_cancel"):
		close(RESULT_CANCEL)
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		title_key = title_key
		_register_scene_buttons()
