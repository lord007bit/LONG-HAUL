class_name ContractAutopilot
extends RefCounted
## Drives an accepted contract end to end inside the Sim, with no 3D world:
## the empty run to the pickup, loading, the loaded legs through any drops,
## unloading and delivery. Each leg advances the clock in <= 1 h steps and
## goes through the same commands as play (RecordTruckUse for wear, fuel and
## fatigue; BuyFuel; PayToll; Rest; PickUpCargo; DropAtStop; DeliverContract),
## so the integration test and the Monte-Carlo balance runner exercise the
## real rules. Off-screen wear uses VehicleCondition.apply with nominal
## stress; cargo damage is a seeded draw by cargo class. Deterministic.

## Typical cargo damage per delivery by class (cal): draw = base x U^2.
const DAMAGE_BASE: Dictionary = {&"fragile": 0.06, &"reefer": 0.03, &"liquid": 0.015, &"bulk": 0.01,
	&"secured_rigid": 0.015, &"odc": 0.02}
## Traffic / junction slack on top of free-flow route hours.
const TIME_FACTOR: float = 1.12
const REFUEL_BELOW: float = 0.25
const STEP_S: int = 3600
const WORN_ENGINE_FUEL: float = 0.3


static func cd() -> CareerData:
	return CareerData.shared()


## Runs contract `id` to completion. Returns a summary with every event.
static func run(world: SimWorld, id: StringName) -> Dictionary:
	var c: Contract = world.contracts.get_active(id)
	var events: Array[SimEvent] = []
	var summary: Dictionary = new_summary(events)
	if c == null:
		summary["error"] = &"ERR_CON_NOT_ACTIVE"
		return summary
	var t: FleetTruck = world.fleet.truck(c.truck)
	if t == null:
		summary["error"] = &"ERR_FLEET_UNKNOWN_TRUCK"
		return summary
	var rng: SimRng = world.rng.stream(&"fleet_events")
	if c.state == Contract.ACCEPTED:
		if t.location != c.origin_place:
			drive_leg(world, t, t.location, c.origin_place, 0.0, summary)
		var r: SimResult = world.execute(ContractCommands.PickUpCargo.new(c.id, c.origin_place))
		if not r.ok:
			summary["error"] = r.error_key
			return summary
		events.append_array(r.events)
		_wait(world, int(r.events[0].payload["minutes"]) * 60, summary)
	var here: StringName = c.origin_place
	for d: StringName in c.drops:
		if c.drops_done.has(d):
			continue
		drive_leg(world, t, here, d, float(c.loaded_kg), summary)
		var rd: SimResult = world.execute(ContractCommands.DropAtStop.new(c.id, d))
		events.append_array(rd.events)
		_wait(world, 30 * 60, summary)
		here = d
	if world.contracts.get_active(id) == null:
		summary["error"] = &"ERR_CON_NOT_ACTIVE"     # failed en route (late)
		return summary
	drive_leg(world, t, here, c.dest_place, float(c.loaded_kg), summary)
	if world.contracts.get_active(id) == null:
		summary["error"] = &"ERR_CON_NOT_ACTIVE"
		return summary
	_wait(world, int(ContractGenerator.loading_hours(c.cargo, c.cargo_class) * 3600.0), summary)
	var u: float = rng.next_float()
	var damage: float = float(DAMAGE_BASE.get(c.cargo_class, 0.01)) * u * u
	# Better securing (Heavy Loads) means less shifting damage on rigid loads.
	if c.cargo_class == &"secured_rigid" or c.cargo_class == &"odc":
		damage /= RpgRules.effect(world.profile, "securing_mul")
	var region: StringName = ContractRoutes.region_of(c.dest_place)
	var report: Dictionary = {"damage": snappedf(damage, 0.0001), "tolls_paid": int(summary["tolls"]),
		"docked": c.has_tag(&"precision"), "rain": world.weather.rain_intensity(region) > 0.0, "ghat_clean": true}
	var rr: SimResult = world.execute(ContractCommands.DeliverContract.new(c.id, c.dest_place, report))
	events.append_array(rr.events)
	summary["ok"] = rr.ok
	if not rr.ok:
		summary["error"] = rr.error_key
	else:
		summary["payment"] = int(rr.events[0].payload["payment"])
		summary["xp"] = int(rr.events[0].payload["xp"])
	return summary


static func new_summary(events: Array[SimEvent] = []) -> Dictionary:
	return {"ok": false, "events": events, "tolls": 0, "fuel_cost": 0, "km": 0.0, "rests": 0, "drive_s": 0}


static func _wait(world: SimWorld, seconds: int, summary: Dictionary) -> void:
	if seconds > 0:
		(summary["events"] as Array).append_array(world.tick(seconds))


## One leg: fuel stops, hourly driving steps (wear, diesel, fatigue, rest),
## then the leg's FASTag tolls.
static func drive_leg(world: SimWorld, t: FleetTruck, from: StringName, to: StringName, load_kg: float, summary: Dictionary) -> void:
	if from == to:
		return
	var r: RoadRoute = ContractRoutes.route(from, to)
	if not r.found:
		return
	var cat: TruckCatalog = TruckCatalog.shared()
	var s: TruckSpec = t.build_spec(cat)
	var vclass: StringName = ContractPricing.class_of_spec(s, s.is_tractor())
	var load_frac: float = load_kg / maxf(s.max_payload_kg(), 1.0)
	var kmpl: float = ContractPricing.kmpl(vclass, load_frac)
	var total_s: int = int(r.hours * TIME_FACTOR * 3600.0)
	var total_km: float = r.real_km
	var done_s: int = 0
	var service: Dictionary = {}
	for comp: Dictionary in cat.components():
		service[StringName(comp["id"])] = float(comp.get("service_km", 0.0))
	var region: StringName = ContractRoutes.region_of(from)
	var ev: Array = summary["events"]
	while done_s < total_s:
		var step: int = mini(STEP_S, total_s - done_s)
		var km: float = total_km * float(step) / float(total_s)
		var tank: float = t.tank_l(cat)
		if t.fuel_l < tank * REFUEL_BELOW:
			var fr: SimResult = world.execute(FleetCommands.BuyFuel.new(t.id, tank - t.fuel_l, region))
			if fr.ok:
				summary["fuel_cost"] = int(summary["fuel_cost"]) + int(fr.events[0].payload["cost"])
				ev.append_array(fr.events)
		_rest_if_needed(world, region, summary)
		ev.append_array(world.tick(step))
		var cond: VehicleCondition = VehicleCondition.deserialize(t.condition.serialize())
		var wi: VehicleCondition.WearInput = VehicleCondition.WearInput.new()
		wi.km = km
		wi.engine_load_hours = float(step) / 3600.0 * (0.45 + 0.35 * load_frac)
		wi.overload_ratio = (s.kerb_mass_kg + load_kg) / maxf(s.gvw_kg if s.gvw_kg > 0.0 else s.gcw_kg, 1.0)
		cond.apply(wi, world.rng.stream(&"fleet_events"), service)
		# A worn engine burns more (up to +30 % at condition 0).
		var burn: float = km / kmpl * (1.0 + WORN_ENGINE_FUEL * (1.0 - t.condition.get_c(&"engine")))
		var use: Dictionary = {"fuel_l": maxf(t.fuel_l - burn, 0.0), "drive_s": step}
		var ur: SimResult = world.execute(FleetCommands.RecordTruckUse.new(t.id, cond.serialize(), use))
		ev.append_array(ur.events)
		summary["km"] = float(summary["km"]) + km
		summary["drive_s"] = int(summary["drive_s"]) + step
		done_s += step
	for p: RoadPoi in r.toll_plazas():
		var tr: SimResult = world.execute(FleetCommands.PayToll.new(t.id, p.id))
		if tr.ok and not tr.events.is_empty():
			summary["tolls"] = int(summary["tolls"]) + int(tr.events[0].payload["amount"])
	var ar: SimResult = world.execute(FleetCommands.ArriveAt.new(t.id, to))
	ev.append_array(ar.events)


## Rest policy: a tea break at the continuous-driving limit, a bed at a
## Vishram Ghar (or the cab if cash is short) once fatigue reaches "warn".
static func _rest_if_needed(world: SimWorld, region: StringName, summary: Dictionary) -> void:
	var p: RpgProfile = world.profile
	var f: Dictionary = cd().progression["fatigue"]
	var kind: StringName = &""
	if p.fatigue >= float(f["warn"]) or p.drive_today_s >= int(float(f["advise_daily_h"]) * 3600.0) + 4 * 3600:
		kind = &"sleep_bed" if world.credit.available(world) >= 11200 else &"sleep_cab"
	elif p.drive_cont_s >= RpgRules.continuous_limit_s(p):
		kind = &"meal" if world.credit.available(world) >= 18000 else &"tea"
	if kind == &"":
		return
	var r: SimResult = world.execute(RpgCommands.Rest.new(kind, region))
	if r.ok:
		(summary["events"] as Array).append_array(r.events)
		summary["rests"] = int(summary["rests"]) + 1
		_wait(world, int(r.events[0].payload["minutes"]) * 60, summary)
