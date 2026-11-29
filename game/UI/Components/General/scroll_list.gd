class_name ScrollList
extends ScrollContainer
## Vertical scrolling list of arbitrary kit controls with an empty state.
## Scene: scroll_list.tscn; items are runtime content.

const SCENE: String = "res://UI/Components/General/scroll_list.tscn"

@export var list: VBoxContainer
@export var empty_state: EmptyState
@export var empty_title_key: StringName = &"UI_COMMON_EMPTY_TITLE":
	set(v):
		empty_title_key = v
		if empty_state != null:
			empty_state.title_key = v
@export var empty_body_key: StringName = &"UI_COMMON_EMPTY_BODY":
	set(v):
		empty_body_key = v
		if empty_state != null:
			empty_state.body_key = v


static func create(p_empty_title_key: StringName = &"UI_COMMON_EMPTY_TITLE", p_empty_body_key: StringName = &"UI_COMMON_EMPTY_BODY") -> ScrollList:
	var s: ScrollList = Kit.instantiate(SCENE) as ScrollList
	s.empty_title_key = p_empty_title_key
	s.empty_body_key = p_empty_body_key
	return s


func add_item(c: Control) -> void:
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_child(c)
	empty_state.visible = false


func clear_items() -> void:
	for c: Node in list.get_children():
		list.remove_child(c)
		c.queue_free()
	empty_state.visible = true


func item_count() -> int:
	return list.get_child_count()


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		empty_title_key = empty_title_key
		empty_body_key = empty_body_key
