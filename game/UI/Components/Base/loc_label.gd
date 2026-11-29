class_name LocLabel
extends Label
## Label that renders a String ID (+ typed args) through LocaleService and
## re-renders on NOTIFICATION_TRANSLATION_CHANGED (live language switching).
## Scene: loc_label.tscn. In layouts, instance the scene and set `key` in the
## Inspector; never type player-facing text into `text` (hardcoded_lint).
## For data values (numbers already formatted, plate numbers) use set_raw().

const SCENE: String = "res://UI/Components/Base/loc_label.tscn"

## String ID rendered by this label (MasterText.csv `keys` column).
@export var key: StringName = &"":
	set(value):
		key = value
		_raw = false
		_render()
var args: Dictionary = {}
var _raw: bool = false


## Dynamic instantiation (rows, list items). Static labels live in scenes.
static func create(p_key: StringName = &"", p_args: Dictionary = {}, variation: StringName = &"") -> LocLabel:
	var l: LocLabel = (load(SCENE) as PackedScene).instantiate() as LocLabel
	if variation != &"":
		l.theme_type_variation = variation
	if p_key != &"":
		l.set_key(p_key, p_args)
	return l


func set_key(p_key: StringName, p_args: Dictionary = {}) -> void:
	args = p_args
	key = p_key


func set_raw(value: String) -> void:
	key = &""
	_raw = true
	text = value


func _render() -> void:
	if _raw or key == &"":
		return
	text = LocaleService.text(key, args)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		_render()
