class_name RetarderModel
extends RefCounted
## Auxiliary (endurance) brakes, driven by one stalk (vehicles-physics §3.5):
## stage 1 closes the exhaust brake; stages 2..N engage the hydraulic
## retarder (heavy/premium trucks) in equal steps. The exhaust brake works
## through the engine, so it needs a gear and a closed clutch and grows with
## engine speed: a low gear on a descent is the player's main tool against
## fade. The hydraulic retarder acts on the propeller shaft, its torque grows
## with shaft speed and it derates when its oil overheats. Pure (cal).

const EXHAUST_MIN_FRACTION: float = 0.25     # at idle, rising to 1 at 90 % of redline
const RETARDER_FULL_RPM: float = 1400.0      # propeller-shaft rpm for full torque
const OIL_THERMAL_MASS_J_PER_C: float = 60000.0
const OIL_COOLING_W_PER_C: float = 1100.0    # through the engine cooling circuit
const OIL_DERATE_START_C: float = 130.0
const OIL_DERATE_FULL_C: float = 170.0
const OIL_DERATE_MIN: float = 0.35
const AMBIENT_C: float = 35.0

var exhaust_brake_nm: float = 0.0
var retarder_max_nm: float = 0.0
var retarder_stages: int = 0
var stage: int = 0
var oil_c: float = AMBIENT_C


static func for_spec(spec: TruckSpec) -> RetarderModel:
	var r: RetarderModel = RetarderModel.new()
	r.exhaust_brake_nm = spec.exhaust_brake_nm
	if spec.retarder_type != &"none" and spec.retarder_max_nm > 0.0:
		r.retarder_max_nm = spec.retarder_max_nm
		r.retarder_stages = maxi(spec.retarder_stages, 1)
	return r


func max_stage() -> int:
	var s: int = retarder_stages
	if exhaust_brake_nm > 0.0:
		s += 1
	return s


func set_stage(s: int) -> void:
	stage = clampi(s, 0, max_stage())


func exhaust_active() -> bool:
	return exhaust_brake_nm > 0.0 and stage >= 1


## Exhaust-brake torque at the crankshaft (positive = braking), for an
## engine speed; zero above idle-cut only when the stalk is off.
func exhaust_torque(rpm: float, idle_rpm: float, redline_rpm: float, throttle: float) -> float:
	if not exhaust_active() or throttle > 0.05:
		return 0.0
	var t: float = clampf((rpm - idle_rpm) / maxf(redline_rpm * 0.9 - idle_rpm, 1.0), 0.0, 1.0)
	return exhaust_brake_nm * lerpf(EXHAUST_MIN_FRACTION, 1.0, t)


func retarder_fraction() -> float:
	if retarder_stages <= 0:
		return 0.0
	var first: int = 2 if exhaust_brake_nm > 0.0 else 1
	return clampf(float(stage - first + 1) / float(retarder_stages), 0.0, 1.0)


func oil_derate() -> float:
	var t: float = clampf((oil_c - OIL_DERATE_START_C) / (OIL_DERATE_FULL_C - OIL_DERATE_START_C), 0.0, 1.0)
	return lerpf(1.0, OIL_DERATE_MIN, t)


## Hydraulic retarder torque at the propeller shaft (positive = braking).
func retarder_torque(shaft_rpm: float, throttle: float) -> float:
	var f: float = retarder_fraction()
	if f <= 0.0 or throttle > 0.05:
		return 0.0
	var s: float = clampf(absf(shaft_rpm) / RETARDER_FULL_RPM, 0.0, 1.0)
	return retarder_max_nm * f * s * (2.0 - s) * oil_derate()


## Heats the oil with the absorbed power and cools it through the engine.
func step(absorbed_w: float, dt: float) -> void:
	oil_c += (maxf(absorbed_w, 0.0) - OIL_COOLING_W_PER_C * (oil_c - AMBIENT_C)) * dt / OIL_THERMAL_MASS_J_PER_C
	oil_c = maxf(oil_c, AMBIENT_C)
