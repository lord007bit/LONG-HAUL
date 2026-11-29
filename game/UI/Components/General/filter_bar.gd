class_name FilterBar
extends HBoxContainer
## Toggle chips + optional search. Emits the full filter state on any change:
##   {"chips": Array[StringName] (active ids), "query": String}

signal filters_changed(state: Dictionary)

var search: SearchField
var _chips: Dictionary = {}   # id -> LocButton


func _init(with_search: bool = true) -> void:
	if with_search:
		search = SearchField.new()
		search.custom_minimum_size = Vector2(200, 0)
		search.search_changed.connect(func(_q: String) -> void: _emit())
		add_child(search)


func add_chip(id: StringName, key: StringName, active: bool = false) -> LocButton:
	var b: LocButton = LocButton.new(key, &"ButtonGhost")
	b.toggle_mode = true
	b.button_pressed = active
	b.toggled.connect(func(_on: bool) -> void: _emit())
	add_child(b)
	_chips[id] = b
	return b


func set_chip(id: StringName, active: bool) -> void:
	(_chips[id] as LocButton).button_pressed = active


func state() -> Dictionary:
	var active: Array[StringName] = []
	for id: StringName in _chips.keys():
		if (_chips[id] as LocButton).button_pressed:
			active.append(id)
	return {"chips": active, "query": search.query() if search != null else ""}


func _emit() -> void:
	filters_changed.emit(state())
