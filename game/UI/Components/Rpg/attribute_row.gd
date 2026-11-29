class_name AttributeRow
extends HBoxContainer
## Attribute with allocate/preview. The row only tracks a *pending* allocation;
## committing sends a sim command (screen responsibility).

signal allocation_changed(attribute_id: StringName, pending: int)

var attribute_id: StringName
var name_label: LocLabel
var value_label: LocLabel
var minus_button: LocButton
var plus_button: LocButton
var base_value: int = 0
var max_value: int = 10
var pending: int = 0
var available_points: int = 0


func _init(p_id: StringName = &"", name_key: StringName = &"") -> void:
	attribute_id = p_id
	name_label = LocLabel.new(name_key)
	Kit.expand(name_label)
	add_child(name_label)
	minus_button = LocButton.new(&"RPG_ATTRIBUTE_DECREASE", &"ButtonGhost")
	minus_button.pressed.connect(func() -> void: change(-1))
	add_child(minus_button)
	value_label = LocLabel.new()
	value_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	add_child(value_label)
	plus_button = LocButton.new(&"RPG_ATTRIBUTE_INCREASE", &"ButtonGhost")
	plus_button.pressed.connect(func() -> void: change(1))
	add_child(plus_button)
	_render()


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


func _render() -> void:
	if pending > 0:
		value_label.set_key(&"RPG_ATTRIBUTE_VALUE_PREVIEW", {"value": base_value, "preview": base_value + pending})
	else:
		value_label.set_key(&"UI_COMMON_INT_VALUE", {"value": base_value})
	minus_button.disabled = pending <= 0
	plus_button.disabled = pending >= available_points or base_value + pending >= max_value
