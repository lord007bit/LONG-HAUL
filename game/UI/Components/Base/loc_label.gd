class_name LocLabel
extends Label
## Label that renders a String ID (+ typed args) through LocaleService and
## re-renders on NOTIFICATION_TRANSLATION_CHANGED (live language switching).
## For data values (numbers already formatted, plate numbers) use set_raw().

var key: StringName = &""
var args: Dictionary = {}
var _raw: bool = false


func _init(p_key: StringName = &"", p_args: Dictionary = {}, variation: StringName = &"") -> void:
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if variation != &"":
		theme_type_variation = variation
	if p_key != &"":
		set_key(p_key, p_args)


func set_key(p_key: StringName, p_args: Dictionary = {}) -> void:
	key = p_key
	args = p_args
	_raw = false
	_render()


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
