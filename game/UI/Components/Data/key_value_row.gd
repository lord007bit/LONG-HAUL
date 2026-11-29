class_name KeyValueRow
extends HBoxContainer
## "Label ........ value" row; value via key+args so it re-renders on switch.

var key_label: LocLabel
var value_label: LocLabel


func _init(label_key: StringName = &"", value_key: StringName = &"", value_args: Dictionary = {}) -> void:
	key_label = LocLabel.new(label_key, {}, &"LabelCaption")
	Kit.expand(key_label)
	add_child(key_label)
	value_label = LocLabel.new(value_key, value_args)
	value_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(value_label)


func set_value(value_key: StringName, value_args: Dictionary = {}) -> void:
	value_label.set_key(value_key, value_args)


func set_money(paise: int, compact: bool = false) -> void:
	Kit.set_money(value_label, paise, compact)
