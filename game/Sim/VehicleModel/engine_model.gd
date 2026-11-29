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
## First-order turbo boost lag (s); 0 = naturally aspirated / instant.
var turbo_lag_s: float = 0.0
## Fraction of full-load torque available without boost (turbo engines).
const NA_TORQUE_FRACTION: float = 0.6
## Diesel lower heating value and density (physical constants, §3.5).
const DIESEL_LHV_J_PER_KG: float = 42.6e6
const DIESEL_DENSITY_KG_PER_L: float = 0.835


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


## Net torque with turbo boost state `boost` (0..1): below full boost a turbo
## engine only reaches NA_TORQUE_FRACTION of its full-load torque.
func net_torque_boosted(rpm: float, throttle: float, boost: float) -> float:
	if turbo_lag_s <= 0.0:
		return net_torque(rpm, throttle)
	var thr: float = clampf(throttle, 0.0, 1.0)
	var cap: float = lerpf(NA_TORQUE_FRACTION, 1.0, clampf(boost, 0.0, 1.0))
	return net_torque(rpm, minf(thr, cap)) if thr > cap else net_torque(rpm, thr)


## Boost follows the throttle demand with a first-order lag (exact
## exponential step, stable for any dt).
func step_boost(boost: float, throttle: float, dt: float) -> float:
	if turbo_lag_s <= 0.0:
		return 1.0
	return lerpf(boost, clampf(throttle, 0.0, 1.0), 1.0 - exp(-dt / turbo_lag_s))


## Brake-specific fuel consumption (g/kWh) at an operating point: minimum
## near 60-80 % load around peak-torque speed, rising at light load and at
## the speed extremes (cal, §3.5).
func bsfc_g_kwh(rpm: float, load_fraction: float, bsfc_min: float) -> float:
	var span: float = maxf(redline_rpm - idle_rpm, 1.0)
	var sweet: float = idle_rpm + span * 0.45
	var speed_pen: float = 0.6 * pow((rpm - sweet) / span, 2.0)
	var lf: float = clampf(load_fraction, 0.02, 1.0)
	var load_pen: float = 0.04 / lf - 0.04 + 0.08 * pow(lf - 0.75, 2.0)
	return bsfc_min * (1.0 + speed_pen + load_pen)


## Fuel flow (L/s) for the given brake power and operating point; idle
## consumption when the engine makes no power. Fuel cut on overrun.
func fuel_flow_lps(rpm: float, throttle: float, brake_power_w: float, bsfc_min: float) -> float:
	if throttle <= 0.001 and rpm > idle_rpm * 1.1:
		return 0.0  # overrun fuel cut (engine braking)
	var idle_w: float = friction_torque(idle_rpm) * idle_rpm * TAU / 60.0 * 1.3
	var p: float = maxf(brake_power_w, idle_w)
	var full: float = maxf(full_load_torque(rpm) * rpm * TAU / 60.0, 1.0)
	var g_per_s: float = bsfc_g_kwh(rpm, p / full, bsfc_min) * p / 3.6e6
	return g_per_s / 1000.0 / DIESEL_DENSITY_KG_PER_L


func copy() -> EngineModel:
	var e: EngineModel = EngineModel.new(rpm_points.duplicate(), torque_points.duplicate(), idle_rpm, redline_rpm,
		friction_nm_at_redline, inertia_kgm2)
	e.turbo_lag_s = turbo_lag_s
	return e


## Full-load torque table scaled (ECU remap, wear derate).
func scale_torque(factor: float) -> void:
	for i: int in torque_points.size():
		torque_points[i] *= factor
