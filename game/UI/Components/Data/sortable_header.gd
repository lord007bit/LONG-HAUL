class_name SortableHeader
extends Button
## Column header: click cycles none → ascending → descending → ascending ...
## Emits sort_changed; the table (or provider) performs the sort.
## Scene: sortable_header.tscn (pressed is connected in the scene).

signal sort_changed(column_id: StringName, ascending: bool)

enum SortState { NONE, ASC, DESC }
const SCENE: String = "res://UI/Components/Data/sortable_header.tscn"

@export var column_id: StringName
@export var title_key: StringName:
	set(v):
		title_key = v
		_render()
@export var sortable: bool = true:
	set(v):
		sortable = v
		disabled = not sortable
		focus_mode = Control.FOCUS_ALL if sortable else Control.FOCUS_NONE
var state: SortState = SortState.NONE


static func create(p_column: StringName = &"", p_title_key: StringName = &"", p_sortable: bool = true) -> SortableHeader:
	var h: SortableHeader = Kit.instantiate(SCENE) as SortableHeader
	h.column_id = p_column
	h.sortable = p_sortable
	h.title_key = p_title_key
	return h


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
	if title_key == &"":
		return
	var arrow: String = ""
	if state == SortState.ASC:
		arrow = " ▲"
	elif state == SortState.DESC:
		arrow = " ▼"
	text = LocaleService.text(title_key) + arrow
	# Long headings clip with an ellipsis (narrow windows, long languages);
	# the full heading stays available on hover.
	tooltip_text = LocaleService.text(title_key)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		_render()
