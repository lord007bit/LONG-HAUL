class_name VehicleCondition
extends RefCounted
## Per-component condition and wear of one truck (vehicles-physics §5).
## Condition 1.0 = new, 0.0 = failed. Wear comes from usage counters the
## driving adapter accumulates (WearInput), so the same maths runs for the
## player truck (physics telemetry) and for fleet trucks driven off-screen
## (economic km with nominal stress). Failures are drawn from a seeded
## hazard model: p(per km) = base x f(condition) x f(overdue) x f(stress).
## Effects feed back into real model parameters (torque, clutch capacity,
## brake torque, tyre grip, spring rate). Pure; values (cal).

const COMPONENTS: Array[StringName] = [&"engine", &"cooling", &"clutch", &"gearbox", &"brakes", &"tyres",
	&"suspension", &"chassis", &"electrical", &"body"]

## Base wear per 1000 km under nominal use (fraction of condition).
const BASE_WEAR_PER_1000KM: Dictionary = {
	&"engine": 0.0064, &"cooling": 0.0056, &"clutch": 0.0050, &"gearbox": 0.0040, &"brakes": 0.0190,
	&"tyres": 0.0175, &"suspension": 0.0072, &"chassis": 0.0019, &"electrical": 0.0048, &"body": 0.0016,
}
## Base failure probability per km at condition 1, no overdue, no stress.
const BASE_HAZARD_PER_KM: Dictionary = {
	&"engine": 2e-7, &"cooling": 6e-7, &"clutch": 3e-7, &"gearbox": 3e-7, &"brakes": 5e-7,
	&"tyres": 2.5e-6, &"suspension": 6e-7, &"chassis": 1e-7, &"electrical": 6e-7, &"body": 0.0,
}
const CLUTCH_WEAR_PER_MJ: float = 0.0008
const BRAKE_WEAR_PER_MJ: float = 0.00002
const BRAKE_HOT_WEAR_PER_S: float = 0.00002   # above the fade threshold
const TYRE_WEAR_PER_MJ_SLIP: float = 0.0004
const OVERREV_WEAR_PER_S: float = 0.0004
const IMPACT_THRESHOLD_G: float = 0.6
const SUSPENSION_WEAR_PER_IMPACT_G: float = 0.0015
const CHASSIS_OVERLOAD_EXP: float = 4.0       # fatigue ~ (load ratio)^4
const COLLISION_BODY_PER_KJ: float = 0.0006
const COOLANT_NOMINAL_C: float = 88.0
const COOLANT_DERATE_C: float = 108.0
const COOLANT_BOIL_C: float = 120.0

## Usage accumulated since the last apply (zeroed by apply).
class WearInput:
	extends RefCounted
	var km: float = 0.0
	var engine_load_hours: float = 0.0       # hours x mean load fraction
	var overrev_s: float = 0.0
	var clutch_slip_j: float = 0.0
	var brake_energy_j: float = 0.0
	var brake_hot_s: float = 0.0
	var tyre_slip_j: float = 0.0
	var impacts_g: float = 0.0               # sum of vertical spikes above threshold (g)
	var overload_ratio: float = 1.0          # mass / GVW (mean)
	var collision_j: float = 0.0
	var hot_coolant_s: float = 0.0
	var road_roughness: float = 1.0          # 1 = good NH, 2 = rough district road

var condition: Dictionary = {}               # StringName -> float
var km_since_service: Dictionary = {}        # StringName -> float
var history: Array[Dictionary] = []          # repair/failure log
var failures: Dictionary = {}                # StringName -> StringName mode (active)
var wear_mul: Dictionary = {}                # upgrade multipliers per component
var coolant_c: float = COOLANT_NOMINAL_C
var cooling_mul: float = 1.0
var odometer_km: float = 0.0
const Q_COND: float = 1e-9
const Q_KM: float = 1e-6


func _init(initial: float = 1.0) -> void:
	for c: StringName in COMPONENTS:
		condition[c] = initial
		km_since_service[c] = 0.0
		wear_mul[c] = 1.0


func get_c(c: StringName) -> float:
	return float(condition.get(c, 1.0))


## Mean condition weighted by part value (for valuations).
func overall(components: Array[Dictionary] = []) -> float:
	if components.is_empty():
		var s: float = 0.0
		for c: StringName in COMPONENTS:
			s += get_c(c)
		return s / float(COMPONENTS.size())
	var num: float = 0.0
	var den: float = 0.0
	for comp: Dictionary in components:
		var w: float = float(comp["part_share"])
		num += get_c(StringName(comp["id"])) * w
		den += w
	return num / den if den > 0.0 else 1.0


## `overall(components)` with the table pre-split by `weights_of` — for views
## that value hundreds of trucks per refresh.
func overall_weighted(ids: Array[StringName], weights: PackedFloat32Array) -> float:
	var num: float = 0.0
	var den: float = 0.0
	for i: int in ids.size():
		num += float(condition.get(ids[i], 1.0)) * weights[i]
		den += weights[i]
	return num / den if den > 0.0 else 1.0


## Splits a component table into ids and part-value weights for `overall_weighted`.
static func weights_of(components: Array[Dictionary]) -> Array:
	var ids: Array[StringName] = []
	var w: PackedFloat32Array = PackedFloat32Array()
	for comp: Dictionary in components:
		ids.append(StringName(comp["id"]))
		w.append(float(comp["part_share"]))
	return [ids, w]


## Applies accumulated wear; returns failures drawn this call (mode ids).
func apply(input: WearInput, rng: SimRng, service_km: Dictionary = {}) -> Array[StringName]:
	odometer_km += input.km
	var stress: float = clampf(pow(maxf(input.overload_ratio, 0.5), 2.0), 0.25, 4.0)
	var k1000: float = input.km / 1000.0 * input.road_roughness
	var wear: Dictionary = {}
	for c: StringName in COMPONENTS:
		wear[c] = float(BASE_WEAR_PER_1000KM[c]) * k1000
	wear[&"engine"] += input.overrev_s * OVERREV_WEAR_PER_S + input.hot_coolant_s * 0.0002
	wear[&"engine"] *= 0.7 + 0.3 * stress
	wear[&"cooling"] *= 0.8 + 0.2 * stress
	wear[&"clutch"] += input.clutch_slip_j / 1e6 * CLUTCH_WEAR_PER_MJ
	wear[&"brakes"] += input.brake_energy_j / 1e6 * BRAKE_WEAR_PER_MJ + input.brake_hot_s * BRAKE_HOT_WEAR_PER_S
	wear[&"tyres"] = wear[&"tyres"] * stress + input.tyre_slip_j / 1e6 * TYRE_WEAR_PER_MJ_SLIP
	wear[&"suspension"] = wear[&"suspension"] * stress + input.impacts_g * SUSPENSION_WEAR_PER_IMPACT_G
	wear[&"chassis"] *= pow(maxf(input.overload_ratio, 0.5), CHASSIS_OVERLOAD_EXP)
	wear[&"body"] += input.collision_j / 1000.0 * COLLISION_BODY_PER_KJ
	for c: StringName in COMPONENTS:
		condition[c] = clampf(get_c(c) - float(wear[c]) * float(wear_mul.get(c, 1.0)), 0.0, 1.0)
		km_since_service[c] = float(km_since_service[c]) + input.km
	quantize()
	var out: Array[StringName] = []
	if rng == null or input.km <= 0.0:
		return out
	for c: StringName in COMPONENTS:
		if failures.has(c):
			continue
		var p: float = hazard_per_km(c, service_km, stress) * input.km
		if p > 0.0 and rng.next_float() < p:
			var mode: StringName = failure_mode(c)
			failures[c] = mode
			out.append(mode)
			history.append({"km": odometer_km, "event": "failure", "component": String(c), "mode": String(mode)})
	return out


## Failure probability per km for a component.
func hazard_per_km(c: StringName, service_km: Dictionary, stress: float) -> float:
	var cond: float = get_c(c)
	var f_cond: float = 1.0 + 40.0 * pow(1.0 - cond, 3.0)
	var interval: float = float(service_km.get(c, 0.0))
	var f_overdue: float = 1.0
	if interval > 0.0:
		f_overdue = 1.0 + 2.0 * maxf(float(km_since_service[c]) / interval - 1.0, 0.0)
	return float(BASE_HAZARD_PER_KM[c]) * f_cond * f_overdue * stress


static func failure_mode(c: StringName) -> StringName:
	match c:
		&"engine": return &"engine_power_loss"
		&"cooling": return &"overheat"
		&"clutch": return &"clutch_slip"
		&"gearbox": return &"gear_pop_out"
		&"brakes": return &"air_leak"
		&"tyres": return &"puncture"
		&"suspension": return &"leaf_crack"
		&"chassis": return &"frame_crack"
		&"electrical": return &"lights_fail"
	return &"none"


## Coolant temperature (§5 cooling): rises with engine heat (power x load)
## and the ambient, falls with the radiator's capacity (cooling condition,
## airflow from speed and the fan). Returns the engine derate factor.
func step_coolant(engine_power_w: float, rated_power_w: float, ambient_c: float, speed_ms: float, dt: float) -> float:
	var cap: float = cooling_mul * (0.45 + 0.55 * get_c(&"cooling")) * (0.75 + 0.25 * clampf(speed_ms / 15.0, 0.0, 1.0))
	if failures.has(&"cooling"):
		cap *= 0.55
	var heat: float = clampf(engine_power_w / maxf(rated_power_w, 1.0), 0.0, 1.2)
	var eq: float = ambient_c + 18.0 + 40.0 * heat / maxf(cap, 0.1)
	eq = maxf(eq, COOLANT_NOMINAL_C) if eq > COOLANT_NOMINAL_C - 5.0 else eq
	coolant_c = lerpf(coolant_c, eq, 1.0 - exp(-dt / 240.0))
	if coolant_c <= COOLANT_DERATE_C:
		return 1.0
	return clampf(1.0 - (coolant_c - COOLANT_DERATE_C) / (COOLANT_BOIL_C - COOLANT_DERATE_C) * 0.6, 0.4, 1.0)


# --- effects on model parameters -----------------------------------------

func engine_power_factor() -> float:
	var f: float = 0.78 + 0.22 * smoothstep(0.0, 0.6, get_c(&"engine"))
	return f * (0.7 if failures.has(&"engine") else 1.0)


func clutch_capacity_factor() -> float:
	var f: float = 0.55 + 0.45 * smoothstep(0.0, 0.45, get_c(&"clutch"))
	return f * (0.6 if failures.has(&"clutch") else 1.0)


func brake_torque_factor() -> float:
	return 0.72 + 0.28 * smoothstep(0.0, 0.5, get_c(&"brakes"))


func air_leak_bar_per_s() -> float:
	return 0.05 if failures.has(&"brakes") else 0.0


func tyre_grip_factor() -> float:
	return 0.86 + 0.14 * smoothstep(0.0, 0.7, get_c(&"tyres"))


func spring_rate_factor() -> float:
	var f: float = 0.88 + 0.12 * get_c(&"suspension")
	return f * (0.7 if failures.has(&"suspension") else 1.0)


## Restores a component (repair or replace). `quality` caps the result.
func restore(c: StringName, amount: float, quality: float, at_km: float, kind: String) -> void:
	var before: float = get_c(c)
	condition[c] = snappedf(clampf(maxf(before, lerpf(before, 1.0, amount) * quality), 0.0, 1.0), Q_COND)
	km_since_service[c] = 0.0
	failures.erase(c)
	history.append({"km": at_km, "event": kind, "component": String(c), "before": before, "after": get_c(c)})


## Snaps wear state to fixed grids so that values survive the JSON save
## round trip exactly (the parser can be one ulp off; a snapped value
## re-snaps to itself), keeping a reloaded career bit-identical.
func quantize() -> void:
	for c: StringName in COMPONENTS:
		condition[c] = snappedf(get_c(c), Q_COND)
		km_since_service[c] = snappedf(float(km_since_service[c]), Q_KM)
	odometer_km = snappedf(odometer_km, Q_KM)


func serialize() -> Dictionary:
	var cond: Dictionary = {}
	var svc: Dictionary = {}
	for c: StringName in COMPONENTS:
		cond[String(c)] = get_c(c)
		svc[String(c)] = float(km_since_service[c])
	var fails: Dictionary = {}
	for c: StringName in failures:
		fails[String(c)] = String(failures[c])
	var mul: Dictionary = {}
	for c: StringName in wear_mul:
		mul[String(c)] = float(wear_mul[c])
	return {"condition": cond, "km_since_service": svc, "failures": fails, "history": history.duplicate(true),
		"coolant_c": coolant_c, "odometer_km": odometer_km, "wear_mul": mul, "cooling_mul": cooling_mul}


static func deserialize(d: Dictionary) -> VehicleCondition:
	var v: VehicleCondition = VehicleCondition.new()
	for k: String in d.get("condition", {}):
		v.condition[StringName(k)] = float(d["condition"][k])
	for k: String in d.get("km_since_service", {}):
		v.km_since_service[StringName(k)] = float(d["km_since_service"][k])
	for k: String in d.get("failures", {}):
		v.failures[StringName(k)] = StringName(d["failures"][k])
	for k: String in d.get("wear_mul", {}):
		v.wear_mul[StringName(k)] = float(d["wear_mul"][k])
	for h: Variant in d.get("history", []):
		v.history.append(h)
	v.coolant_c = float(d.get("coolant_c", COOLANT_NOMINAL_C))
	v.odometer_km = float(d.get("odometer_km", 0.0))
	v.cooling_mul = float(d.get("cooling_mul", 1.0))
	v.quantize()
	return v
