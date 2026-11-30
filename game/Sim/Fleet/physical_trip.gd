class_name PhysicalTrip
extends RefCounted
## Reference "physically simulated autopilot trip" for macro↔physical
## parity (testing-strategy §3, Stage 5): drives a TruckSpec along a route
## with the time-stepped LongitudinalSim (engine torque curve, gearbox,
## tyre rolling resistance, aero, grade) under an economy-driving autopilot
## (cruise controller, shortest-rpm gear choice that still pulls, braking to
## the limit on descents and ghats), integrating diesel from the engine's
## BSFC map. Same distance/grade convention as RouteModel: real metres along
## the route, in-game gradient. Headless and deterministic.

const DT: float = 1.0
const KP: float = 0.6
const SHIFT_UP_RPM_SHARE: float = 0.55
const SHIFT_DOWN_RPM_SHARE: float = 0.25


## {drive_s, fuel_l, real_km} for a route at a payload.
static func run(r: RoadRoute, spec: TruckSpec) -> Dictionary:
	var out: Dictionary = {"drive_s": 0.0, "fuel_l": 0.0, "real_km": 0.0}
	if r == null or not r.found:
		return out
	var profile: Array[Vector3] = _profile(r)   # (start real m, grade, limit m/s)
	var ch: Array[Vector4] = RouteModel.chunks(r)
	var total: float = ch[ch.size() - 1].x + ch[ch.size() - 1].w
	var sim: LongitudinalSim = LongitudinalSim.new(spec)
	sim.auto_shift = false
	spec.gearbox.set_gear(1)
	var e: EngineModel = spec.engine
	var span: float = e.redline_rpm - e.idle_rpm
	var idx: int = 0
	var t: float = 0.0
	var fuel: float = 0.0
	var guard: int = int(total / 2.0) + 20000
	while sim.distance_m < total and guard > 0:
		guard -= 1
		while idx + 1 < profile.size() and sim.distance_m >= profile[idx + 1].x:
			idx += 1
		var grade: float = profile[idx].y
		var target: float = profile[idx].z
		# Look ahead one chunk for a lower limit (brake before ghats/towns).
		if idx + 1 < profile.size() and profile[idx + 1].x - sim.distance_m < 300.0:
			target = minf(target, profile[idx + 1].z)
		sim.grade = grade
		var err: float = target - sim.speed_ms
		# Cruise controller: feed-forward throttle for the road load plus a
		# proportional term; full throttle to pull up to speed.
		sim.throttle = 1.0 if err > 2.0 else 0.5
		_choose_gear(sim, span)
		var gb0: GearboxModel = spec.gearbox
		var rpm0: float = maxf(gb0.engine_rpm_from_wheel(sim.speed_ms / spec.wheel_radius_m), e.idle_rpm)
		var f_need: float = RouteModel.resistance(spec, grade, sim.speed_ms) + spec.total_mass() * clampf(err, -1.0, 1.0) * KP * 0.3
		var t_need: float = f_need * spec.wheel_radius_m / maxf(gb0.total_ratio() * gb0.efficiency, 0.01)
		var ff: float = (t_need + e.friction_torque(rpm0)) / maxf(e.full_load_torque(rpm0), 1.0)
		sim.throttle = 1.0 if err > 2.0 else clampf(ff, 0.0, 1.0)
		if f_need < 0.0 and err < 0.0:
			sim.throttle = 0.0
		sim.brake_pedal = clampf(-err * 0.15, 0.0, 0.6) if err < -0.8 else 0.0
		sim.step(DT)
		var gb: GearboxModel = spec.gearbox
		var omega_e: float = sim.engine_rpm * TAU / 60.0
		var torque: float = e.net_torque(sim.engine_rpm, sim.throttle) if gb.gear != 0 else 0.0
		var brake_w: float = maxf(torque * omega_e, 0.0)
		fuel += e.fuel_flow_lps(maxf(sim.engine_rpm, e.idle_rpm), sim.throttle, brake_w, spec.bsfc_min_g_kwh) * DT
		t += DT
	out["drive_s"] = t
	out["fuel_l"] = fuel
	out["real_km"] = sim.distance_m / 1000.0
	return out


## Economy gear choice: the highest gear that keeps rpm above the shift-down
## point and can still deliver the force the controller asks for.
static func _choose_gear(sim: LongitudinalSim, span: float) -> void:
	var spec: TruckSpec = sim.spec
	var gb: GearboxModel = spec.gearbox
	var e: EngineModel = spec.engine
	var omega: float = sim.speed_ms / spec.wheel_radius_m
	var need: float = RouteModel.resistance(spec, sim.grade, sim.speed_ms) + (spec.total_mass() * 0.15 if sim.throttle > 0.9 else 0.0)
	if sim.throttle >= 0.95:
		# Pulling hard (climb or acceleration): the gear with the most power.
		var best_p: int = gb.gear
		var best_f: float = -INF
		for g: int in range(1, gb.gear_count() + 1):
			gb.set_gear(g)
			var r2: float = maxf(gb.engine_rpm_from_wheel(omega), e.idle_rpm)
			if r2 >= e.redline_rpm * 0.97:
				continue
			var f2: float = gb.wheel_torque(e.net_torque(r2, 1.0)) / spec.wheel_radius_m
			if f2 > best_f:
				best_f = f2
				best_p = g
		gb.set_gear(best_p)
		return
	var best: int = 1
	for g: int in range(gb.gear_count(), 0, -1):
		gb.set_gear(g)
		var rpm: float = gb.engine_rpm_from_wheel(omega)
		if rpm >= e.redline_rpm * 0.95:
			continue
		if rpm < e.idle_rpm + span * SHIFT_DOWN_RPM_SHARE and g > 1:
			continue
		var f: float = gb.wheel_torque(e.net_torque(maxf(rpm, e.idle_rpm), 1.0)) / spec.wheel_radius_m
		if f >= need * 1.1 or g == 1:
			best = g
			break
	gb.set_gear(best)


## Route as chunks (start real metre, grade, speed limit m/s).
static func _profile(r: RoadRoute) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for c: Vector4 in RouteModel.chunks(r):
		out.append(Vector3(c.x, c.y, c.z))
	return out
