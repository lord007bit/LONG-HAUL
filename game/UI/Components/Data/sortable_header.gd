class_name SortableHeader
extends Button
## Column header: click cycles none → ascending → descending → ascending ...
## Emits sort_changed; the table (or provider) performs the sort.

signal sort_changed(column_id: StringName, ascending: bool)

enum SortState { NONE, ASC, DESC }

var column_id: StringName
var title_key: StringName
var sortable: bool = true
var state: SortState = SortState.NONE


func _init(p_column: StringName = &"", p_title_key: StringName = &"", p_sortable: bool = true) -> void:
	column_id = p_column
	title_key = p_title_key
	sortable = p_sortable
	theme_type_variation = &"ButtonGhost"
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	disabled = not sortable
	focus_mode = Control.FOCUS_ALL if sortable else Control.FOCUS_NONE
	pressed.connect(_on_pressed)
	_render()


func _on_pressed() -> void:
	if not sortable:
		return
	state = SortState.DESC if state == SortState.ASC else SortState.ASC
	_render()
	sort_changed.emit(column_id, state == SortState.ASC)


func set_state(s: SortState) -> void:
	state = s
	_render()


func _render() -> void:
	var arrow: String = ""
	if state == SortState.ASC:
		arrow = " ▲"
	elif state == SortState.DESC:
		arrow = " ▼"
	text = LocaleService.text(title_key) + arrow


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		_render()
