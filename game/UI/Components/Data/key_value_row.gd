class_name KeyValueRow
extends HBoxContainer
## "Label ........ value" row; value via key+args so it re-renders on switch.
## Scene: key_value_row.tscn. Set `label_key` on the instance in the Inspector.

const SCENE: String = "res://UI/Components/Data/key_value_row.tscn"

@export var key_label: LocLabel
@export var value_label: LocLabel
@export var label_key: StringName = &"":
	set(v):
		label_key = v
		if key_label != null:
			key_label.key = v


static func create(p_label_key: StringName = &"", value_key: StringName = &"", value_args: Dictionary = {}) -> KeyValueRow:
	var r: KeyValueRow = Kit.instantiate(SCENE) as KeyValueRow
	r.label_key = p_label_key
	if value_key != &"":
		r.set_value(value_key, value_args)
	return r


func set_value(value_key: StringName, value_args: Dictionary = {}) -> void:
	value_label.set_key(value_key, value_args)


func set_money(paise: int, compact: bool = false) -> void:
	Kit.set_money(value_label, paise, compact)


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		label_key = label_key
