class_name AirBrakeSystem
extends RefCounted
## Service/parking brake actuation (vehicles-physics §3.6). Pure and
## deterministic; one instance per vehicle (the trailer is fed from the
## tractor's system through the coupled air lines).
##
## * Air (N2/N3 trucks): a governed compressor charges the reservoirs. The
##   pedal meters line pressure through a dead time plus a first-order lag;
##   the equivalent lag (dead time + tau) is 0.4 s, which is the §9 braking
##   test's lag. Each pressure rise draws air from the reservoir. Below the
##   warning threshold a buzzer sounds; below SPRING_APPLY_BAR the spring
##   brakes apply on their own (fail-safe). Air leaks are a failure mode.
## * Hydraulic (N1/N2A light trucks): vacuum-assisted, 0.2 s equivalent lag,
##   no reservoir; the handbrake is a mechanical parking brake.
## Values (cal).

const CUT_OUT_BAR: float = 8.1
const CUT_IN_BAR: float = 7.2
const FULL_SERVICE_BAR: float = 6.0         # line pressure at full pedal
const WARNING_BAR: float = 5.5
const SPRING_RELEASE_BAR: float = 5.0       # spring brakes fully released above
const SPRING_APPLY_BAR: float = 3.5         # fully applied below
const COMPRESSOR_BAR_PER_S: float = 0.30    # at the compressor's full-speed rpm
const AIR_USE_PER_BAR: float = 0.045        # reservoir bar per bar of line rise
const AIR_DEAD_TIME_S: float = 0.25
const AIR_APPLY_TAU_S: float = 0.15
const AIR_RELEASE_TAU_S: float = 0.30
const HYD_DEAD_TIME_S: float = 0.10
const HYD_APPLY_TAU_S: float = 0.10
const HYD_RELEASE_TAU_S: float = 0.12

var system: StringName = &"air"
var reservoir_bar: float = CUT_OUT_BAR
var line_bar: float = 0.0
var leak_bar_per_s: float = 0.0
var parking_applied: bool = false
var _charging: bool = false
var _delay: PackedFloat32Array = PackedFloat32Array()
var _delay_i: int = 0
var _delay_dt: float = 0.0


static func for_spec(spec: TruckSpec) -> AirBrakeSystem:
	var a: AirBrakeSystem = AirBrakeSystem.new()
	a.system = spec.brake_system
	return a


func is_air() -> bool:
	return system == &"air"


func dead_time_s() -> float:
	return AIR_DEAD_TIME_S if is_air() else HYD_DEAD_TIME_S


## Dead time + apply tau: the constant-speed distance lost before braking.
func equivalent_lag_s() -> float:
	return (AIR_DEAD_TIME_S + AIR_APPLY_TAU_S) if is_air() else (HYD_DEAD_TIME_S + HYD_APPLY_TAU_S)


## Advances one step. `pedal` 0..1; `compressor_rpm_fraction` is engine
## rpm / redline (0 when the engine is off).
func step(pedal: float, compressor_rpm_fraction: float, dt: float) -> void:
	var demand: float = clampf(pedal, 0.0, 1.0)
	var delayed: float = _delayed(demand, dt)
	var full: float = FULL_SERVICE_BAR if is_air() else 1.0
	var target: float = delayed * (minf(full, reservoir_bar) if is_air() else full)
	var tau: float
	if is_air():
		tau = AIR_APPLY_TAU_S if target > line_bar else AIR_RELEASE_TAU_S
	else:
		tau = HYD_APPLY_TAU_S if target > line_bar else HYD_RELEASE_TAU_S
	var prev: float = line_bar
	line_bar = lerpf(line_bar, target, 1.0 - exp(-dt / tau))
	if not is_air():
		return
	reservoir_bar -= maxf(line_bar - prev, 0.0) * AIR_USE_PER_BAR
	reservoir_bar -= leak_bar_per_s * dt
	if reservoir_bar < CUT_IN_BAR:
		_charging = true
	elif reservoir_bar >= CUT_OUT_BAR:
		_charging = false
	if _charging:
		reservoir_bar += COMPRESSOR_BAR_PER_S * clampf(compressor_rpm_fraction / 0.75, 0.0, 1.0) * dt
	reservoir_bar = clampf(reservoir_bar, 0.0, CUT_OUT_BAR + 0.1)


func _delayed(v: float, dt: float) -> float:
	var n: int = maxi(int(round(dead_time_s() / maxf(dt, 1e-4))), 1)
	if _delay.size() != n or not is_equal_approx(_delay_dt, dt):
		_delay.resize(n)
		_delay.fill(0.0)
		_delay_i = 0
		_delay_dt = dt
	var out: float = _delay[_delay_i]
	_delay[_delay_i] = v
	_delay_i = (_delay_i + 1) % n
	return out


## Service brake fraction 0..1 of the full-pedal torque.
func service_fraction() -> float:
	return clampf(line_bar / FULL_SERVICE_BAR, 0.0, 1.0) if is_air() else clampf(line_bar, 0.0, 1.0)


## Spring (parking) brake fraction 0..1: the parking valve, or low pressure.
func spring_fraction() -> float:
	if parking_applied:
		return 1.0
	if not is_air():
		return 0.0
	return clampf((SPRING_RELEASE_BAR - reservoir_bar) / (SPRING_RELEASE_BAR - SPRING_APPLY_BAR), 0.0, 1.0)


func low_pressure_warning() -> bool:
	return is_air() and reservoir_bar < WARNING_BAR


func serialize() -> Dictionary:
	return {"reservoir_bar": reservoir_bar, "parking": parking_applied, "leak": leak_bar_per_s}
