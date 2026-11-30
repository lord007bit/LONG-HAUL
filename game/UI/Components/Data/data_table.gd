class_name DataTable
extends VBoxContainer
## Virtualised, sortable, filterable table (ui-ux-plan §5.2). Only the rows in
## view (+ a small overscan) exist as Controls, so the ledger can show
## thousands of postings. Columns describe how each cell is rendered:
##   {id, title_key, kind: &"raw"|&"key"|&"money"|&"int"|&"person", ratio, sortable}
## (&"person": a stored Latin name shown via LocaleService.person_name).

signal sort_requested(column_id: StringName, ascending: bool)
signal row_selected(source_index: int, row: Dictionary)
signal row_activated(source_index: int, row: Dictionary)

const OVERSCAN: int = 2
const SCENE: String = "res://UI/Components/Data/data_table.tscn"
const ROW_SCENE: String = "res://UI/Components/Data/data_table_row.tscn"
const CELL_SCENE: String = "res://UI/Components/Data/data_table_cell.tscn"

@export var header_row: HBoxContainer
@export var scroll: ScrollContainer
@export var content: Control
@export var empty_state: EmptyState
@export var row_height: int = 34
var columns: Array[Dictionary] = []
var sort_locally: bool = true
var selected_source_index: int = -1
var sort_column: StringName = &""
var sort_ascending: bool = true

var _rows: Array[Dictionary] = []
var _view: PackedInt32Array = PackedInt32Array()
var _filter: Callable = Callable()
var _pool: Array[PanelContainer] = []
var _first_visible: int = 0


## Scene: data_table.tscn. Columns, header buttons and pooled rows are
## runtime content (one SortableHeader / data_table_row.tscn per column/row).
static func create() -> DataTable:
	return Kit.instantiate(SCENE) as DataTable


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		# The internal scroll bar is not part of the scene, so it is wired here.
		scroll.get_v_scroll_bar().value_changed.connect(func(_v: float) -> void: _refresh_visible())
	elif what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_visible(true)


func _on_scroll_resized() -> void:
	_refresh_visible()


func set_columns(p_columns: Array[Dictionary]) -> void:
	columns = p_columns
	for c: Node in header_row.get_children():
		c.queue_free()
		header_row.remove_child(c)
	for col: Dictionary in columns:
		var h: SortableHeader = SortableHeader.create(col["id"], col["title_key"], bool(col.get("sortable", true)))
		h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.size_flags_stretch_ratio = float(col.get("ratio", 1.0))
		h.sort_changed.connect(_on_header_sort)
		header_row.add_child(h)
	_clear_pool()
	_refresh_visible()


func set_rows(rows: Array[Dictionary]) -> void:
	_rows = rows
	selected_source_index = -1
	_rebuild_view()


func row_count() -> int:
	return _view.size()


func source_index_at(view_index: int) -> int:
	return _view[view_index]


## Filter with a predicate Callable(row: Dictionary) -> bool (empty Callable clears).
## Row dictionary at a position in the current (filtered, sorted) view.
func row_at(view_index: int) -> Dictionary:
	return _rows[_view[view_index]]


func set_filter(predicate: Callable) -> void:
	_filter = predicate
	_rebuild_view()


## Case-insensitive text filter across raw/int cells and translated key cells.
func set_text_filter(query: String) -> void:
	var q: String = query.strip_edges().to_lower()
	if q.is_empty():
		set_filter(Callable())
		return
	set_filter(func(row: Dictionary) -> bool:
		for col: Dictionary in columns:
			if cell_text(col, row.get(col["id"])).to_lower().contains(q):
				return true
		return false)


func sort_by(column_id: StringName, ascending: bool) -> void:
	sort_column = column_id
	sort_ascending = ascending
	for h: Node in header_row.get_children():
		var sh: SortableHeader = h as SortableHeader
		if sh != null:
			sh.set_state(SortableHeader.SortState.NONE if sh.column_id != column_id else (SortableHeader.SortState.ASC if ascending else SortableHeader.SortState.DESC))
	_rebuild_view()


func _on_header_sort(column_id: StringName, ascending: bool) -> void:
	sort_requested.emit(column_id, ascending)
	if sort_locally:
		sort_by(column_id, ascending)


func _rebuild_view() -> void:
	var idx: Array[int] = []
	for i: int in _rows.size():
		if not _filter.is_valid() or bool(_filter.call(_rows[i])):
			idx.append(i)
	if sort_column != &"":
		var col: StringName = sort_column
		var asc: bool = sort_ascending
		var rows: Array[Dictionary] = _rows
		idx.sort_custom(func(a: int, b: int) -> bool:
			var va: Variant = rows[a].get(col)
			var vb: Variant = rows[b].get(col)
			if va == vb:
				return a < b   # stable
			var less: bool = _less(va, vb)
			return less if asc else not less)
	_view = PackedInt32Array(idx)
	content.custom_minimum_size.y = _view.size() * row_height
	empty_state.visible = _view.is_empty()
	scroll.visible = not _view.is_empty()
	_refresh_visible(true)


static func _less(a: Variant, b: Variant) -> bool:
	if typeof(a) in [TYPE_INT, TYPE_FLOAT] and typeof(b) in [TYPE_INT, TYPE_FLOAT]:
		return float(a) < float(b)
	return str(a).naturalnocasecmp_to(str(b)) < 0


func cell_text(col: Dictionary, v: Variant) -> String:
	match StringName(col.get("kind", &"raw")):
		&"key":
			return LocaleService.text(StringName(v)) if v != null else ""
		&"money":
			return LocaleService.money(int(v)) if v != null else ""
		&"int":
			return str(int(v)) if v != null else ""
		&"person":
			return LocaleService.person_name(str(v)) if v != null else ""
	return str(v) if v != null else ""


func visible_row_controls() -> int:
	var n: int = 0
	for r: PanelContainer in _pool:
		if r.visible:
			n += 1
	return n


func _clear_pool() -> void:
	for r: PanelContainer in _pool:
		r.queue_free()
	_pool.clear()


func _make_row() -> PanelContainer:
	var p: PanelContainer = Kit.instantiate(ROW_SCENE) as PanelContainer
	var h: HBoxContainer = p.get_child(0) as HBoxContainer
	for col: Dictionary in columns:
		var l: Label = Kit.instantiate(CELL_SCENE) as Label
		l.size_flags_stretch_ratio = float(col.get("ratio", 1.0))
		if StringName(col.get("kind", &"raw")) in [&"money", &"int"]:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		h.add_child(l)
	p.gui_input.connect(_on_row_input.bind(p))
	content.add_child(p)
	return p


func _refresh_visible(force: bool = false) -> void:
	if columns.is_empty():
		return
	var viewport_h: float = maxf(scroll.size.y, scroll.custom_minimum_size.y)
	var needed: int = mini(int(ceil(viewport_h / row_height)) + OVERSCAN * 2, _view.size())
	while _pool.size() < needed:
		_pool.append(_make_row())
	var first: int = maxi(int(scroll.scroll_vertical / row_height) - OVERSCAN, 0)
	if not force and first == _first_visible and _pool.size() == needed:
		pass
	_first_visible = first
	for i: int in _pool.size():
		var row_ctrl: PanelContainer = _pool[i]
		var vi: int = first + i
		if i >= needed or vi >= _view.size():
			row_ctrl.visible = false
			continue
		row_ctrl.visible = true
		row_ctrl.position = Vector2(0, vi * row_height)
		row_ctrl.size = Vector2(maxf(content.size.x, scroll.size.x), row_height)
		row_ctrl.set_meta(&"view_index", vi)
		var src: int = _view[vi]
		var data: Dictionary = _rows[src]
		var cells: HBoxContainer = row_ctrl.get_child(0) as HBoxContainer
		for c: int in columns.size():
			var lab: Label = cells.get_child(c) as Label
			lab.text = cell_text(columns[c], data.get(columns[c]["id"]))
			if StringName(columns[c].get("kind", &"raw")) == &"money":
				lab.theme_type_variation = &"LabelMoneyNegative" if int(data.get(columns[c]["id"], 0)) < 0 else &"LabelMoney"
		row_ctrl.modulate = Color(1.15, 1.15, 1.15) if src == selected_source_index else Color.WHITE


## Highlights the row at `source_index` without emitting row_selected (a
## screen restoring its selection after set_rows).
func mark_selected(source_index: int) -> void:
	if source_index < 0 or source_index >= _rows.size():
		return
	selected_source_index = source_index
	_refresh_visible(true)


func select_view_index(vi: int) -> void:
	if vi < 0 or vi >= _view.size():
		return
	selected_source_index = _view[vi]
	_refresh_visible(true)
	row_selected.emit(selected_source_index, _rows[selected_source_index])


func _on_row_input(event: InputEvent, row_ctrl: PanelContainer) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		var vi: int = int(row_ctrl.get_meta(&"view_index", -1))
		select_view_index(vi)
		if mb.double_click and selected_source_index >= 0:
			row_activated.emit(selected_source_index, _rows[selected_source_index])


func _gui_input(event: InputEvent) -> void:
	if _view.is_empty():
		return
	var current: int = _view.find(selected_source_index)
	if event.is_action_pressed(&"ui_down"):
		select_view_index(mini(current + 1, _view.size() - 1))
		accept_event()
	elif event.is_action_pressed(&"ui_up"):
		select_view_index(maxi(current - 1, 0))
		accept_event()
	elif event.is_action_pressed(&"ui_accept") and selected_source_index >= 0:
		row_activated.emit(selected_source_index, _rows[selected_source_index])
		accept_event()

