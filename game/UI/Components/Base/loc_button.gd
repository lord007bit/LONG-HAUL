class_name LocButton
extends Button
## Button whose caption is a String ID; re-renders on language change.

var key: StringName = &""
var args: Dictionary = {}


func _init(p_key: StringName = &"", variation: StringName = &"", p_args: Dictionary = {}) -> void:
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	focus_mode = Control.FOCUS_ALL
	if variation != &"":
		theme_type_variation = variation
	if p_key != &"":
		set_key(p_key, p_args)


func set_key(p_key: StringName, p_args: Dictionary = {}) -> void:
	key = p_key
	args = p_args
	_render()


func _render() -> void:
	if key != &"":
		text = LocaleService.text(key, args)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		_render()
