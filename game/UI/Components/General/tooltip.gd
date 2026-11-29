class_name Tooltip
extends PanelContainer
## Themed rich tooltip body: title + lines (String IDs). Used by controls via
## _make_custom_tooltip() or shown directly by MapPin.

var title_label: LocLabel
var lines_box: VBoxContainer


func _init(title_key: StringName = &"", lines: Array[Dictionary] = []) -> void:
	theme_type_variation = &"PanelInset"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v: VBoxContainer = Kit.vbox(2)
	add_child(v)
	title_label = LocLabel.new(title_key, {}, &"LabelHeading")
	v.add_child(title_label)
	lines_box = Kit.vbox(2)
	v.add_child(lines_box)
	set_lines(lines)


func set_content(title_key: StringName, lines: Array[Dictionary], title_args: Dictionary = {}) -> void:
	title_label.set_key(title_key, title_args)
	set_lines(lines)


func set_lines(lines: Array[Dictionary]) -> void:   # [{key, args}]
	for c: Node in lines_box.get_children():
		c.queue_free()
		lines_box.remove_child(c)
	for l: Dictionary in lines:
		lines_box.add_child(LocLabel.new(l["key"], l.get("args", {}), &"LabelCaption"))


func line_count() -> int:
	return lines_box.get_child_count()
