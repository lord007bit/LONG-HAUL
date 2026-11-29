class_name SearchField
extends HBoxContainer
## Search input with placeholder key, clear button, and debounced signal.

signal search_changed(query: String)

var line_edit: LineEdit
var clear_button: LocButton
var debounce_s: float = 0.2
var placeholder_key: StringName
var _timer: Timer


func _init(p_placeholder_key: StringName = &"UI_COMMON_SEARCH_PLACEHOLDER") -> void:
	placeholder_key = p_placeholder_key
	line_edit = LineEdit.new()
	line_edit.theme_type_variation = &"InputField"
	line_edit.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	line_edit.clear_button_enabled = false
	Kit.expand(line_edit)
	add_child(line_edit)
	clear_button = LocButton.new(&"UI_COMMON_CLEAR", &"ButtonGhost")
	clear_button.pressed.connect(clear)
	add_child(clear_button)
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.timeout.connect(_emit_now)
	add_child(_timer)
	line_edit.text_changed.connect(func(_t: String) -> void:
		if debounce_s <= 0.0 or not is_inside_tree():
			_emit_now()
		else:
			_timer.start(debounce_s))
	line_edit.text_submitted.connect(func(_t: String) -> void: _emit_now())
	_render()


func query() -> String:
	return line_edit.text


func set_query(q: String) -> void:
	line_edit.text = q
	_emit_now()


func clear() -> void:
	set_query("")


func _emit_now() -> void:
	_timer.stop()
	search_changed.emit(line_edit.text)


func _render() -> void:
	line_edit.placeholder_text = LocaleService.text(placeholder_key)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		_render()
