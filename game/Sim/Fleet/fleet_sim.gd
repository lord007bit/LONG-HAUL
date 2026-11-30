class_name FleetSim
extends RefCounted
## AI fleet macro simulation (business-economy §7). Each trip follows its
## planned legs on the road graph with the RouteModel's per-leg time and
## diesel (validated against PhysicalTrip, test_fleet_parity). Every game
## hour each trip is advanced through driving slices bounded by the leg, the
## hours policy (continuous and daily limits) and fatigue. At each leg end
## it pays for the diesel burned on the leg at the regional price (fleet fuel
## card; a depot fuel facility at the leg start is cheaper) and the leg's
## FASTag tolls. It wears the truck through the same hazard model as the
## player's truck, and rolls punctures, breakdowns, accidents and
## checkpoints from a per-trip random stream.
##
## Threading: the advance step touches only the trip's own truck, driver
## and contract plus a read-only context, and returns its ledger postings
## and events, so trips run in parallel on the WorkerThreadPool. Results are
## applied on the calling thread in trip-id order, so threaded and serial
## runs give identical state (test_fleet_sim). Routine progress emits no
## events; only outcomes do.

const THREAD_MIN_TRIPS: int = 24
const MAX_SLICE_S: float = 3600.0
const DROP_WAIT_S: int = 30 * 60
const MEMO_FUEL: StringName = &"FIN_MEMO_FLEET_FUEL"
const MEMO_TOLL: StringName = &"FIN_MEMO_FLEET_TOLL"
const MEMO_REPAIR: StringName = &"FIN_MEMO_FLEET_ROADSIDE"
const MEMO_SERVICE: StringName = &"FIN_MEMO_FLEET_SERVICE"
const MEMO_UPKEEP: StringName = &"FIN_MEMO_FLEET_UPKEEP"
const MEMO_REST: StringName = &"FIN_MEMO_FLEET_REST"
const MEMO_CLAIM: StringName = &"FIN_MEMO_INSURANCE_CLAIM"
const MEMO_FREIGHT: StringName = &"FIN_MEMO_FLEET_FREIGHT"

static var use_threads: bool = true
## Number of trips advanced by the last hourly step (benchmarks time
## run_batch from the outside; Sim never reads the wall clock).
static var last_trip_count: int = 0

static var _batch: Array = []
static var _batch_out: Array = []
static var _batch_ctx: Dictionary = {}
static var _nearby: Dictionary = {}


static func cfg() -> Dictionary:
	return BusinessData.shared().fleet()


# --- planning ------------------------------------------------------------------

## One leg between places: RouteModel time and diesel, traffic allowances,
## tolls for the truck's axles. {} when unreachable.
static func make_leg(world: SimWorld, t: FleetTruck, from: StringName, to: StringName, kind: StringName, load_kg: float,
		mode: StringName = &"fastest") -> Dictionary:
	if from == to:
		return {}
	var r: RoadRoute = ContractRoutes.route(from, to, mode)
	if r == null or not r.found:
		return {}
	var m: Dictionary = RouteModel.leg_for(t, from, to, load_kg, mode)
	var c: Dictionary = cfg()
	var cat: TruckCatalog = TruckCatalog.shared()
	var spec: TruckSpec = t.build_spec(cat)
	var axles: int = spec.axles.size()
	var gvw: float = spec.gvw_kg if spec.gvw_kg > 0.0 else spec.gcw_kg
	var fuel: float = float(m["fuel_l"]) * float(c["fuel_traffic_mul"]) * RpgRules.effect(world.profile, "fleet_route_eff_mul")
	if kind == FleetTrip.LEG_EMPTY or kind == FleetTrip.LEG_RETURN or kind == FleetTrip.LEG_REPOSITION:
		fuel *= RpgRules.effect(world.profile, "fleet_empty_km_mul")
	return {"from": from, "to": to, "kind": kind, "km": snappedf(r.real_km, 0.01),
		"drive_s": snappedf(float(m["drive_s"]) * float(c["time_traffic_mul"]), 1.0), "fuel_l": snappedf(fuel, 0.01),
		"load_kg": load_kg, "load_frac": snappedf(clampf(load_kg / maxf(spec.max_payload_kg(), 1.0), 0.0, 1.5), 0.001),
		"overload": snappedf((spec.kerb_mass_kg + load_kg) / maxf(gvw, 1.0), 0.001), "tolls_paise": ContractRoutes.toll_paise(r, axles), "region": ContractRoutes.region_of(from),
		"ghat": ContractRoutes.crosses_ghat(r), "mode": mode}


## Where a driver's truck goes home to (its depot), or &"" (stay put).
static func home_place(world: SimWorld, d: Driver) -> StringName:
	if d == null or d.depot == &"" or not bool(cfg()["return_to_depot"]):
		return &""
	return StringName(world.business.depots.get_depot(d.depot).get("place", ""))


## Legs for a contract: empty run to the shipper, loaded legs through the
## drops to the consignee, then home to the depot.
static func plan_contract(world: SimWorld, t: FleetTruck, d: Driver, c: Contract) -> Array[Dictionary]:
	var legs: Array[Dictionary] = []
	var mode: StringName = &"fastest"
	if t.location != c.origin_place:
		var e: Dictionary = make_leg(world, t, t.location, c.origin_place, FleetTrip.LEG_EMPTY, 0.0, mode)
		if e.is_empty():
			return []
		legs.append(e)
	var here: StringName = c.origin_place
	for stop: StringName in c.drops:
		var l: Dictionary = make_leg(world, t, here, stop, FleetTrip.LEG_LOADED, float(c.weight_kg), mode)
		if l.is_empty():
			return []
		legs.append(l)
		here = stop
	var last: Dictionary = make_leg(world, t, here, c.dest_place, FleetTrip.LEG_LOADED, float(c.weight_kg), mode)
	if last.is_empty():
		return []
	legs.append(last)
	var home: StringName = home_place(world, d)
	if home != &"" and home != c.dest_place:
		var back: Dictionary = make_leg(world, t, c.dest_place, home, FleetTrip.LEG_RETURN, 0.0, mode)
		if not back.is_empty():
			legs.append(back)
	return legs


static func driver_fuel_mul(d: Driver) -> float:
	return (1.0 + 0.12 * (0.5 - d.fuel_eff)) * d.trait_effect("fuel_mul")


static func driver_time_mul(d: Driver) -> float:
	return (1.0 + 0.06 * (0.5 - d.driving)) / d.trait_effect("pace_mul")


static func fuel_price(world: SimWorld, region: StringName, place: StringName) -> int:
	var p: int = world.economy.diesel_paise(region)
	var dep: StringName = world.business.depots.at_place(place)
	if dep != &"":
		p = int(roundf(float(p) * (1.0 - DepotRules.module_value(world, dep, &"fuel"))))
	return p


## Dispatch estimate (business-economy §7.3): revenue − fuel − tolls −
## salary share − wear. {} when the contract cannot be routed.
static func estimate(world: SimWorld, t: FleetTruck, d: Driver, c: Contract) -> Dictionary:
	var legs: Array[Dictionary] = plan_contract(world, t, d, c)
	if legs.is_empty():
		return {}
	var fuel_l: float = 0.0
	var fuel_paise: int = 0
	var tolls: int = 0
	var drive_s: float = 0.0
	var km: float = 0.0
	var empty_km: float = 0.0
	var fm: float = driver_fuel_mul(d) if d != null else 1.0
	var tm: float = driver_time_mul(d) if d != null else 1.0
	for l: Dictionary in legs:
		var lf: float = float(l["fuel_l"]) * fm
		fuel_l += lf
		fuel_paise += int(roundf(lf * float(fuel_price(world, StringName(l["region"]), StringName(l["from"])))))
		tolls += int(l["tolls_paise"])
		drive_s += float(l["drive_s"]) * tm * (1.0 + 0.15 * (0.6 - d.ghat) if d != null and bool(l["ghat"]) else 1.0)
		km += float(l["km"])
		if StringName(l["kind"]) != FleetTrip.LEG_LOADED:
			empty_km += float(l["km"])
	var pol: Dictionary = BusinessRules.hours_policy(world)
	var duty_h: float = float(pol["daily_h"])
	var drive_h: float = drive_s / 3600.0
	# The first rest comes when the driver's daily hours or fatigue run out
	# (from the state they start in, after off-duty recovery); then every duty_h.
	var first_h: float = duty_h
	if d != null:
		var duty: Vector2 = duty_state(world, d)
		first_h = maxf(minf(duty_h - duty.x, (float(cfg()["fatigue_rest_below"]) - duty.y) / float(BusinessData.shared().drivers()["fatigue_per_drive_h"])), 0.0)
	var rests: int = 0 if drive_h <= first_h else 1 + int(floorf((drive_h - first_h) / duty_h))
	var breaks: int = maxi(int(floorf(drive_h / float(pol["cont_h"]))) - rests, 0)
	var cm: Array = cfg()["checkpoint_delay_min"]
	var checks_h: float = km * float(cfg()["checkpoint_per_100_km"]) / 100.0 * (float(cm[0]) + float(cm[1])) / 120.0
	var hours: float = drive_h + float(rests) * float(cfg()["rest_h"]) + float(breaks) * float(pol["break_min"]) / 60.0 \
		+ float(_loading_s(world, c) + _unloading_s(world, c)) / 3600.0 + checks_h
	var over: int = BusinessRules.over_capacity(world)
	if over > 0:
		var mg: Dictionary = BusinessData.shared().section("management")
		hours += minf(float(mg["over_capacity_delay_h"]) * float(over), float(mg["over_capacity_delay_max_h"]))
	var days: float = maxf(ceilf(hours / 24.0), 1.0)
	var salary: int = 0
	if d != null:
		salary = int(roundf(float(d.daily_salary_paise()) * hours / 24.0)) + int(days) * BusinessRules.inr(BusinessData.shared().drivers()["bhatta_per_trip_day_inr"])
	var vclass: StringName = truck_class(t)
	var wear: int = int(roundf(km * float((cfg()["wear_inr_per_km"] as Dictionary).get(String(vclass), 3.0)) * 100.0))
	for l3: Dictionary in legs:
		wear += upkeep_paise(t, d, float(l3["km"]), _workshop_tier_at(world, StringName(l3["from"])))
	var revenue: int = fleet_reward(world, c)
	if c.toll_reimbursed:
		for l2: Dictionary in legs:
			if StringName(l2["kind"]) == FleetTrip.LEG_LOADED:
				revenue += int(l2["tolls_paise"])
	var cost: int = fuel_paise + tolls + salary + wear
	# Contribution: revenue less the costs the trip itself causes (salary is
	# paid whether the truck moves or not; the trip-day bhatta is not).
	var bhatta: int = 0 if d == null else int(days) * BusinessRules.inr(BusinessData.shared().drivers()["bhatta_per_trip_day_inr"])
	var contribution: int = revenue - fuel_paise - tolls - wear - bhatta
	return {"legs": legs, "revenue": revenue, "contribution": contribution, "fuel_l": snappedf(fuel_l, 0.1), "fuel": fuel_paise, "tolls": tolls, "salary": salary,
		"wear": wear, "cost": cost, "profit": revenue - cost, "hours": snappedf(hours, 0.1), "drive_h": snappedf(drive_h, 0.1),
		"km": snappedf(km, 0.1), "empty_km": snappedf(empty_km, 0.1), "on_time": hours <= c.deadline_h, "key_account": is_key_account(world, c)}


static func _workshop_tier_at(world: SimWorld, place: StringName) -> int:
	for id: StringName in world.business.depots.ids():
		if StringName(world.business.depots.get_depot(id)["place"]) == place:
			return int(DepotRules.module_value(world, id, &"workshop"))
	return 0


## Company invoice: contract rate, registered rate and key-account premium.
static func fleet_reward(world: SimWorld, c: Contract) -> int:
	var mul: float = float(BusinessData.shared().company()["contract_rate_mul"])
	if world.business.registered:
		mul *= float(BusinessData.shared().company()["registered_rate_mul"])
	if is_key_account(world, c):
		mul *= float(BusinessData.shared().section("key_accounts")["rate_mul"])
	return int(roundf(float(c.reward) * mul / 100.0)) * 100


static func is_key_account(world: SimWorld, c: Contract) -> bool:
	return RpgRules.has_flag(world.profile, "unlock_key_accounts") \
		and world.profile.customer_rel(c.customer()) >= float(BusinessData.shared().section("key_accounts")["min_customer_rep"])


## Problems dispatching `c` with truck + driver ({} = OK).
static func dispatch_problem(world: SimWorld, c: Contract, t: FleetTruck, d: Driver) -> Dictionary:
	if t == null:
		return {"key": &"ERR_FLEET_UNKNOWN_TRUCK", "args": {}}
	if d == null:
		return {"key": &"ERR_BIZ_UNKNOWN_DRIVER", "args": {}}
	if not world.business.registered:
		return {"key": &"ERR_BIZ_NOT_REGISTERED", "args": {}}
	if d.status != Driver.IDLE:
		return {"key": &"ERR_BIZ_DRIVER_BUSY", "args": {}}
	if world.business.trip_for_truck(t.id) != null:
		return {"key": &"ERR_BIZ_TRUCK_BUSY", "args": {}}
	for other: Contract in world.contracts.active_list():
		if other.truck == t.id:
			return {"key": &"ERR_BIZ_TRUCK_PLAYER_JOB", "args": {}}
	if not t.condition.failures.is_empty():
		return {"key": &"ERR_BIZ_TRUCK_BROKEN", "args": {}}
	var tp: Dictionary = ContractRules.truck_problem(c, t)
	if not tp.is_empty():
		return tp
	var cert: StringName = required_cert(c)
	if cert != &"" and not d.certs.has(cert):
		return {"key": &"ERR_BIZ_NEEDS_CERT", "args": {"cert": {"key": "BIZ_CERT_" + String(cert).to_upper()}}}
	return {}


static func required_cert(c: Contract) -> StringName:
	match c.cargo_class:
		&"reefer":
			return &"reefer"
		&"odc":
			return &"odc"
		&"liquid":
			return &"tanker"
	return &""


## Off-duty time since the driver's last trip counts as rest: a full rest
## resets the daily and continuous driving clocks, a break the continuous
## one, and fatigue recovers at the resting rate.
static func recover_off_duty(world: SimWorld, d: Driver) -> void:
	if d.drive_day < 0:
		return
	var idle_s: int = world.clock.game_seconds - d.drive_day
	if idle_s <= 0:
		return
	var pol: Dictionary = BusinessRules.hours_policy(world)
	if idle_s >= int(float(cfg()["rest_h"]) * 3600.0):
		d.drive_today_s = 0
		d.drive_cont_s = 0
	elif idle_s >= int(pol["break_min"]) * 60:
		d.drive_cont_s = 0
	d.fatigue = maxf(d.fatigue - float(BusinessData.shared().drivers()["fatigue_rest_per_h"]) * float(idle_s) / 3600.0, 0.0)
	d.drive_day = world.clock.game_seconds


## The driver's (hours driven today, fatigue) if they set off now, after
## the off-duty recovery recover_off_duty would apply (read-only).
static func duty_state(world: SimWorld, d: Driver) -> Vector2:
	var today_s: float = float(d.drive_today_s)
	var fat: float = d.fatigue
	if d.drive_day >= 0 and world.clock.game_seconds > d.drive_day:
		var idle_s: int = world.clock.game_seconds - d.drive_day
		if idle_s >= int(float(cfg()["rest_h"]) * 3600.0):
			today_s = 0.0
		fat = maxf(fat - float(BusinessData.shared().drivers()["fatigue_rest_per_h"]) * float(idle_s) / 3600.0, 0.0)
	return Vector2(today_s / 3600.0, fat)


## Starts a trip (the contract is already removed from its board).
static func start_trip(world: SimWorld, c: Contract, t: FleetTruck, d: Driver, legs: Array[Dictionary], est: Dictionary) -> FleetTrip:
	var b: BusinessState = world.business
	var now: int = world.clock.game_seconds
	var trip: FleetTrip = FleetTrip.new()
	trip.id = world.ids.allocate(&"trip")
	trip.truck = t.id
	trip.driver = d.id
	trip.contract = c.id
	trip.legs = legs
	trip.started_at = now
	trip.clock_at = now
	trip.seed = world.rng.stream(&"fleet_events").next_int(1, 2147483646)
	trip.revenue_est = int(est.get("revenue", 0))
	trip.eta_at = now + int(float(est.get("hours", 0.0)) * 3600.0)
	trip.profit_est = int(est.get("profit", 0))
	recover_off_duty(world, d)
	c.state = Contract.ACCEPTED
	c.truck = t.id
	c.accepted_at = now
	c.deadline_at = now + int(c.deadline_h * 3600.0)
	c.reward = fleet_reward(world, c)
	b.contracts[c.id] = c
	world.economy.take_output(c.origin, c.cargo, float(c.weight_kg) / 1000.0)
	d.status = Driver.ON_TRIP
	var prev: Driver = world.business.driver_for_truck(t.id)
	if prev != null and prev != d:
		world.business.set_driver_truck(prev, &"")
	world.business.set_driver_truck(d, t.id)
	if t.location == c.origin_place:
		trip.leg = -1
		_set_wait(trip, _loading_s(world, c), &"loading", &"loaded")
	var over: int = BusinessRules.over_capacity(world)
	if over > 0:
		var mg: Dictionary = BusinessData.shared().section("management")
		trip.wait_s += int(minf(float(mg["over_capacity_delay_h"]) * float(over), float(mg["over_capacity_delay_max_h"])) * 3600.0)
		if trip.wait_kind == &"":
			trip.wait_kind = &"office"
	b.add_trip(trip)
	return trip


## A repositioning run (empty) to a place, e.g. back to the depot.
static func start_reposition(world: SimWorld, t: FleetTruck, d: Driver, to: StringName) -> FleetTrip:
	var l: Dictionary = make_leg(world, t, t.location, to, FleetTrip.LEG_REPOSITION, 0.0)
	if l.is_empty():
		return null
	var trip: FleetTrip = FleetTrip.new()
	trip.id = world.ids.allocate(&"trip")
	trip.truck = t.id
	trip.driver = d.id
	trip.legs = [l]
	recover_off_duty(world, d)
	trip.started_at = world.clock.game_seconds
	trip.clock_at = trip.started_at
	trip.seed = world.rng.stream(&"fleet_events").next_int(1, 2147483646)
	d.status = Driver.ON_TRIP
	var prev: Driver = world.business.driver_for_truck(t.id)
	if prev != null and prev != d:
		world.business.set_driver_truck(prev, &"")
	world.business.set_driver_truck(d, t.id)
	world.business.add_trip(trip)
	return trip


static func _loading_s(world: SimWorld, c: Contract) -> int:
	var h: float = ContractGenerator.loading_hours(c.cargo, c.cargo_class) * float(cfg()["loading_wait_mul"]) + c.wait_h
	var dep: StringName = world.business.depots.at_place(c.origin_place)
	if dep != &"":
		h *= DepotRules.module_value(world, dep, &"loading")
	return int(h * 3600.0)


static func _unloading_s(world: SimWorld, c: Contract) -> int:
	var h: float = ContractGenerator.loading_hours(c.cargo, c.cargo_class) * float(cfg()["loading_wait_mul"])
	var dep: StringName = world.business.depots.at_place(c.dest_place)
	if dep != &"":
		h *= DepotRules.module_value(world, dep, &"loading")
	return int(h * 3600.0)


static func _set_wait(trip: FleetTrip, seconds: int, kind: StringName, after: StringName) -> void:
	trip.wait_s = maxi(seconds, 0)
	trip.wait_kind = kind
	trip.after_wait = after


# --- the hourly step -------------------------------------------------------------

## Read-only context shared by all trips of one step.
static func context(world: SimWorld) -> Dictionary:
	var c: Dictionary = cfg()
	var pol: Dictionary = BusinessRules.hours_policy(world)
	var rain: Dictionary = {}
	for r: StringName in [&"konkan", &"desh", &"marathwada", &"vidarbha", &"gujarat", &"southern"]:
		rain[r] = world.weather.rain_intensity(r) > 0.0
	var diesel: Dictionary = {}
	for r2: StringName in rain.keys():
		diesel[r2] = world.economy.diesel_paise(r2)
	var fuel_disc: Dictionary = {}
	var loading: Dictionary = {}
	var workshop: Dictionary = {}
	for id: StringName in world.business.depots.ids():
		var place: StringName = StringName(world.business.depots.get_depot(id)["place"])
		fuel_disc[place] = DepotRules.module_value(world, id, &"fuel")
		workshop[place] = int(DepotRules.module_value(world, id, &"workshop"))
		loading[place] = DepotRules.module_value(world, id, &"loading")
	var service: Dictionary = {}
	for comp: Dictionary in TruckCatalog.shared().components():
		service[StringName(comp["id"])] = float(comp.get("service_km", 0.0))
	return {"now": world.clock.game_seconds, "cfg": c, "pol": pol, "rain": rain, "diesel": diesel, "fuel_disc": fuel_disc,
		"workshop": workshop, "loading": loading, "service": service, "deductible": BusinessRules.deductible_share(world),
		"tank": {}, "fatigue_per_h": float(BusinessData.shared().drivers()["fatigue_per_drive_h"]),
		"rest_per_h": float(BusinessData.shared().drivers()["fatigue_rest_per_h"]), "xp_per_km": float(BusinessData.shared().drivers()["xp_per_km"])}


## Advances every active trip to now, applies outcomes, then dispatches
## idle trucks if the company runs dispatch rules.
static func hourly(world: SimWorld) -> Array[SimEvent]:
	var b: BusinessState = world.business
	var out: Array[SimEvent] = []
	if b.trips.is_empty() and not b.auto_dispatch:
		return out
	var ids: Array[StringName] = b.trip_ids()
	var ctx: Dictionary = context(world)
	var jobs: Array = []
	var cat: TruckCatalog = TruckCatalog.shared()
	for id: StringName in ids:
		var trip: FleetTrip = b.trips[id]
		var t: FleetTruck = world.fleet.truck(trip.truck)
		var d: Driver = b.driver(trip.driver)
		if t == null or d == null:
			continue
		(ctx["tank"] as Dictionary)[t.id] = t.tank_l(cat)
		jobs.append([trip, t, d, b.contracts.get(trip.contract)])
	var results: Array = run_batch(jobs, ctx)
	last_trip_count = jobs.size()
	for i: int in jobs.size():
		out.append_array(_apply(world, jobs[i], results[i]))
		var t2: FleetTruck = jobs[i][1]
		t2.fuel_l = snappedf(t2.fuel_l, 0.001)
	if b.auto_dispatch:
		out.append_array(auto_dispatch(world))
	b.quantize()
	return out


## Runs advance() for every job; on the WorkerThreadPool when there are
## enough trips. Returns the per-job outputs in job order.
static func run_batch(jobs: Array, ctx: Dictionary) -> Array:
	var results: Array = []
	results.resize(jobs.size())
	if use_threads and jobs.size() >= THREAD_MIN_TRIPS:
		_batch = jobs
		_batch_ctx = ctx
		_batch_out = results
		var gid: int = WorkerThreadPool.add_group_task(_run_one, jobs.size(), -1, true)
		WorkerThreadPool.wait_for_group_task_completion(gid)
		_batch = []
		_batch_ctx = {}
		_batch_out = []
	else:
		for i: int in jobs.size():
			var j: Array = jobs[i]
			results[i] = advance(j[0], j[1], j[2], j[3], ctx)
	return results


static func _run_one(i: int) -> void:
	var j: Array = _batch[i]
	_batch_out[i] = advance(j[0], j[1], j[2], j[3], _batch_ctx)


## Simulates one trip from trip.clock_at to ctx.now. Touches only the trip,
## its truck, driver and contract. Returns {"posts": [[dr, cr, amount, memo,
## dims]], "events": [[type, payload]], "claims": int, "rep": float}.
static func advance(trip: FleetTrip, t: FleetTruck, d: Driver, c: Contract, ctx: Dictionary) -> Dictionary:
	var out: Dictionary = {"posts": [], "events": [], "claims": 0, "rep": 0.0, "morale": 0.0}
	var now: int = int(ctx["now"])
	var budget: float = float(now - trip.clock_at)
	if budget <= 0.0 or trip.done:
		return out
	var cf: Dictionary = ctx["cfg"]
	var pol: Dictionary = ctx["pol"]
	var rng: SimRng = SimRng.new(&"trip", hash([trip.seed, trip.steps]))
	trip.steps += 1
	var tclock: float = float(trip.clock_at)
	var fm: float = driver_fuel_mul(d)
	var tm: float = driver_time_mul(d)
	var guard: int = 0
	while budget > 0.5 and not trip.done and guard < 200:
		guard += 1
		if trip.wait_s > 0:
			var w: float = minf(float(trip.wait_s), budget)
			trip.wait_s -= int(ceilf(w))
			budget -= w
			tclock += w
			if trip.wait_kind == &"rest" or trip.wait_kind == &"break" or trip.wait_kind == &"loading" or trip.wait_kind == &"unloading":
				d.fatigue = maxf(d.fatigue - float(ctx["rest_per_h"]) * w / 3600.0, 0.0)
			if trip.wait_s <= 0:
				trip.wait_s = 0
				_end_wait(trip, d, c, int(tclock), out)
			continue
		if trip.leg < 0:
			trip.leg = 0
		if trip.leg >= trip.legs.size():
			trip.done = true
			trip.finished_at = int(tclock)
			break
		var l: Dictionary = trip.legs[trip.leg]
		var leg_total: float = float(l["drive_s"]) * tm
		if bool(l["ghat"]):
			leg_total *= 1.0 + 0.15 * (0.6 - d.ghat)
		# Hours policy: a break after the continuous limit, a night's rest after
		# the daily limit or when fatigued.
		var cont_left: float = float(pol["cont_h"]) * 3600.0 - float(d.drive_cont_s)
		var day_left: float = float(pol["daily_h"]) * 3600.0 - float(d.drive_today_s)
		if day_left <= 0.0 or d.fatigue >= float(cf["fatigue_rest_below"]):
			_set_wait(trip, int(float(cf["rest_h"]) * 3600.0), &"rest", &"rested")
			_post(out, &"food_rest", int(cf["rest_cost_inr"]) * 100, MEMO_REST, trip, d)
			trip.rest_paise += int(cf["rest_cost_inr"]) * 100
			continue
		if cont_left <= 0.0:
			_set_wait(trip, int(pol["break_min"]) * 60, &"break", &"break_done")
			_post(out, &"food_rest", int(cf["break_cost_inr"]) * 100, MEMO_REST, trip, d)
			trip.rest_paise += int(cf["break_cost_inr"]) * 100
			d.drive_cont_s = 0
			continue
		var left: float = maxf(leg_total - trip.leg_s, 0.0)
		var slice: float = minf(minf(minf(budget, left), minf(cont_left, day_left)), MAX_SLICE_S)
		slice = maxf(slice, minf(1.0, left))
		var frac: float = slice / maxf(leg_total, 1.0)
		var km: float = float(l["km"]) * frac
		var burn: float = float(l["fuel_l"]) * frac * fm * (1.0 + 0.3 * (1.0 - t.condition.get_c(&"engine")))
		t.fuel_l = maxf(t.fuel_l - burn, 0.0)
		trip.fuel_l += burn
		trip.leg_fuel_l += burn
		trip.leg_s += slice
		trip.drive_s += slice
		trip.km += km
		if StringName(l["kind"]) != FleetTrip.LEG_LOADED:
			trip.empty_km += km
		d.km += km
		d.drive_cont_s += int(slice)
		d.drive_today_s += int(slice)
		var hour: int = (int(tclock) % SimClock.SECONDS_PER_DAY) / SimClock.SECONDS_PER_HOUR
		var night: bool = hour >= 22 or hour < 6
		d.fatigue = minf(d.fatigue + float(ctx["fatigue_per_h"]) * slice / 3600.0 * (1.3 if night else 1.0), 100.0)
		trip.pend_xp += int(km * float(ctx["xp_per_km"]))
		budget -= slice
		tclock += slice
		_wear_and_events(trip, t, d, c, l, km, slice, night, rng, ctx, out, int(tclock))
		if trip.wait_s > 0:
			continue
		if trip.leg_s >= leg_total - 0.5:
			_end_leg(trip, t, d, c, l, ctx, out, int(tclock))
	trip.clock_at = now
	return out


static func _post(out: Dictionary, account: StringName, amount: int, memo: StringName, trip: FleetTrip, d: Driver, credit: StringName = &"cash") -> void:
	if amount <= 0:
		return
	var dims: Dictionary = {"truck": trip.truck, "driver": trip.driver}
	if d.depot != &"":
		dims["depot"] = d.depot
	(out["posts"] as Array).append([account, credit, amount, memo, dims, trip.id])


## Running upkeep for `km` driven (Stage 6, A1): class rate × driver care ×
## the depot workshop discount at the leg's start (tier 0-3).
static func upkeep_paise(t: FleetTruck, d: Driver, km: float, workshop_tier: int = 0) -> int:
	var c: Dictionary = cfg()
	var rate: float = float((c["upkeep_inr_per_km"] as Dictionary).get(String(truck_class(t)), 3.0))
	var care: float = d.care if d != null else 0.5
	rate *= 1.0 + float(c["upkeep_care_slope"]) * (0.5 - care)
	rate *= 1.0 - float(c["upkeep_workshop_disc_per_tier"]) * float(clampi(workshop_tier, 0, 3))
	return int(roundf(km * rate * 100.0))


## Contract vehicle class of a fleet truck (its built spec).
static func truck_class(t: FleetTruck) -> StringName:
	var spec: TruckSpec = t.build_spec(TruckCatalog.shared())
	return ContractPricing.class_of_spec(spec, spec.is_tractor())


## Pays for the diesel burned on the finished leg and tops the tank up.
static func _pay_fuel(trip: FleetTrip, t: FleetTruck, d: Driver, l: Dictionary, ctx: Dictionary, out: Dictionary) -> void:
	var region: StringName = StringName(l["region"])
	var price: float = float((ctx["diesel"] as Dictionary).get(region, RoadRoute.DIESEL_PAISE_PER_LITRE))
	price *= 1.0 - float((ctx["fuel_disc"] as Dictionary).get(StringName(l["from"]), 0.0))
	var cost: int = int(roundf(trip.leg_fuel_l * price))
	trip.leg_fuel_l = 0.0
	t.fuel_l = float((ctx["tank"] as Dictionary).get(t.id, t.fuel_l))
	trip.fuel_paise += cost
	_post(out, &"fuel", cost, MEMO_FUEL, trip, d)


static func _wear_and_events(trip: FleetTrip, t: FleetTruck, d: Driver, c: Contract, l: Dictionary, km: float, slice: float,
		night: bool, rng: SimRng, ctx: Dictionary, out: Dictionary, at: int) -> void:
	var cf: Dictionary = ctx["cfg"]
	var cat: TruckCatalog = TruckCatalog.shared()
	var loaded: bool = StringName(l["kind"]) == FleetTrip.LEG_LOADED
	var wi: VehicleCondition.WearInput = VehicleCondition.WearInput.new()
	wi.km = km
	wi.engine_load_hours = slice / 3600.0 * (0.45 + 0.35 * minf(float(l["load_frac"]), 1.0))
	wi.overload_ratio = float(l["overload"])
	var fails: Array[StringName] = t.condition.apply(wi, rng, ctx["service"])
	var rtm: float = d.trait_effect("roadside_time_mul")
	for mode: StringName in fails:
		if mode == &"puncture":
			var dl: Array = cf["puncture_delay_h"]
			_set_wait(trip, int(lerpf(float(dl[0]), float(dl[1]), rng.next_float()) * 3600.0 * rtm), &"puncture", &"repaired")
			t.condition.failures.erase(&"tyres")
			var pc: int = int(cf["puncture_cost_inr"]) * 100
			trip.repairs_paise += pc
			_post(out, &"maintenance", pc, MEMO_REPAIR, trip, d)
			trip.add_incident(&"puncture", at)
			(out["events"] as Array).append([&"fleet_puncture", {"trip": String(trip.id), "truck": String(t.id)}])
		else:
			var comp: StringName = &""
			for k: StringName in t.condition.failures.keys():
				if t.condition.failures[k] == mode:
					comp = k
			var bl: Array = cf["breakdown_delay_h"]
			_set_wait(trip, int(lerpf(float(bl[0]), float(bl[1]), rng.next_float()) * 3600.0 * rtm), &"breakdown", &"repaired")
			var q: int = FleetPricing.component_quote(cat, t.model, comp, int(cf["outside_workshop_tier"]), t.condition.get_c(comp), false)
			var cost: int = int(roundf(float(q) * float(cf["roadside_cost_mul"])))
			if comp != &"":
				t.condition.failures.erase(comp)
				t.condition.condition[comp] = maxf(t.condition.get_c(comp), 0.5)
			trip.repairs_paise += cost
			_post(out, &"maintenance", cost, MEMO_REPAIR, trip, d)
			trip.add_incident(&"breakdown", at, {"component": String(comp)})
			(out["events"] as Array).append([&"fleet_breakdown", {"trip": String(trip.id), "truck": String(t.id), "component": String(comp)}])
	# Accident risk (per km): driver skill, fatigue, rain, ghat, night, policy, traits.
	var region: StringName = StringName(l["region"])
	var rate: float = float(cf["accident_per_100k_km"]) / 100000.0
	rate *= maxf(1.0 + float(cf["accident_skill_slope"]) * (0.5 - d.driving), 0.2)
	if d.fatigue >= 70.0:
		rate *= float(cf["accident_fatigue_mul"])
	if bool((ctx["rain"] as Dictionary).get(region, false)):
		rate *= float(cf["accident_rain_mul"])
		trip.rain = true
	if bool(l["ghat"]):
		rate *= float(cf["accident_ghat_mul"]) * maxf(1.4 - d.ghat, 0.5)
	if night:
		rate *= float(cf["accident_night_mul"]) * d.trait_effect("night_accident_mul")
	rate *= float((ctx["pol"] as Dictionary)["risk_mul"]) * d.trait_effect("accident_mul")
	if rng.next_float() < rate * km:
		_accident(trip, t, d, c, loaded, rng, ctx, out, at)
	# Checkpoints (RTO / weighbridge / police): short delays.
	if trip.wait_s <= 0 and rng.next_float() < float(cf["checkpoint_per_100_km"]) / 100.0 * km:
		var cm: Array = cf["checkpoint_delay_min"]
		var mins: float = lerpf(float(cm[0]), float(cm[1]), rng.next_float()) * d.trait_effect("delay_mul") * (1.6 - d.reliability)
		_set_wait(trip, int(mins * 60.0), &"checkpoint", &"")
		trip.add_incident(&"checkpoint", at, {"minutes": int(mins)})


static func _accident(trip: FleetTrip, t: FleetTruck, d: Driver, c: Contract, loaded: bool, rng: SimRng, ctx: Dictionary, out: Dictionary, at: int) -> void:
	var cf: Dictionary = ctx["cfg"]
	var cat: TruckCatalog = TruckCatalog.shared()
	var dmg: Array = cf["accident_damage"]
	var sev: float = lerpf(float(dmg[0]), float(dmg[1]), rng.next_float())
	var cost: int = 0
	for comp_v: Variant in cf["accident_components"]:
		var comp: StringName = StringName(comp_v)
		var before: float = t.condition.get_c(comp)
		var after: float = maxf(before - sev, 0.05)
		cost += FleetPricing.component_quote(cat, t.model, comp, int(cf["outside_workshop_tier"]), after, false)
		# Repaired at a roadside garage back to (nearly) the previous state.
		t.condition.condition[comp] = maxf(before - sev * 0.2, 0.05)
	var dl: Array = cf["accident_delay_h"]
	_set_wait(trip, int(lerpf(float(dl[0]), float(dl[1]), rng.next_float()) * 3600.0), &"accident", &"repaired")
	if loaded:
		var cd: Array = cf["accident_cargo_damage"]
		trip.damage = minf(trip.damage + lerpf(float(cd[0]), float(cd[1]), rng.next_float()) * (1.5 - d.care), 1.0)
	trip.repairs_paise += cost
	_post(out, &"maintenance", cost, MEMO_REPAIR, trip, d)
	var ded: float = float(ctx["deductible"])
	if ded < 1.0:
		var covered: int = int(roundf(float(cost) * (1.0 - ded)))
		if covered > 0:
			_post(out, &"cash", covered, MEMO_CLAIM, trip, d, &"insurance_claims")
			out["claims"] = int(out["claims"]) + 1
	d.accidents += 1
	out["rep"] = float(out["rep"]) + float(cf["rep_accident"])
	out["morale"] = float(out["morale"]) - 6.0
	trip.add_incident(&"accident", at, {"cost": cost})
	(out["events"] as Array).append([&"fleet_accident", {"trip": String(trip.id), "truck": String(t.id), "driver": String(d.id), "cost": cost}])


static func _end_leg(trip: FleetTrip, t: FleetTruck, d: Driver, c: Contract, l: Dictionary, ctx: Dictionary, out: Dictionary, at: int) -> void:
	_pay_fuel(trip, t, d, l, ctx, out)
	var upkeep: int = upkeep_paise(t, d, float(l["km"]), int((ctx["workshop"] as Dictionary).get(StringName(l["from"]), 0)))
	trip.repairs_paise += upkeep
	_post(out, &"maintenance", upkeep, MEMO_UPKEEP, trip, d)
	var toll: int = int(l["tolls_paise"])
	if toll > 0:
		trip.tolls_paise += toll
		_post(out, &"tolls", toll, MEMO_TOLL, trip, d)
	var to: StringName = StringName(l["to"])
	t.location = to
	trip.leg_s = 0.0
	trip.leg += 1
	var kind: StringName = StringName(l["kind"])
	if kind == FleetTrip.LEG_EMPTY and c != null:
		var h: float = ContractGenerator.loading_hours(c.cargo, c.cargo_class) * float((ctx["cfg"] as Dictionary)["loading_wait_mul"]) + c.wait_h
		h *= float((ctx["loading"] as Dictionary).get(to, 1.0))
		_set_wait(trip, int(h * 3600.0), &"loading", &"loaded")
	elif kind == FleetTrip.LEG_LOADED and c != null:
		if to == c.dest_place:
			var h2: float = ContractGenerator.loading_hours(c.cargo, c.cargo_class) * float((ctx["loading"] as Dictionary).get(to, 1.0))
			_set_wait(trip, int(h2 * 3600.0), &"unloading", &"deliver")
		else:
			_set_wait(trip, DROP_WAIT_S, &"drop", &"drop")
	elif trip.leg >= trip.legs.size():
		trip.done = true
		trip.finished_at = at


static func _end_wait(trip: FleetTrip, d: Driver, c: Contract, at: int, _out: Dictionary) -> void:
	match trip.after_wait:
		&"loaded":
			if c != null:
				c.state = Contract.IN_TRANSIT
				c.picked_at = at
				c.loaded_kg = c.weight_kg
		&"drop":
			if c != null and trip.leg > 0:
				var place: StringName = StringName(trip.legs[trip.leg - 1]["to"])
				if not c.drops_done.has(place):
					c.drops_done.append(place)
		&"deliver":
			trip.delivered_at = at
			if trip.leg >= trip.legs.size():
				trip.done = true
				trip.finished_at = at
		&"rested":
			d.drive_today_s = 0
			d.drive_cont_s = 0
		&"break_done":
			d.drive_cont_s = 0
	trip.wait_kind = &""
	trip.after_wait = &""


# --- applying outcomes (calling thread) ------------------------------------------

static func _apply(world: SimWorld, job: Array, res: Dictionary) -> Array[SimEvent]:
	var trip: FleetTrip = job[0]
	var d: Driver = job[2]
	var b: BusinessState = world.business
	var now: int = world.clock.game_seconds
	var out: Array[SimEvent] = []
	for p: Array in res.get("posts", []):
		world.ledger.post(p[0], p[1], int(p[2]), p[5], now, p[3], p[4])
	for e: Array in res.get("events", []):
		out.append(SimEvent.new(e[0], now, e[1]))
		if StringName(e[0]) == &"fleet_accident":
			b.add_kpi("accidents", 1.0)
			b.add_alert(&"fleet_accident", now, e[1])
		elif StringName(e[0]) == &"fleet_breakdown":
			b.add_kpi("breakdowns", 1.0)
		elif StringName(e[0]) == &"fleet_puncture":
			b.add_kpi("punctures", 1.0)
	for _i: int in int(res.get("claims", 0)):
		b.claims_days.append(world.clock.day())
	if float(res.get("rep", 0.0)) != 0.0:
		BusinessRules.adjust_rep(world, float(res["rep"]))
	if float(res.get("morale", 0.0)) != 0.0:
		BusinessRules.adjust_morale(d, float(res["morale"]))
	if trip.pend_xp > 0:
		out.append_array(BusinessRules.add_driver_xp(world, d, trip.pend_xp))
		trip.pend_xp = 0
	if trip.delivered_at >= 0 and not trip.settled:
		out.append_array(_deliver(world, trip, d))
	if trip.done:
		out.append_array(finish(world, trip))
	return out


## Settles the delivery: payment (lateness, damage), freight income with
## truck/driver/customer/depot dimensions, reputation, driver XP and morale.
static func _deliver(world: SimWorld, trip: FleetTrip, d: Driver) -> Array[SimEvent]:
	var b: BusinessState = world.business
	trip.settled = true
	var c: Contract = b.contracts.get(trip.contract)
	if c == null:
		return []
	var cd: CareerData = CareerData.shared()
	var s: Dictionary = cd.contracts["scoring"]
	var rng: SimRng = SimRng.new(&"trip", hash([trip.seed, -1]))
	var u: float = rng.next_float()
	var damage: float = clampf(trip.damage + float(ContractAutopilot.DAMAGE_BASE.get(c.cargo_class, 0.01)) * u * u * (1.5 - d.care), 0.0, 1.0)
	var at: int = trip.delivered_at
	var late_h: float = maxf(float(at - c.deadline_at) / 3600.0, 0.0)
	var left_h: float = maxf(float(c.deadline_at - at) / 3600.0, 0.0)
	var early: float = 0.0
	if late_h <= 0.0 and c.deadline_h > 0.0:
		early = float(s["early_bonus_max"]) * clampf(left_h / (c.deadline_h * 0.25), 0.0, 1.0)
	var late: float = minf(late_h * float(s["late_penalty_per_h"]), float(s["late_penalty_cap"]))
	var damage_cut: float = damage * (1.0 - float(s["insurance_cover"])) if c.insured else damage
	var pay: int = int(roundf(float(c.reward) * (1.0 + early - late) * (1.0 - damage_cut) / 100.0)) * 100
	if c.toll_reimbursed:
		for l: Dictionary in trip.legs:
			if StringName(l["kind"]) == FleetTrip.LEG_LOADED:
				pay += int(l["tolls_paise"])
	pay = maxi(pay, 0)
	var now: int = world.clock.game_seconds
	var dims: Dictionary = {"customer": c.customer(), "truck": trip.truck, "driver": trip.driver}
	if d.depot != &"":
		dims["depot"] = d.depot
	if pay > 0:
		world.ledger.post(&"cash", &"freight_income", pay, c.id, now, MEMO_FREIGHT, dims)
	world.economy.add_input(c.dest, c.cargo, float(c.weight_kg) / 1000.0)
	var on_time: bool = late_h <= 0.0
	var cf: Dictionary = cfg()
	BusinessRules.adjust_rep(world, float(cf["rep_on_time"]) if on_time else float(cf["rep_late"]))
	var md: Dictionary = BusinessData.shared().drivers()["morale_daily"]
	BusinessRules.adjust_morale(d, float(md["trip_success"]) if on_time else float(md["trip_late"]))
	d.trips += 1
	var ev: Array[SimEvent] = BusinessRules.add_driver_xp(world, d, int(BusinessData.shared().drivers()["xp_per_delivery"]))
	c.state = Contract.COMPLETED
	c.delivered_at = at
	c.result = {"payment": pay, "late_h": snappedf(late_h, 0.01), "damage": snappedf(damage, 0.0001), "on_time": on_time}
	trip.payment_paise = pay
	trip.on_time = on_time
	b.add_kpi("trips", 1.0)
	b.add_kpi("on_time" if on_time else "late", 1.0)
	b.add_kpi("revenue", float(pay))
	b.contracts.erase(c.id)
	ev.append(SimEvent.new(&"fleet_delivered", now, {"trip": String(trip.id), "contract": String(c.id), "truck": String(trip.truck),
		"driver": String(trip.driver), "payment": pay, "on_time": on_time, "damage": snappedf(damage, 0.0001), "cargo": String(c.cargo),
		"dest": String(c.dest_place)}))
	return ev


## Ends a trip: driver idle at the truck's place, KPI totals, history, and
## a service if the truck is due (at the depot's own workshop if it has one).
static func finish(world: SimWorld, trip: FleetTrip) -> Array[SimEvent]:
	var b: BusinessState = world.business
	var now: int = world.clock.game_seconds
	var d: Driver = b.driver(trip.driver)
	var t: FleetTruck = world.fleet.truck(trip.truck)
	var out: Array[SimEvent] = []
	if d != null:
		d.status = Driver.IDLE
		d.drive_day = now   # off duty from now (see recover_off_duty)
		if t != null:
			d.place = t.location
	b.add_kpi("km", trip.km)
	b.add_kpi("empty_km", trip.empty_km)
	b.add_kpi("drive_h", trip.drive_s / 3600.0)
	b.add_kpi("trip_hours", float(maxi(trip.finished_at, trip.started_at) - trip.started_at) / 3600.0)
	b.add_kpi("fuel_l", trip.fuel_l)
	b.add_history({"trip": String(trip.id), "truck": String(trip.truck), "driver": String(trip.driver), "contract": String(trip.contract),
		"from": String(trip.legs[0]["from"]) if not trip.legs.is_empty() else "", "to": String(trip.legs[trip.legs.size() - 1]["to"]) if not trip.legs.is_empty() else "",
		"started": trip.started_at, "finished": trip.finished_at, "km": snappedf(trip.km, 0.1), "empty_km": snappedf(trip.empty_km, 0.1),
		"fuel_l": snappedf(trip.fuel_l, 0.1), "fuel": trip.fuel_paise, "tolls": trip.tolls_paise, "repairs": trip.repairs_paise,
		"rest": trip.rest_paise, "payment": trip.payment_paise, "on_time": trip.on_time, "incidents": trip.incidents.size()},
		int(cfg()["history_limit"]))
	b.remove_trip(trip.id)
	if t != null:
		out.append_array(service_if_due(world, t, d))
	out.append(SimEvent.new(&"fleet_trip_finished", now, {"trip": String(trip.id), "truck": String(trip.truck), "driver": String(trip.driver)}))
	return out


## The truck leaves the fleet (sold or repossessed) mid-trip: the trip
## ends where it is, the load is failed back to the shipper (no payment),
## and the driver is released, unassigned and idle.
static func abort_for_truck(world: SimWorld, truck_id: StringName) -> Array[SimEvent]:
	var b: BusinessState = world.business
	var out: Array[SimEvent] = []
	var d0: Driver = b.driver_for_truck(truck_id)
	if d0 != null:
		b.set_driver_truck(d0, &"")
	var trip: FleetTrip = b.trip_for_truck(truck_id)
	if trip == null:
		return out
	var d: Driver = b.driver(trip.driver)
	if d != null:
		d.status = Driver.IDLE
		b.set_driver_truck(d, &"")
	var c: Contract = b.contracts.get(trip.contract)
	if c != null:
		c.state = Contract.FAILED
		b.contracts.erase(c.id)
	trip.finished_at = world.clock.game_seconds
	b.remove_trip(trip.id)
	out.append(SimEvent.new(&"fleet_trip_aborted", world.clock.game_seconds, {"trip": String(trip.id), "truck": String(truck_id)}))
	return out


## Company maintenance policy: service when any component is below the
## threshold or overdue. Own depot workshop: parts share only (staff are on
## the depot payroll); otherwise an outside workshop at full price.
static func service_if_due(world: SimWorld, t: FleetTruck, d: Driver) -> Array[SimEvent]:
	var cat: TruckCatalog = TruckCatalog.shared()
	var low: Array[StringName] = []
	var overdue: bool = false
	for c: StringName in VehicleCondition.COMPONENTS:
		if t.condition.get_c(c) < world.business.service_below:
			low.append(c)
		var interval: float = float(cat.component(c).get("service_km", 0.0))
		if interval > 0.0 and float(t.condition.km_since_service.get(c, 0.0)) > interval:
			overdue = true
	if low.is_empty() and not overdue:
		return []
	var dep: StringName = world.business.depots.at_place(t.location)
	var tier: int = int(cfg()["outside_workshop_tier"])
	var share: float = 1.0
	if dep != &"" and DepotRules.module_value(world, dep, &"workshop") >= 1.0:
		tier = int(DepotRules.module_value(world, dep, &"workshop"))
		share = float(DepotRules.rules()["service_parts_share"])
	var cost: int = FleetPricing.full_service_quote(cat, tier)
	var q: float = float(cat.workshop_tier(tier).get("parts_quality", 0.9))
	for comp: Dictionary in cat.components():
		if float(comp.get("service_km", 0.0)) > 0.0:
			var c2: StringName = StringName(comp["id"])
			var before: float = t.condition.get_c(c2)
			t.condition.condition[c2] = clampf(maxf(before, lerpf(before, 1.0, 0.1) * q), 0.0, 1.0)
			t.condition.km_since_service[c2] = 0.0
	for c3: StringName in low:
		cost += FleetPricing.component_quote(cat, t.model, c3, tier, t.condition.get_c(c3), false)
		t.condition.condition[c3] = maxf(t.condition.get_c(c3), q)
	cost = int(roundf(float(cost) * share))
	var dims: Dictionary = {"truck": t.id}
	if d != null:
		dims["driver"] = d.id
	if dep != &"":
		dims["depot"] = dep
	if cost > 0:
		world.ledger.post(&"maintenance", &"cash", cost, t.id, world.clock.game_seconds, MEMO_SERVICE, dims)
	t.condition.history.append({"km": t.condition.odometer_km, "event": "fleet_service", "component": "", "before": 0.0, "after": 0.0})
	return [SimEvent.new(&"fleet_truck_serviced", world.clock.game_seconds, {"truck": String(t.id), "cost": cost, "tier": tier})]


# --- dispatch rules --------------------------------------------------------------

## Rule-based dispatch (Fleet Management): every idle truck with an idle
## driver takes the most profitable feasible offer at its town within
## auto_dispatch_max_km; with nothing there, an empty truck away from its
## depot heads home.
static func auto_dispatch(world: SimWorld) -> Array[SimEvent]:
	var b: BusinessState = world.business
	var out: Array[SimEvent] = []
	if not b.registered or world.profile.rank(&"fleet_management") <= 0:
		return out
	var max_km: int = int(cfg()["auto_dispatch_max_km"]) + int(cfg()["auto_dispatch_km_per_rank"]) * (world.profile.rank(&"fleet_management") - 1)
	for did: StringName in b.driver_ids():
		var d: Driver = b.drivers[did]
		if d.status != Driver.IDLE or d.truck == &"":
			continue
		var t: FleetTruck = world.fleet.truck(d.truck)
		if t == null or b.trip_for_truck(t.id) != null or t.id == world.fleet.active_truck and _player_busy(world, t.id):
			continue
		var place: StringName = t.location
		var best: Contract = null
		var best_est: Dictionary = {}
		var best_score: float = 0.0
		var pool: Array[Contract] = []
		for p: StringName in nearby_boards(place):
			world.contracts.refresh_board(world, p)
			pool.append_array(world.contracts.offers(p))
		for c: Contract in pool:
			if c.expires_at <= world.clock.game_seconds or c.econ_km > max_km or not dispatch_problem(world, c, t, d).is_empty():
				continue
			var e: Dictionary = estimate(world, t, d, c)
			if e.is_empty() or float(e["hours"]) * float(cfg()["dispatch_eta_margin"]) > c.deadline_h or int(e["contribution"]) <= 0:
				continue
			var score: float = float(e["contribution"]) / maxf(float(e["hours"]), 1.0)
			if score > best_score:
				best_score = score
				best = c
				best_est = e
		if best != null:
			world.contracts.remove_offer(best.id)
			var trip: FleetTrip = start_trip(world, best, t, d, best_est["legs"], best_est)
			out.append(SimEvent.new(&"fleet_dispatched", world.clock.game_seconds, {"trip": String(trip.id), "contract": String(best.id),
				"truck": String(t.id), "driver": String(d.id), "auto": true}))
		else:
			var home: StringName = home_place(world, d)
			var to: StringName = home if home != place else &""
			if to == &"" and d.drive_day >= 0 and world.clock.game_seconds - d.drive_day >= int(float(cfg()["reposition_after_h"]) * 3600.0):
				to = reposition_target(world, t, d, place)
			if to != &"":
				var r: FleetTrip = start_reposition(world, t, d, to)
				if r != null:
					out.append(SimEvent.new(&"fleet_dispatched", world.clock.game_seconds, {"trip": String(r.id), "contract": "",
						"truck": String(t.id), "driver": String(d.id), "auto": true}))
	return out


## The board town within reposition_max_km (reposition_far_km once idle
## for reposition_far_after_h) where this truck + driver could
## take the most offers (ties: nearer, then id), or &"" when none beats
## `place` by reposition_min_gain.
static func reposition_target(world: SimWorld, t: FleetTruck, d: Driver, place: StringName) -> StringName:
	var lim: int = int(cfg()["reposition_max_km"])
	if d.drive_day >= 0 and world.clock.game_seconds - d.drive_day >= int(float(cfg()["reposition_far_after_h"]) * 3600.0):
		lim = int(cfg()["reposition_far_km"])
	var here: int = _fitting_offers(world, t, d, place)
	var best: StringName = &""
	var best_n: int = here + int(cfg()["reposition_min_gain"]) - 1
	var best_km: int = 0
	for p: StringName in BusinessRules.board_places():
		if p == place:
			continue
		var km: int = ContractRoutes.econ_km(place, p)
		if km <= 0 or km > lim:
			continue
		var n: int = _fitting_offers(world, t, d, p)
		if n > best_n or n == best_n and best != &"" and km < best_km:
			best = p
			best_n = n
			best_km = km
	return best


## Offers at `place` the dispatch rules would take with this truck + driver
## if the truck stood there (on time with the margin, positive contribution).
static func _fitting_offers(world: SimWorld, t: FleetTruck, d: Driver, place: StringName) -> int:
	world.contracts.refresh_board(world, place)
	var here: StringName = t.location
	t.location = place   # evaluated as if there; restored below (pure query)
	var n: int = 0
	for c: Contract in world.contracts.offers(place):
		if c.expires_at <= world.clock.game_seconds or not dispatch_problem(world, c, t, d).is_empty():
			continue
		var e: Dictionary = estimate(world, t, d, c)
		if not e.is_empty() and float(e["hours"]) * float(cfg()["dispatch_eta_margin"]) <= c.deadline_h and int(e["contribution"]) > 0:
			n += 1
	t.location = here
	return n


## Board towns the dispatch rules consider from `place`: the town itself
## and job-board towns within auto_dispatch_board_km, nearest first
## (cached; pure road-graph data).
static func nearby_boards(place: StringName) -> Array[StringName]:
	if _nearby.has(place):
		return _nearby[place]
	var lim: int = int(cfg()["auto_dispatch_board_km"])
	var found: Array = []
	for p: StringName in BusinessRules.board_places():
		if p == place:
			continue
		var km: int = ContractRoutes.econ_km(place, p)
		if km > 0 and km <= lim:
			found.append([km, String(p)])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
	var out: Array[StringName] = [place]
	for f: Array in found:
		out.append(StringName(f[1]))
	_nearby[place] = out
	return out


static func _player_busy(world: SimWorld, truck_id: StringName) -> bool:
	for c: Contract in world.contracts.active_list():
		if c.truck == truck_id:
			return true
	return false


# --- views -----------------------------------------------------------------------

## Where a trip is on the road graph now: {segment, s (game m along the
## segment), dir, speed_ms, moving} or {} when waiting at a place.
static func position(trip: FleetTrip) -> Dictionary:
	if trip.leg < 0 or trip.leg >= trip.legs.size() or trip.wait_s > 0:
		return {}
	var l: Dictionary = trip.legs[trip.leg]
	if trip.route_memo_leg != trip.leg:
		trip.route_memo = ContractRoutes.route(StringName(l["from"]), StringName(l["to"]), StringName(l.get("mode", "fastest")))
		trip.route_memo_leg = trip.leg
	var r: RoadRoute = trip.route_memo
	if r == null or not r.found or r.segments.is_empty():
		return {}
	var frac: float = clampf(trip.leg_s / maxf(float(l["drive_s"]), 1.0), 0.0, 1.0)
	var target: float = r.real_km * frac
	var net: RoadNetwork = RoadNetwork.shared()
	# First segment whose end reaches the target (binary search on the
	# route's running km), else the last one.
	var cum: PackedFloat64Array = r.cumulative_km(net)
	var i: int = mini(cum.bsearch(target, true), r.segments.size() - 1)
	var acc: float = cum[i - 1] if i > 0 else 0.0
	var seg: RoadSegment = net.segments[r.segments[i]]
	var f: float = clampf((target - acc) / maxf(seg.real_km, 0.001), 0.0, 1.0)
	var fwd: bool = r.directions[i] > 0
	return {"segment": seg.id, "s": seg.length * (f if fwd else 1.0 - f), "dir": r.directions[i],
		"speed_ms": r.real_km * 1000.0 / maxf(float(l["drive_s"]), 1.0) / maxf(seg.econ_scale(), 1.0), "moving": true,
		"route": r, "index": i}


## Physical promotion (stage-0 §10): the company trucks driving within
## promotion_radius_m of `focus` (game-space metres), nearest first, capped
## at promotion_max. Each entry: truck id, segment, s (arc length a->b),
## dir, speed_ms, paint (hex), and `path` = the remaining [segment, dir] pairs of
## the leg, so a promoted traffic agent follows the real route. Pure query:
## promotion is presentation only; the trip's abstract progress stays the
## truth (no income or cost depends on it).
static func promotion_candidates(world: SimWorld, focus: Vector2) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if world.business.trips.is_empty():
		return out
	var radius: float = float(cfg()["promotion_radius_m"])
	var net: RoadNetwork = RoadNetwork.shared()
	var found: Array = []
	for tid: StringName in SimSort.by_text(world.business.trips.keys()):
		var trip: FleetTrip = world.business.trips[tid]
		var pos: Dictionary = position(trip)
		if pos.is_empty():
			continue
		var seg: RoadSegment = net.segments[int(pos["segment"])]
		var d: float = seg.point_at(float(pos["s"])).distance_to(focus)
		if d <= radius:
			found.append([d, String(tid), trip, pos])
	found.sort_custom(func(x: Array, y: Array) -> bool:
		return float(x[0]) < float(y[0]) or (float(x[0]) == float(y[0]) and String(x[1]) < String(y[1])))
	# Company livery (business-economy.md: promoted trucks wear it): the
	# owner's own truck colours, so repainting your truck repaints the fleet.
	var owner: FleetTruck = world.fleet.active()
	var livery: String = owner.paint_hex(TruckCatalog.shared()) if owner != null else ""
	for f: Array in found.slice(0, int(cfg()["promotion_max"])):
		var trip2: FleetTrip = f[2]
		var pos2: Dictionary = f[3]
		var r: RoadRoute = pos2["route"]
		var path: Array = []
		for j: int in range(int(pos2["index"]) + 1, r.segments.size()):
			path.append([r.segments[j], r.directions[j]])
		var t: FleetTruck = world.fleet.truck(trip2.truck)
		var drv: Driver = world.business.driver(trip2.driver)
		var paint: String = t.paint_hex(TruckCatalog.shared()) if t != null else "c4623a"
		out.append({"truck": trip2.truck, "trip": trip2.id, "segment": int(pos2["segment"]), "s": float(pos2["s"]),
			"dir": int(pos2["dir"]), "speed_ms": float(pos2["speed_ms"]), "path": path, "paint": paint,
			"livery": livery, "model": t.model if t != null else &"", "body": t.body_id if t != null else &"",
			"driver": drv.name if drv != null else ""})
	return out
