class_name FilterBar
extends HBoxContainer
## Toggle chips + optional search. Emits the full filter state on any change:
##   {"chips": Array[StringName] (active ids), "query": String}
## Scene: filter_bar.tscn. Chips are runtime content (loc_toggle_button.tscn).

signal filters_changed(state: Dictionary)

const SCENE: String = "res://UI/Components/General/filter_bar.tscn"

@export var search: SearchField
@export var show_search: bool = true:
	set(v):
		show_search = v
		if search != null:
			search.visible = v
var _chips: Dictionary = {}   # id -> LocButton


static func create(with_search: bool = true) -> FilterBar:
	var f: FilterBar = Kit.instantiate(SCENE) as FilterBar
	f.show_search = with_search
	return f


func add_chip(id: StringName, key: StringName, active: bool = false) -> LocButton:
	var b: LocButton = LocButton.create_toggle(key, &"ButtonGhost")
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
	return {"chips": active, "query": search.query() if show_search else ""}


func _on_search_changed(_q: String) -> void:
	_emit()


func _emit() -> void:
	filters_changed.emit(state())


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		show_search = show_search
