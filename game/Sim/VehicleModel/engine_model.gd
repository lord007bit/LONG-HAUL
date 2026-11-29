class_name EngineModel
extends RefCounted
## Diesel engine: full-load torque table T(rpm), linear throttle scaling,
## friction/pumping losses (engine braking), idle governor and rev limiter.
## Pure maths, unit-tested headless (vehicles-physics §3.5).

var rpm_points: PackedFloat32Array
var torque_points: PackedFloat32Array   # N·m at full load
var idle_rpm: float
var redline_rpm: float
var friction_nm_at_redline: float
var inertia_kgm2: float


func _init(p_rpm: PackedFloat32Array = PackedFloat32Array(), p_torque: PackedFloat32Array = PackedFloat32Array(),
		p_idle: float = 700.0, p_redline: float = 2800.0, p_friction: float = 60.0, p_inertia: float = 1.2) -> void:
	assert(p_rpm.size() == p_torque.size())
	rpm_points = p_rpm
	torque_points = p_torque
	idle_rpm = p_idle
	redline_rpm = p_redline
	friction_nm_at_redline = p_friction
	inertia_kgm2 = p_inertia


func full_load_torque(rpm: float) -> float:
	var n: int = rpm_points.size()
	if n == 0:
		return 0.0
	if rpm <= rpm_points[0]:
		return torque_points[0]
	if rpm >= rpm_points[n - 1]:
		return torque_points[n - 1]
	for i: int in range(1, n):
		if rpm <= rpm_points[i]:
			var t: float = (rpm - rpm_points[i - 1]) / (rpm_points[i] - rpm_points[i - 1])
			return lerpf(torque_points[i - 1], torque_points[i], t)
	return torque_points[n - 1]


## Friction grows linearly with rpm (simple calibrated model).
func friction_torque(rpm: float) -> float:
	return friction_nm_at_redline * clampf(rpm / redline_rpm, 0.0, 1.5)


## Net crankshaft torque. Above redline fuel is cut (limiter).
func net_torque(rpm: float, throttle: float) -> float:
	var thr: float = clampf(throttle, 0.0, 1.0)
	if rpm >= redline_rpm:
		thr = 0.0
	# Idle governor: below idle, inject enough fuel to hold idle.
	if rpm < idle_rpm:
		thr = maxf(thr, clampf((idle_rpm - rpm) / 200.0, 0.0, 0.35))
	return full_load_torque(rpm) * thr - friction_torque(rpm)


func power_kw(rpm: float, throttle: float) -> float:
	return net_torque(rpm, throttle) * rpm * TAU / 60.0 / 1000.0
