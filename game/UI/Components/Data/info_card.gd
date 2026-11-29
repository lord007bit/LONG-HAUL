class_name InfoCard
extends PanelContainer
## Title + body text card (both String IDs).

var title_label: LocLabel
var body_label: LocLabel


func _init(title_key: StringName = &"", body_key: StringName = &"", body_args: Dictionary = {}) -> void:
	theme_type_variation = &"PanelCard"
	var v: VBoxContainer = Kit.vbox()
	add_child(v)
	title_label = LocLabel.new(title_key, {}, &"LabelHeading")
	v.add_child(title_label)
	body_label = LocLabel.new(body_key, body_args)
	v.add_child(body_label)


func set_content(title_key: StringName, body_key: StringName, body_args: Dictionary = {}) -> void:
	title_label.set_key(title_key)
	body_label.set_key(body_key, body_args)
