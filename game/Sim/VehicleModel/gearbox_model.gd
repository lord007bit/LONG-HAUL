class_name GearboxModel
extends RefCounted
## Manual gearbox with final drive. Gear 0 = neutral, -1 = reverse.

var forward_ratios: PackedFloat32Array
var reverse_ratio: float
var final_drive: float
var efficiency: float
var gear: int = 0


func _init(p_forward: PackedFloat32Array = PackedFloat32Array(), p_reverse: float = 6.0,
		p_final: float = 5.0, p_eff: float = 0.85) -> void:
	forward_ratios = p_forward
	reverse_ratio = p_reverse
	final_drive = p_final
	efficiency = p_eff


func gear_count() -> int:
	return forward_ratios.size()


func set_gear(g: int) -> bool:
	if g < -1 or g > forward_ratios.size():
		return false
	gear = g
	return true


func shift_up() -> bool:
	return set_gear(gear + 1)


func shift_down() -> bool:
	return set_gear(gear - 1)


## Total ratio engine:wheel (signed; 0 in neutral).
func total_ratio() -> float:
	if gear == 0:
		return 0.0
	if gear == -1:
		return -reverse_ratio * final_drive
	return forward_ratios[gear - 1] * final_drive


func wheel_torque(engine_torque: float) -> float:
	return engine_torque * total_ratio() * efficiency


func copy() -> GearboxModel:
	var g: GearboxModel = GearboxModel.new(forward_ratios.duplicate(), reverse_ratio, final_drive, efficiency)
	g.gear = gear
	return g


## Engine rpm implied by wheel angular speed (rad/s).
func engine_rpm_from_wheel(wheel_omega: float) -> float:
	return absf(wheel_omega * total_ratio()) * 60.0 / TAU
