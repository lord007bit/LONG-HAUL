class_name RouteModel
extends RefCounted
## Macro travel model for one route leg (business-economy §7.1): time and
## diesel per segment from the truck's power-to-weight ratio, the gradient
## profile, the speed limit (ghats 40 km/h) and the resistance forces, with
## an energy-based fuel estimate from the engine's BSFC map. Used by the AI
## fleet's macro simulation and by the player's autopilot, so a macro trip
## and a physically simulated trip agree (parity test, testing-strategy §3:
## time ±10 %, fuel ±8 %).
##
## Distances are real km (econ scale); the gradient is the in-game profile
## (heights over game metres), applied over the real distance — the same
## convention as PhysicalTrip. Results are free-flow; callers add traffic
## slack (fleet.time_traffic_mul / fuel_traffic_mul). Cached per process.

const CHUNK_REAL_M: float = 1000.0
const AIR_DENSITY: float = 1.2
const G: float = 9.81
## Share of rated power a professional driver uses on a climb.
const CLIMB_POWER_SHARE: float = 0.88
## Cruise rpm as a share between idle and redline (economy driving).
const CRUISE_RPM_SHARE: float = 0.42
## Free-flow cruise under the limit (drivers do not sit on the limiter).
const CRUISE_SPEED_SHARE: float = 0.96
const ACCEL_EFFICIENCY: float = 0.85
## Small speed corrections, gear steps and part-throttle transients the
## steady-state chunks do not see; fitted against PhysicalTrip (16 runs:
## 4 routes x 2 trucks x empty/full, mean fuel error ~0 after this factor).
const TRANSIENT_FUEL_MUL: float = 1.06

static var _cache: Dictionary = {}


## {drive_s, fuel_l, real_km, climb_m} for a route with a truck spec at a
## payload. `key` (optional) caches the result; pass "" to skip the cache.
static func leg(r: RoadRoute, spec: TruckSpec, key: String = "") -> Dictionary:
	if key != "" and _cache.has(key):
		return _cache[key]
	var out: Dictionary = {"drive_s": 0.0, "fuel_l": 0.0, "real_km": 0.0, "climb_m": 0.0}
	if r == null or not r.found or spec == null:
		return out
	var v_prev: float = 0.0
	for c: Vector4 in chunks(r):
		var grade: float = c.y
		var v: float = minf(c.z, climb_speed(spec, grade))
		var chunk: Dictionary = chunk_cost(spec, grade, v, c.w)
		out["drive_s"] = float(out["drive_s"]) + float(chunk["t"])
		out["fuel_l"] = float(out["fuel_l"]) + float(chunk["fuel"])
		if v > v_prev:
			out["fuel_l"] = float(out["fuel_l"]) + accel_fuel(spec, v_prev, v)
			out["drive_s"] = float(out["drive_s"]) + accel_time(spec, v_prev, v, grade)
		if grade > 0.0:
			out["climb_m"] = float(out["climb_m"]) + grade * c.w
		v_prev = v
	out["fuel_l"] = float(out["fuel_l"]) * TRANSIENT_FUEL_MUL
	out["real_km"] = r.real_km
	if key != "":
		_cache[key] = out
	return out


## Cache key for a fleet truck on a route at a payload (10 % load buckets).
static func key_for(from_place: StringName, to_place: StringName, t: FleetTruck, payload_kg: float, mode: StringName = &"fastest") -> String:
	return "%s|%s|%s|%s|%s|%s|%d" % [from_place, to_place, mode, t.model, t.body_id, ",".join(PackedStringArray(t.upgrades)), roundi(payload_kg / 500.0)]


## Leg estimate for a fleet truck between two places (cached).
static func leg_for(t: FleetTruck, from_place: StringName, to_place: StringName, payload_kg: float, mode: StringName = &"fastest") -> Dictionary:
	var key: String = key_for(from_place, to_place, t, payload_kg, mode)
	if _cache.has(key):
		return _cache[key]
	var spec: TruckSpec = t.build_spec(TruckCatalog.shared(), roundf(payload_kg / 500.0) * 500.0)
	return leg(ContractRoutes.route(from_place, to_place, mode), spec, key)


## The route as travel-order chunks: (start real m, grade, cruise limit m/s,
## length real m). Shared with PhysicalTrip so both see the same road.
static func chunks(r: RoadRoute) -> Array[Vector4]:
	var out: Array[Vector4] = []
	var net: RoadNetwork = RoadNetwork.shared()
	var pos: float = 0.0
	for i: int in r.segments.size():
		var seg: RoadSegment = net.segments[r.segments[i]]
		var fwd: bool = r.directions[i] > 0
		var scale: float = seg.econ_scale()
		var n: int = maxi(int(ceilf(seg.real_km * 1000.0 / CHUNK_REAL_M)), 1)
		var limit: float = seg.speed_limit_kmh(true) / 3.6 * CRUISE_SPEED_SHARE
		for k: int in n:
			var a: float = float(k) / float(n)
			var b: float = float(k + 1) / float(n)
			var s0: float = seg.length * (a if fwd else 1.0 - a)
			var s1: float = seg.length * (b if fwd else 1.0 - b)
			var dg: float = absf(s1 - s0)
			var grade: float = (seg.height_at_s(s1) - seg.height_at_s(s0)) / maxf(dg, 0.01)
			out.append(Vector4(pos, grade, limit, dg * scale))
			pos += dg * scale
	return out


static func resistance(spec: TruckSpec, grade: float, v: float) -> float:
	var m: float = spec.total_mass()
	var theta: float = atan(grade)
	return m * G * (spec.tyre.rolling_resistance * cos(theta) + sin(theta)) + 0.5 * AIR_DENSITY * spec.drag_cda_m2 * v * v


static func rated_power_w(spec: TruckSpec) -> float:
	var best: float = 0.0
	var e: EngineModel = spec.engine
	var rpm: float = e.idle_rpm
	while rpm <= e.redline_rpm:
		best = maxf(best, e.net_torque(rpm, 1.0) * rpm * TAU / 60.0)
		rpm += 100.0
	return best


## Steady speed (m/s) the truck can hold on a grade with the climb power share.
static func climb_speed(spec: TruckSpec, grade: float) -> float:
	var p: float = rated_power_w(spec) * CLIMB_POWER_SHARE * spec.gearbox.efficiency
	var lo: float = 0.5
	var hi: float = 40.0
	if resistance(spec, grade, hi) * hi <= p:
		return hi
	for _i: int in 30:
		var mid: float = (lo + hi) * 0.5
		if resistance(spec, grade, mid) * mid > p:
			hi = mid
		else:
			lo = mid
	return lo


## Time and diesel for a chunk of `d` metres at steady speed `v`.
static func chunk_cost(spec: TruckSpec, grade: float, v: float, d: float) -> Dictionary:
	var t: float = d / maxf(v, 0.1)
	var f_res: float = resistance(spec, grade, v)
	var wheel_w: float = f_res * v
	if wheel_w <= 0.0:
		# Downhill at the limit: overrun fuel cut (engine braking / service brakes).
		return {"t": t, "fuel": 0.0}
	var brake_w: float = wheel_w / spec.gearbox.efficiency
	return {"t": t, "fuel": fuel_lps(spec, brake_w) * t}


## Diesel flow (L/s) at a brake power with an economy-driving rpm choice.
static func fuel_lps(spec: TruckSpec, brake_w: float) -> float:
	var e: EngineModel = spec.engine
	var rpm: float = e.idle_rpm + (e.redline_rpm - e.idle_rpm) * CRUISE_RPM_SHARE
	var full: float = maxf(e.full_load_torque(rpm) * rpm * TAU / 60.0, 1.0)
	if brake_w > full * 0.95:
		# Climbing at high power: the driver holds a higher rpm.
		rpm = e.idle_rpm + (e.redline_rpm - e.idle_rpm) * 0.62
		full = maxf(e.full_load_torque(rpm) * rpm * TAU / 60.0, 1.0)
	var throttle: float = clampf(brake_w / full, 0.05, 1.0)
	return e.fuel_flow_lps(rpm, throttle, brake_w, spec.bsfc_min_g_kwh)


## Extra diesel to accelerate from v0 to v1 (kinetic energy / efficiency).
static func accel_fuel(spec: TruckSpec, v0: float, v1: float) -> float:
	var ej: float = 0.5 * spec.total_mass() * (v1 * v1 - v0 * v0) / (ACCEL_EFFICIENCY * spec.gearbox.efficiency)
	var p: float = rated_power_w(spec) * 0.8
	var t: float = ej / maxf(p, 1.0)
	return fuel_lps(spec, p) * t


## Extra time lost while accelerating from v0 to v1 (vs. already at v1).
static func accel_time(spec: TruckSpec, v0: float, v1: float, grade: float) -> float:
	var p: float = rated_power_w(spec) * 0.8 * spec.gearbox.efficiency
	var m: float = spec.total_mass()
	var v: float = v0
	var t: float = 0.0
	var lost: float = 0.0
	var dt: float = 1.0
	while v < v1 - 0.05 and t < 300.0:
		var f: float = minf(p / maxf(v, 1.5), 0.25 * m * G) - resistance(spec, grade, v)
		if f <= 0.0:
			break
		var dv: float = f / m * dt
		lost += (1.0 - (v + dv * 0.5) / v1) * dt
		v += dv
		t += dt
	return lost
