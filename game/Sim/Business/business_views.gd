class_name BusinessViews
extends RefCounted
## View-models for the business screens (dashboard, fleet, drivers/HR,
## dispatch, depots, finance). Numbers and String IDs only; reports read the
## ledger's daily index, so they cost O(days), not O(postings).


const CERT_KEYS: Dictionary = {&"reefer": &"BIZ_CERT_REEFER", &"odc": &"BIZ_CERT_ODC", &"tanker": &"BIZ_CERT_TANKER"}
const DRIVER_STATUS_KEYS: Dictionary = {&"idle": &"BIZ_DRIVER_IDLE", &"on_trip": &"BIZ_DRIVER_ON_TRIP",
	&"training": &"BIZ_DRIVER_TRAINING", &"suspended": &"BIZ_DRIVER_SUSPENDED"}


static func bd() -> BusinessData:
	return BusinessData.shared()


static func place_key(place: StringName) -> StringName:
	return ContractViews.place_key(place)


static func model_key(model: StringName) -> StringName:
	return StringName(TruckCatalog.shared().truck_data(model).get("name_key", ""))


## Trait names repeat on every driver row; memoised per BusinessData.
static var _trait_keys: Dictionary = {}
static var _trait_src: Object = null


static func trait_key(t: StringName) -> StringName:
	var src: BusinessData = bd()
	if src != _trait_src:
		_trait_keys.clear()
		_trait_src = src
	var k: Variant = _trait_keys.get(t)
	if k == null:
		k = StringName(src.trait_def(t).get("name_key", ""))
		_trait_keys[t] = k
	return k


static func stage_key(stage: int) -> StringName:
	for s: Variant in bd().stages():
		if int((s as Dictionary)["id"]) == stage:
			return StringName((s as Dictionary)["name_key"])
	return &""


static func today(world: SimWorld) -> int:
	return world.clock.day()


## P&L for the last `days` game days (including today).
static func pl_days(world: SimWorld, days: int, dim: StringName = &"", value: StringName = &"") -> Dictionary:
	var d: int = today(world)
	return world.ledger.day_pl(d - days + 1, d, dim, value)


# --- dashboard -----------------------------------------------------------------

static func dashboard(world: SimWorld) -> Dictionary:
	var b: BusinessState = world.business
	var pl7: Dictionary = pl_days(world, 7)
	var pl30: Dictionary = pl_days(world, 30)
	var idle: int = 0
	var on_trip: int = 0
	for id: StringName in world.fleet.truck_ids():
		if b.trip_for_truck(id) != null:
			on_trip += 1
		elif b.driver_for_truck(id) != null:
			idle += 1
	var alerts: Array[Dictionary] = []
	for i: int in range(b.alerts.size() - 1, maxi(b.alerts.size() - 6, -1), -1):
		var a: Dictionary = b.alerts[i]
		alerts.append({"key": StringName("BIZ_ALERT_" + String(a["kind"]).to_upper()), "args": _alert_args(world, a["args"]), "at": int(a["at"])})
	return {"registered": b.registered, "stage": b.stage, "stage_key": stage_key(b.stage), "next_stage": next_stage(world),
		"cash": world.ledger.balance(&"cash"), "overdraft": CreditLine.drawn(world), "od_limit": world.credit.limit_paise,
		"profit_7": int(pl7["profit"]), "profit_30": int(pl30["profit"]),
		"income_7": int(pl7["income"]), "expense_7": int(pl7["expense"]), "rep": roundi(b.business_rep),
		"capacity": BusinessRules.management_capacity(world), "drivers": b.drivers.size(), "trucks": world.fleet.trucks.size(),
		"on_trip": on_trip, "idle": idle, "depots": b.depots.depots.size(), "alerts": alerts, "kpi": kpis(world),
		"cashflow": cashflow_forecast(world), "policy_key": StringName(bd().policy(b.hours_policy).get("name_key", "")),
		"auto_dispatch": b.auto_dispatch}


static func _alert_args(world: SimWorld, args: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	if args.has("name"):
		out["name"] = {"person": String(args["name"])}
	if args.has("depot"):
		out["depot"] = {"key": String(bd().depot(StringName(args["depot"])).get("name_key", ""))}
	if args.has("truck"):
		var t: FleetTruck = world.fleet.truck(StringName(args["truck"]))
		out["plate"] = t.plate if t != null else String(args["truck"])
	if args.has("cost"):
		out["amount"] = {"money": int(args["cost"])}
	if args.has("plate"):
		out["plate"] = String(args["plate"])
	# Bank notices (FinanceNotices): money and counts.
	for k: String in ["amount", "drawn", "limit", "emi", "proceeds"]:
		if args.has(k):
			out[k] = {"money": int(args[k])}
	for k2: String in ["days_left", "months", "count"]:
		if args.has(k2):
			out[k2] = int(args[k2])
	return out


## The next stage and per-criterion progress: [{key, have, need}].
static func next_stage(world: SimWorld) -> Dictionary:
	var cur: int = world.business.stage
	var vals: Dictionary = BusinessRules.criteria_values(world)
	for s: Variant in bd().stages():
		var sd: Dictionary = s
		if int(sd["id"]) != cur + 1:
			continue
		var rows: Array[Dictionary] = []
		var crit: Dictionary = sd.get("criteria", {})
		for k: String in crit:
			rows.append({"key": StringName("BIZ_CRIT_" + k.to_upper()), "have": roundi(float(vals.get(k, 0))), "need": roundi(float(crit[k]))})
		return {"stage": cur + 1, "key": StringName(sd["name_key"]), "criteria": rows}
	return {}


## KPIs (business-economy §9) over the last 30 days of the ledger and the
## lifetime trip counters.
static func kpis(world: SimWorld) -> Dictionary:
	var b: BusinessState = world.business
	var km: float = b.kpi_value("km")
	var pl: Dictionary = pl_days(world, 30)
	var fleet_rev: float = b.kpi_value("revenue")
	var trips: float = b.kpi_value("trips")
	var trip_cost: float = 0.0
	var by: Dictionary = pl["by_account"]
	for a: StringName in [&"fuel", &"tolls", &"maintenance", &"salaries", &"food_rest"]:
		trip_cost += float(by.get(a, 0))
	var truck_h: float = b.kpi_value("truck_days") * 24.0
	return {"revenue_per_km": roundi(fleet_rev / km) if km > 0.0 else 0, "cost_per_km": roundi(trip_cost / km) if km > 0.0 else 0,
		"empty_pct": roundi(b.kpi_value("empty_km") / km * 100.0) if km > 0.0 else 0,
		"on_time_pct": roundi(b.kpi_value("on_time") / trips * 100.0) if trips > 0.0 else 0,
		"utilisation_pct": roundi(clampf(b.kpi_value("trip_hours") / truck_h, 0.0, 1.0) * 100.0) if truck_h > 0.0 else 0,
		"trips": int(trips), "km": roundi(km), "accidents": int(b.kpi_value("accidents")), "breakdowns": int(b.kpi_value("breakdowns"))}


## Cash after known obligations over the next month: EMIs, salaries due,
## depot running costs (a simple forecast, no revenue assumed).
static func cashflow_forecast(world: SimWorld) -> Dictionary:
	var emi: int = 0
	for l: TruckLoan in world.fleet.loans.values():
		emi += l.emi_paise * 12 * SimClock.DAYS_PER_MONTH / FleetPricing.DAYS_PER_YEAR + l.arrears_paise
	var sal: int = 0
	for id: StringName in world.business.driver_ids():
		sal += world.business.driver(id).daily_salary_paise() * SimClock.DAYS_PER_MONTH
	var depot: int = 0
	for id2: StringName in world.business.depots.ids():
		depot += (DepotRules.daily_cost(world, id2) - DepotRules.storage_revenue_day(world, id2)) * SimClock.DAYS_PER_MONTH
	var cash: int = CreditLine.net_cash(world)
	return {"emi": emi, "salaries": sal, "depots": depot, "after": cash - emi - sal - depot,
		"days_to_month_end": SimClock.DAYS_PER_MONTH - world.clock.day() % SimClock.DAYS_PER_MONTH}


# --- fleet -----------------------------------------------------------------------

static func truck_status(world: SimWorld, t: FleetTruck) -> StringName:
	var trip: FleetTrip = world.business.trip_for_truck(t.id)
	if trip != null:
		if trip.wait_s > 0:
			return StringName("BIZ_STATUS_" + String(trip.wait_kind).to_upper())
		return &"BIZ_STATUS_DRIVING"
	if not t.condition.failures.is_empty():
		return &"BIZ_STATUS_BROKEN"
	if world.business.driver_for_truck(t.id) == null:
		return &"BIZ_STATUS_NO_DRIVER" if t.id != world.fleet.active_truck else &"BIZ_STATUS_OWNER"
	return &"BIZ_STATUS_IDLE"


static func fleet_rows(world: SimWorld) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var cat: TruckCatalog = TruckCatalog.shared()
	var day: int = today(world)
	var split: Array = VehicleCondition.weights_of(cat.components())   # once, not per truck
	var comp_ids: Array[StringName] = split[0]
	var comp_w: PackedFloat32Array = split[1]
	# Model and place names repeat across hundreds of rows: look each up once.
	var models: Dictionary = {}
	var places: Dictionary = {}
	for id: StringName in world.fleet.truck_ids():
		var t: FleetTruck = world.fleet.truck(id)
		var d: Driver = world.business.driver_for_truck(id)
		var trip: FleetTrip = world.business.trip_for_truck(id)
		var pl: Vector2i = world.ledger.day_income_expense(day - 29, day, &"truck", id)
		var progress: int = 0
		var to_key: StringName = &""
		if trip != null and not trip.legs.is_empty():
			var total: float = 0.0
			var done: float = 0.0
			for i: int in trip.legs.size():
				total += float(trip.legs[i]["drive_s"])
				if i < trip.leg:
					done += float(trip.legs[i]["drive_s"])
			done += trip.leg_s if trip.leg >= 0 else 0.0
			progress = roundi(clampf(done / maxf(total, 1.0), 0.0, 1.0) * 100.0)
			var to: StringName = StringName(trip.legs[trip.legs.size() - 1]["to"])
			if not places.has(to):
				places[to] = place_key(to)
			to_key = places[to]
		if not models.has(t.model):
			models[t.model] = model_key(t.model)
		if not places.has(t.location):
			places[t.location] = place_key(t.location)
		out.append({"id": id, "plate": t.plate, "model_key": models[t.model], "driver": d.name if d != null else "",
			"driver_id": d.id if d != null else &"", "status_key": truck_status(world, t), "location_key": places[t.location],
			"condition": roundi(t.condition.overall_weighted(comp_ids, comp_w) * 100.0), "fuel_pct": roundi(t.fuel_l / maxf(t.tank_l(cat), 1.0) * 100.0),
			"progress": progress, "to_key": to_key, "profit_30": pl.x - pl.y, "income_30": pl.x,
			"owner": id == world.fleet.active_truck, "odometer_km": roundi(t.condition.odometer_km)})
	return out


static func trip_rows(world: SimWorld) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	# The row's own trip gives the truck's status (truck_status would look the
	# trip up again); wait-kind keys repeat, so build each once.
	var wait_keys: Dictionary = {}
	for id: StringName in world.business.trip_ids():
		var trip: FleetTrip = world.business.trip(id)
		var t: FleetTruck = world.fleet.truck(trip.truck)
		var d: Driver = world.business.driver(trip.driver)
		var c: Contract = world.business.contracts.get(trip.contract)
		var status: StringName = &""
		if t != null:
			if trip.wait_s > 0:
				if not wait_keys.has(trip.wait_kind):
					wait_keys[trip.wait_kind] = StringName("BIZ_STATUS_" + String(trip.wait_kind).to_upper())
				status = wait_keys[trip.wait_kind]
			else:
				status = &"BIZ_STATUS_DRIVING"
		var no_legs: bool = trip.legs.is_empty()
		out.append({"id": id, "plate": t.plate if t != null else "", "driver": d.name if d != null else "",
			"from_key": &"" if no_legs else place_key(StringName(trip.legs[0]["from"])),
			"to_key": &"" if no_legs else place_key(StringName(trip.legs[trip.legs.size() - 1]["to"])),
			"cargo_key": ContractViews.cargo_key(c.cargo) if c != null else &"", "deadline_at": c.deadline_at if c != null else -1,
			"status_key": status, "km": roundi(trip.km), "incidents": trip.incidents.size(),
			"profit_est": trip.profit_est, "position": FleetSim.position(trip)})
	return out


# --- drivers ---------------------------------------------------------------------

static func driver_card(world: SimWorld, d: Driver, reveal: bool = true) -> Dictionary:
	var traits: Array[StringName] = []
	if reveal:
		for t: StringName in d.traits:
			traits.append(trait_key(t))
	var certs: Array[StringName] = []
	for c: StringName in d.certs:
		certs.append(CERT_KEYS.get(c, StringName("BIZ_CERT_" + String(c).to_upper())))
	var t: FleetTruck = world.fleet.truck(d.truck)
	return {"id": d.id, "name": d.name, "age": d.age, "level": d.level, "stars": d.stars(), "morale": roundi(d.morale),
		"fatigue": roundi(d.fatigue), "status_key": DRIVER_STATUS_KEYS.get(d.status, StringName("BIZ_DRIVER_" + String(d.status).to_upper())),
		"truck": t.plate if t != null else "", "truck_id": d.truck, "salary": d.salary_month_paise, "expectation": d.expectation_month_paise,
		"traits": traits, "certs": certs, "potential": roundi(d.potential * 100.0) if reveal else -1,
		"skills": {"driving": roundi(d.driving * 100.0), "fuel": roundi(d.fuel_eff * 100.0), "care": roundi(d.care * 100.0),
			"ghat": roundi(d.ghat * 100.0), "reliability": roundi(d.reliability * 100.0)},
		"trips": d.trips, "km": roundi(d.km), "accidents": d.accidents, "home_key": StringName(bd().depot(d.depot).get("name_key", "")) if d.depot != &"" else &"",
		"place_key": place_key(d.place), "home_region": d.home_region, "warnings": d.warnings,
		"training_key": StringName(bd().course(d.training_course).get("name_key", "")) if d.training_course != &"" else &""}


static func driver_rows(world: SimWorld) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var day: int = today(world)
	for id: StringName in world.business.driver_ids():
		var d: Driver = world.business.driver(id)
		var card: Dictionary = driver_card(world, d)
		var pl: Vector2i = world.ledger.day_income_expense(day - 29, day, &"driver", id)
		card["profit_30"] = pl.x - pl.y
		out.append(card)
	return out


## Candidates at a recruitment board. Traits and growth potential stay
## hidden until Recruitment 2 (aid_reveal_traits).
static func candidate_rows(world: SimWorld, place: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var reveal: bool = RpgRules.has_flag(world.profile, "aid_reveal_traits")
	for d: Driver in world.business.candidates.get(place, []):
		out.append(driver_card(world, d, reveal))
	return out


static func course_rows(world: SimWorld) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: StringName in bd().course_ids():
		var c: Dictionary = bd().course(id)
		out.append({"id": id, "name_key": StringName(c["name_key"]), "desc_key": StringName(c["desc_key"]),
			"cost": BusinessRules.course_cost(world, id), "days": int(c["days"])})
	return out


# --- dispatch --------------------------------------------------------------------

## Board offers at `place` with the estimate for truck + driver.
static func dispatch_offers(world: SimWorld, place: StringName, truck_id: StringName, driver_id: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var t: FleetTruck = world.fleet.truck(truck_id)
	var d: Driver = world.business.driver(driver_id)
	for c: Contract in world.contracts.offers(place):
		if c.expires_at <= world.clock.game_seconds:
			continue
		var why: Dictionary = FleetSim.dispatch_problem(world, c, t, d) if t != null and d != null else {"key": &"ERR_BIZ_PICK_TRUCK_DRIVER", "args": {}}
		var e: Dictionary = FleetSim.estimate(world, t, d, c) if t != null else {}
		out.append({"id": c.id, "cargo_key": ContractViews.cargo_key(c.cargo), "from_key": place_key(c.origin_place),
			"to_key": place_key(c.dest_place), "weight_kg": c.weight_kg, "km": c.econ_km, "deadline_h": roundi(c.deadline_h),
			"reward": FleetSim.fleet_reward(world, c), "revenue": int(e.get("revenue", 0)), "fuel": int(e.get("fuel", 0)),
			"tolls": int(e.get("tolls", 0)), "salary": int(e.get("salary", 0)), "wear": int(e.get("wear", 0)),
			"profit": int(e.get("profit", 0)), "hours": float(e.get("hours", 0.0)), "empty_km": float(e.get("empty_km", 0.0)),
			"on_time": bool(e.get("on_time", false)), "key_account": FleetSim.is_key_account(world, c),
			"ok": why.is_empty() and not e.is_empty(), "reason_key": StringName(why.get("key", "")), "reason_args": why.get("args", {})})
	return out


## Trucks that can be dispatched now (idle with an assigned idle driver).
static func dispatchable(world: SimWorld) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: StringName in world.fleet.truck_ids():
		var t: FleetTruck = world.fleet.truck(id)
		var d: Driver = world.business.driver_for_truck(id)
		if d == null or d.status != Driver.IDLE or world.business.trip_for_truck(id) != null:
			continue
		out.append({"truck": id, "plate": t.plate, "driver": d.id, "driver_name": d.name, "place": t.location, "place_key": place_key(t.location)})
	return out


# --- depots ----------------------------------------------------------------------

static func depot_rows(world: SimWorld) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var day: int = today(world)
	# Drivers based per depot, counted once (not one driver walk per depot).
	var based: Dictionary = {}
	for did: StringName in world.business.driver_ids():
		var dep: StringName = world.business.driver(did).depot
		based[dep] = int(based.get(dep, 0)) + 1
	for id: StringName in bd().depot_ids():
		var def: Dictionary = bd().depot(id)
		var mine: Dictionary = world.business.depots.get_depot(id)
		# 30-day profit from the ledger day index (same sum as pl_days).
		var pl: Vector2i = world.ledger.day_income_expense(day - 29, day, &"depot", id) if not mine.is_empty() else Vector2i.ZERO
		var state: StringName = &"BIZ_DEPOT_AVAILABLE"
		if not mine.is_empty():
			state = &"BIZ_DEPOT_OWNED" if bool(mine.get("owned", false)) else &"BIZ_DEPOT_LEASED"
		elif not DepotRules.region_allowed(world, id):
			state = &"BIZ_DEPOT_LOCKED"
		out.append({"id": id, "name_key": StringName(def["name_key"]), "place_key": place_key(StringName(def["place"])),
			"region": ContractRoutes.region_of(StringName(def["place"])), "state_key": state, "mine": not mine.is_empty(),
			"price": DepotRules.price_paise(id), "lease_month": int(def.get("lease_month_inr", 0)) * 100,
			"daily_cost": DepotRules.daily_cost(world, id) if not mine.is_empty() else 0,
			"storage_day": DepotRules.storage_revenue_day(world, id) if not mine.is_empty() else 0,
			"capacity": int(DepotRules.module_value(world, id, &"parking")) if not mine.is_empty() else int(bd().module_value(&"parking", 0) * RpgRules.effect(world.profile, "depot_capacity_mul")),
			"based": int(based.get(id, 0)), "profit_30": pl.x - pl.y, "book": int(mine.get("book", 0)),
			"allowed": DepotRules.region_allowed(world, id)})
	return out


static func depot_detail(world: SimWorld, id: StringName) -> Dictionary:
	var rows: Array[Dictionary] = []
	var mine: bool = world.business.depots.has_depot(id)
	for m: StringName in bd().module_ids():
		var def: Dictionary = bd().module_def(m)
		var lvl: int = world.business.depots.level(id, m)
		var max_l: int = bd().module_max_level(m)
		rows.append({"id": m, "name_key": StringName(def["name_key"]), "desc_key": StringName(def["desc_key"]), "level": lvl, "max": max_l,
			"value": DepotRules.module_value(world, id, m) if mine else bd().module_value(m, lvl),
			"next_cost": DepotRules.module_cost(id, m, lvl + 1) if lvl < max_l else 0})
	return {"id": id, "name_key": StringName(bd().depot(id).get("name_key", "")), "mine": mine, "modules": rows,
		"workshop_tier": int(DepotRules.module_value(world, id, &"workshop")) if mine else 0,
		"utilisation_pct": roundi(DepotRules.warehouse_utilisation(world, id) * 100.0) if mine else 0}


# --- finance ---------------------------------------------------------------------

## P&L by account for the last `days` days: [{account, key, amount, income}].
static func pl_rows(world: SimWorld, days: int, dim: StringName = &"", value: StringName = &"") -> Dictionary:
	var pl: Dictionary = pl_days(world, days, dim, value)
	var rows: Array[Dictionary] = []
	var by: Dictionary = pl["by_account"]
	var accs: Array = by.keys()
	SimSort.by_text(accs)
	for a: Variant in accs:
		var t: Ledger.AccountType = world.ledger.account_type(a)
		rows.append({"account": StringName(a), "key": world.ledger.account_name_key(a), "amount": int(by[a]),
			"income": t == Ledger.AccountType.INCOME})
	return {"income": int(pl["income"]), "expense": int(pl["expense"]), "profit": int(pl["profit"]), "rows": rows}


## Profit by dimension value over `days`: [{value, label, income, expense, profit}], best first.
static func by_dimension(world: SimWorld, dim: StringName, days: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for v: StringName in world.ledger.dim_values(dim):
		var pl: Dictionary = pl_days(world, days, dim, v)
		if int(pl["income"]) == 0 and int(pl["expense"]) == 0:
			continue
		out.append({"value": v, "label": dim_label(world, dim, v), "income": int(pl["income"]), "expense": int(pl["expense"]), "profit": int(pl["profit"])})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["profit"]) > int(b["profit"]) if int(a["profit"]) != int(b["profit"]) else String(a["value"]) < String(b["value"]))
	return out


## A display label for a dimension value: plate, driver name, or a loc key.
static func dim_label(world: SimWorld, dim: StringName, v: StringName) -> Dictionary:
	match dim:
		&"truck":
			var t: FleetTruck = world.fleet.truck(v)
			return {"text": t.plate if t != null else String(v)}
		&"driver":
			var d: Driver = world.business.driver(v)
			return {"person": d.name} if d != null else {"text": String(v)}
		&"depot":
			return {"key": String(bd().depot(v).get("name_key", String(v)))}
		&"customer":
			return {"key": String(CareerData.shared().industry(v).get("name_key", String(v)))}
	return {"text": String(v)}


## Balance sheet: assets at book value, liabilities, equity (assets − liabilities).
static func balance_sheet(world: SimWorld) -> Dictionary:
	var cash: int = world.ledger.balance(&"cash") + world.ledger.balance(&"bank")
	var vehicles: int = world.ledger.balance(&"vehicles")
	var depots: int = world.ledger.balance(&"depot_property")
	var recv: int = world.ledger.balance(&"receivables")
	var loans: int = world.ledger.balance(&"loans")
	var od: int = CreditLine.drawn(world)
	var assets: int = cash + vehicles + depots + recv
	return {"cash": cash, "vehicles": vehicles, "depots": depots, "receivables": recv, "assets": assets, "loans": loans,
		"overdraft": od, "liabilities": loans + od, "equity": assets - loans - od}


static func loan_rows(world: SimWorld) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ids: Array = world.fleet.loans.keys()
	SimSort.by_text(ids)
	for id: Variant in ids:
		var l: TruckLoan = world.fleet.loans[id]
		var label: Dictionary = {"key": "BIZ_LOAN_KIND_" + String(l.kind).to_upper()}
		out.append({"id": l.id, "kind": l.kind, "label": label, "outstanding": l.outstanding_paise, "payoff": l.payoff_paise(),
			"emi": l.emi_paise, "apr_bp": l.apr_bp, "tenure": l.tenure_months, "missed": l.missed,
			"truck": world.fleet.truck(l.truck_id).plate if world.fleet.truck(l.truck_id) != null else "",
			"depot_key": StringName(bd().depot(l.depot_id).get("name_key", "")) if l.depot_id != &"" else &""})
	return out


## Largest loan of `kind` the bank offers now (paise; stepped, debt-capped).
static func loan_limit(world: SimWorld, kind: StringName, depot_id: StringName = &"") -> int:
	return BusinessLoans.limit(world, kind, depot_id)


static func insurance_rows(world: SimWorld) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var keep: StringName = world.business.insurance
	for tier: StringName in BusinessState.INSURANCE_TIERS:
		var total: int = 0
		for id: StringName in world.fleet.truck_ids():
			total += BusinessRules.insurance_year(world, world.fleet.truck(id), tier)
		var def: Dictionary = (bd().finance()["insurance"] as Dictionary)[String(tier)]
		out.append({"id": tier, "name_key": StringName(def["name_key"]), "premium_year": total,
			"deductible_pct": roundi(float(def["deductible"]) * 100.0), "own_damage": bool(def["covers_own_damage"]), "current": tier == keep})
	return out


static func tax_view(world: SimWorld) -> Dictionary:
	var b: BusinessState = world.business
	var next_at: int = b.tax_period_start + BusinessRules.tax_period_s()
	var from_day: int = b.tax_period_start / SimClock.SECONDS_PER_DAY
	var pl: Dictionary = world.ledger.day_pl(from_day, today(world))
	var profit: int = int(pl["profit"]) + int((pl["by_account"] as Dictionary).get(&"business_tax", 0))
	return {"rate_pct": roundi(float(bd().finance()["tax"]["rate"]) * 100.0), "period_profit": profit,
		"estimate": maxi(int(float(profit) * float(bd().finance()["tax"]["rate"])), 0) if b.registered else 0,
		"next_day": next_at / SimClock.SECONDS_PER_DAY, "paid_total": b.tax_paid_total, "last": b.last_tax.duplicate()}


## Operating-cost shares (fuel, driver, tolls, maintenance, other) over `days`.
static func cost_shares(world: SimWorld, days: int) -> Dictionary:
	var by: Dictionary = pl_days(world, days)["by_account"]
	var fuel: float = float(by.get(&"fuel", 0))
	var driver: float = float(by.get(&"salaries", 0)) + float(by.get(&"food_rest", 0))
	var tolls: float = float(by.get(&"tolls", 0))
	var maint: float = float(by.get(&"maintenance", 0))
	var other: float = float(by.get(&"insurance", 0)) + float(by.get(&"interest", 0)) + float(by.get(&"depreciation", 0))
	var total: float = fuel + driver + tolls + maint + other
	if total <= 0.0:
		return {"fuel": 0, "driver": 0, "tolls": 0, "maintenance": 0, "other": 0}
	return {"fuel": roundi(fuel / total * 100.0), "driver": roundi(driver / total * 100.0), "tolls": roundi(tolls / total * 100.0),
		"maintenance": roundi(maint / total * 100.0), "other": roundi(other / total * 100.0)}


## Daily company profit for the last `days` days (chart series, oldest first).
static func profit_series(world: SimWorld, days: int) -> PackedInt64Array:
	var out: PackedInt64Array = []
	var d: int = today(world)
	for i: int in range(d - days + 1, d + 1):
		out.append(int(world.ledger.day_pl(i, i)["profit"]))
	return out
