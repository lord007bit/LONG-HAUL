class_name LocButton
extends Button
## Button whose caption is a String ID; re-renders on language change.
## Scenes: loc_button.tscn (push button) and loc_toggle_button.tscn (chips,
## tabs). Set `key` and `theme_type_variation` in the Inspector.

const SCENE: String = "res://UI/Components/Base/loc_button.tscn"
const TOGGLE_SCENE: String = "res://UI/Components/Base/loc_toggle_button.tscn"

## String ID of the caption.
@export var key: StringName = &"":
	set(value):
		key = value
		_render()
var args: Dictionary = {}


## Dynamic instantiation (list entries). Static buttons live in scenes.
static func create(p_key: StringName = &"", variation: StringName = &"", p_args: Dictionary = {}) -> LocButton:
	return _make(SCENE, p_key, variation, p_args)


## Toggle variant (filter chips, tab buttons).
static func create_toggle(p_key: StringName = &"", variation: StringName = &"", p_args: Dictionary = {}) -> LocButton:
	return _make(TOGGLE_SCENE, p_key, variation, p_args)


static func _make(path: String, p_key: StringName, variation: StringName, p_args: Dictionary) -> LocButton:
	var b: LocButton = (load(path) as PackedScene).instantiate() as LocButton
	if variation != &"":
		b.theme_type_variation = variation
	if p_key != &"":
		b.set_key(p_key, p_args)
	return b


func set_key(p_key: StringName, p_args: Dictionary = {}) -> void:
	args = p_args
	key = p_key


func _render() -> void:
	if key != &"":
		text = LocaleService.text(key, args)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		_render()
