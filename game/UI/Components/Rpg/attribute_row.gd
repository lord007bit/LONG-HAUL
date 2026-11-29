class_name AttributeRow
extends HBoxContainer
## Attribute with allocate/preview. The row only tracks a *pending* allocation;
## committing sends a sim command (screen responsibility).
## Scene: attribute_row.tscn (+/- buttons wired there).

signal allocation_changed(attribute_id: StringName, pending: int)

const SCENE: String = "res://UI/Components/Rpg/attribute_row.tscn"

@export var name_label: LocLabel
@export var value_label: LocLabel
@export var minus_button: LocButton
@export var plus_button: LocButton
@export var attribute_id: StringName
@export var name_key: StringName = &"":
	set(v):
		name_key = v
		if name_label != null:
			name_label.key = v
var base_value: int = 0
var max_value: int = 10
var pending: int = 0
var available_points: int = 0


static func create(p_id: StringName = &"", p_name_key: StringName = &"") -> AttributeRow:
	var r: AttributeRow = Kit.instantiate(SCENE) as AttributeRow
	r.attribute_id = p_id
	r.name_key = p_name_key
	return r


func setup(p_base: int, p_max: int, p_points: int) -> void:
	base_value = p_base
	max_value = p_max
	available_points = p_points
	pending = 0
	_render()


func change(delta: int) -> bool:
	var np: int = pending + delta
	if np < 0 or base_value + np > max_value or np > available_points:
		return false
	pending = np
	_render()
	allocation_changed.emit(attribute_id, pending)
	return true


func _on_minus_pressed() -> void:
	change(-1)


func _on_plus_pressed() -> void:
	change(1)


func _render() -> void:
	if pending > 0:
		value_label.set_key(&"RPG_ATTRIBUTE_VALUE_PREVIEW", {"value": base_value, "preview": base_value + pending})
	else:
		value_label.set_key(&"UI_COMMON_INT_VALUE", {"value": base_value})
	minus_button.disabled = pending <= 0
	plus_button.disabled = pending >= available_points or base_value + pending >= max_value


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		name_key = name_key
		_render()
