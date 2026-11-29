class_name ScrollList
extends ScrollContainer
## Vertical scrolling list of arbitrary kit controls with an empty state.

var list: VBoxContainer
var empty_state: EmptyState


func _init(empty_title_key: StringName = &"UI_COMMON_EMPTY_TITLE", empty_body_key: StringName = &"UI_COMMON_EMPTY_BODY") -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var root: VBoxContainer = Kit.vbox(8)
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(root)
	list = Kit.vbox(8)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(list)
	empty_state = EmptyState.new(empty_title_key, empty_body_key)
	root.add_child(empty_state)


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
