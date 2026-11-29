class_name Tooltip
extends PanelContainer
## Themed rich tooltip body: title + lines (String IDs). Used by controls via
## _make_custom_tooltip() or shown directly by MapPin. Scene: tooltip.tscn;
## lines are runtime content.

const SCENE: String = "res://UI/Components/General/tooltip.tscn"

@export var title_label: LocLabel
@export var lines_box: VBoxContainer
@export var title_key: StringName = &"":
	set(v):
		title_key = v
		if title_label != null and v != &"":
			title_label.key = v


static func create(p_title_key: StringName = &"", lines: Array[Dictionary] = []) -> Tooltip:
	var t: Tooltip = Kit.instantiate(SCENE) as Tooltip
	t.title_key = p_title_key
	t.set_lines(lines)
	return t


func set_content(p_title_key: StringName, lines: Array[Dictionary], title_args: Dictionary = {}) -> void:
	title_label.set_key(p_title_key, title_args)
	set_lines(lines)


func set_lines(lines: Array[Dictionary]) -> void:   # [{key, args}]
	for c: Node in lines_box.get_children():
		c.queue_free()
		lines_box.remove_child(c)
	for l: Dictionary in lines:
		lines_box.add_child(LocLabel.create(l["key"], l.get("args", {}), &"LabelCaption"))


func line_count() -> int:
	return lines_box.get_child_count()


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		title_key = title_key
