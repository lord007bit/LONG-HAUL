class_name SearchField
extends HBoxContainer
## Search input with placeholder key, clear button, and debounced signal.
## Scene: search_field.tscn (line edit, clear button and timer wired there).

signal search_changed(query: String)

const SCENE: String = "res://UI/Components/General/search_field.tscn"

@export var line_edit: LineEdit
@export var clear_button: LocButton
@export var debounce_timer: Timer
@export var debounce_s: float = 0.2
@export var placeholder_key: StringName = &"UI_COMMON_SEARCH_PLACEHOLDER":
	set(v):
		placeholder_key = v
		_render()


static func create(p_placeholder_key: StringName = &"UI_COMMON_SEARCH_PLACEHOLDER") -> SearchField:
	var s: SearchField = Kit.instantiate(SCENE) as SearchField
	s.placeholder_key = p_placeholder_key
	return s


func query() -> String:
	return line_edit.text


func set_query(q: String) -> void:
	line_edit.text = q
	_emit_now()


func clear() -> void:
	set_query("")


func _on_text_changed(_t: String) -> void:
	if debounce_s <= 0.0 or not is_inside_tree():
		_emit_now()
	else:
		debounce_timer.start(debounce_s)


func _on_text_submitted(_t: String) -> void:
	_emit_now()


func _emit_now() -> void:
	debounce_timer.stop()
	search_changed.emit(line_edit.text)


func _render() -> void:
	if line_edit != null:
		line_edit.placeholder_text = LocaleService.text(placeholder_key)


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCENE_INSTANTIATED or what == NOTIFICATION_TRANSLATION_CHANGED:
		_render()
