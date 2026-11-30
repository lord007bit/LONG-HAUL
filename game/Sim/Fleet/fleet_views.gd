class_name FleetViews
extends RefCounted
## Immutable view-models for the garage, dealer and workshop screens
## (architecture §6.2 rule 4): numbers + String IDs, no formatting, no tr().

## Component name keys in VehicleCondition.COMPONENTS order (from data).
static func component_key(cat: TruckCatalog, c: StringName) -> StringName:
	return StringName(cat.component(c).get("name_key", "VEH_COMP_" + String(c).to_upper()))


static func truck_name_key(cat: TruckCatalog, model: StringName) -> StringName:
	return StringName(cat.truck_data(model).get("name_key", ""))


## FleetVehicleCard view-model.
static func vehicle_card(world: SimWorld, cat: TruckCatalog, t: FleetTruck) -> Dictionary:
	var overall: float = t.condition.overall(cat.components())
	var s: TruckSpec = t.build_spec(cat)
	var status: int = STATUS_OK
	var status_key: StringName = &"BIZ_VEHICLE_STATUS_IDLE"
	if world.fleet.active_truck == t.id:
		status_key = &"GAR_STATUS_ACTIVE"
	if not t.condition.failures.is_empty():
		status = STATUS_WARN
		status_key = &"GAR_STATUS_FAULT"
	var l: TruckLoan = world.fleet.loan_for(t.id)
	if l != null and l.missed > 0:
		status = STATUS_ERROR
		status_key = &"GAR_STATUS_EMI_OVERDUE"
	return {"id": t.id, "name_key": truck_name_key(cat, t.model), "plate": t.plate, "status": status, "status_key": status_key,
		"condition_pm": roundi(overall * 1000.0), "fuel_capacity_l": roundi(s.fuel_tank_l), "fuel_l": roundi(maxf(t.fuel_l, 0.0)),
		"location_key": StringName(ContractCommands.place_key(t.location))}

# StatusBadge.Status values (UI enum mirrored as ints: OK, WARN, ERROR, INFO).
const STATUS_OK: int = 0
const STATUS_WARN: int = 1
const STATUS_ERROR: int = 2
const STATUS_INFO: int = 3


## Key/value rows for a spec sheet: [{label_key, value_key, args}].
static func spec_rows(cat: TruckCatalog, model: StringName, s: TruckSpec) -> Array[Dictionary]:
	var d: Dictionary = cat.truck_data(model)
	var e: Dictionary = d.get("engine", {})
	var rows: Array[Dictionary] = [
		{"label_key": &"GAR_SPEC_CLASS", "value_key": &"GAR_VALUE_CLASS_CONFIG", "args": {"class": String(s.vehicle_class), "config": String(s.config)}},
		{"label_key": &"GAR_SPEC_ENGINE", "value_key": &"GAR_VALUE_ENGINE", "args": {"cyl": int(e.get("cyl", 0)), "litres": "%.1f" % float(e.get("disp_l", 0.0))}},
		{"label_key": &"GAR_SPEC_POWER", "value_key": &"GAR_VALUE_KW", "args": {"value": roundi(_peak_power_kw(s))}},
		{"label_key": &"GAR_SPEC_TORQUE", "value_key": &"GAR_VALUE_NM", "args": {"value": roundi(_peak_torque(s))}},
		{"label_key": &"GAR_SPEC_GEARBOX", "value_key": &"GAR_VALUE_GEARS_AMT" if s.gearbox_type == &"amt" else &"GAR_VALUE_GEARS", "args": {"count": s.gearbox.gear_count()}},
		{"label_key": &"GAR_SPEC_GVW", "value_key": &"GAR_VALUE_KG", "args": {"value": roundi(s.gvw_kg if s.gvw_kg > 0.0 else s.gcw_kg)}},
		{"label_key": &"GAR_SPEC_KERB", "value_key": &"GAR_VALUE_KG", "args": {"value": roundi(s.kerb_mass_kg)}},
		{"label_key": &"GAR_SPEC_PAYLOAD", "value_key": &"GAR_VALUE_KG", "args": {"value": roundi(s.max_payload_kg() if not s.is_tractor() else s.design_kingpin_kg())}},
		{"label_key": &"GAR_SPEC_TANK", "value_key": &"GAR_VALUE_LITRES", "args": {"value": roundi(s.fuel_tank_l)}},
		{"label_key": &"GAR_SPEC_ABS", "value_key": &"UI_COMMON_YES" if s.has_abs else &"UI_COMMON_NO", "args": {}},
		{"label_key": &"GAR_SPEC_DIMENSIONS", "value_key": &"GAR_VALUE_DIMENSIONS", "args": {"l": "%.2f" % s.length_m, "w": "%.2f" % s.width_m, "h": "%.2f" % s.height_m}},
	]
	return rows


static func _peak_torque(s: TruckSpec) -> float:
	var m: float = 0.0
	for t: float in s.engine.torque_points:
		m = maxf(m, t)
	return m


static func _peak_power_kw(s: TruckSpec) -> float:
	var p: float = 0.0
	for i: int in s.engine.rpm_points.size():
		p = maxf(p, s.engine.torque_points[i] * s.engine.rpm_points[i] * TAU / 60.0 / 1000.0)
	return p


## Ownership rows: odometer, book / market value, loan.
static func ownership_rows(world: SimWorld, cat: TruckCatalog, t: FleetTruck) -> Array[Dictionary]:
	var year: int = FleetPricing.year_at_day(world.clock.day())
	var rows: Array[Dictionary] = [
		{"label_key": &"GAR_OWN_YEAR", "value_key": &"UI_COMMON_INT_VALUE", "args": {"value": t.model_year}},
		{"label_key": &"GAR_OWN_ODOMETER", "value_key": &"GAR_VALUE_KM", "args": {"value": roundi(t.condition.odometer_km)}},
		{"label_key": &"GAR_OWN_BOOK_VALUE", "money": t.book_value_paise},
		{"label_key": &"GAR_OWN_MARKET_VALUE", "money": t.market_value(cat, year)},
		{"label_key": &"GAR_OWN_TRADE_IN", "money": FleetPricing.trade_in_price(cat, t.market_value(cat, year))},
	]
	var l: TruckLoan = world.fleet.loan_for(t.id)
	if l != null:
		rows.append({"label_key": &"GAR_OWN_LOAN_OUTSTANDING", "money": l.payoff_paise()})
		rows.append({"label_key": &"GAR_OWN_EMI", "money": l.emi_paise})
		rows.append({"label_key": &"GAR_OWN_EMI_MISSED", "value_key": &"UI_COMMON_INT_VALUE", "args": {"value": l.missed}})
	else:
		rows.append({"label_key": &"GAR_OWN_LOAN_OUTSTANDING", "value_key": &"GAR_VALUE_NO_LOAN", "args": {}})
	return rows


## Restructure confirm rows (business-economy §11): today's EMI and term next
## to the bank's offer, so the owner sees the cost of keeping the truck.
static func restructure_rows(world: SimWorld, l: TruckLoan) -> Array[Dictionary]:
	var q: Dictionary = FleetCommands.restructure_quote(world, l)
	return [
		{"label_key": &"GAR_OWN_LOAN_OUTSTANDING", "money": l.payoff_paise()},
		{"label_key": &"GAR_RESTRUCTURE_ARREARS", "money": l.arrears_paise},
		{"label_key": &"GAR_RESTRUCTURE_EMI_NOW", "money": l.emi_paise},
		{"label_key": &"GAR_RESTRUCTURE_EMI_NEW", "money": int(q["emi"])},
		{"label_key": &"GAR_RESTRUCTURE_MONTHS", "value_key": &"UI_COMMON_INT_VALUE", "args": {"value": int(q["months"])}},
		{"label_key": &"DLR_FIN_APR", "value_key": &"DLR_VALUE_APR", "args": {"value": {"decimal": float(q["apr_bp"]) / 100.0, "places": 1}}},
	]


## Skill-unlocked planning rows on the garage screen. Financial Planning
## (aid_cashflow): next EMI, days to it and cash left after it. Maintenance
## Planning (aid_service_calendar): the next component service and the km
## left to it. Empty without the skills.
static func planner_rows(world: SimWorld, cat: TruckCatalog, t: FleetTruck) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if RpgRules.has_flag(world.profile, "aid_cashflow"):
		var due: int = 0
		for l: TruckLoan in world.fleet.loans.values():
			due += l.emi_paise + l.arrears_paise
		var days: int = SimClock.DAYS_PER_MONTH - world.clock.day() % SimClock.DAYS_PER_MONTH
		rows.append({"label_key": &"GAR_PLAN_EMI_IN", "value_key": &"GAR_VALUE_DAYS", "args": {"value": days}})
		rows.append({"label_key": &"GAR_PLAN_CASH_AFTER_EMI", "money": CreditLine.net_cash(world) - due})
	if RpgRules.has_flag(world.profile, "aid_service_calendar"):
		var next: Dictionary = next_service(cat, t)
		if next.is_empty():
			rows.append({"label_key": &"GAR_PLAN_NEXT_SERVICE", "value_key": &"WSH_SERVICE_NONE", "args": {}})
		else:
			rows.append({"label_key": &"GAR_PLAN_NEXT_SERVICE", "value_key": &"GAR_PLAN_SERVICE_IN",
				"args": {"part": {"key": String(next["key"])}, "km": int(next["km_left"])}})
	return rows


## The component whose service interval runs out first: {component, key,
## km_left} (km_left <= 0 = overdue), or {} if none has an interval.
static func next_service(cat: TruckCatalog, t: FleetTruck) -> Dictionary:
	var best: Dictionary = {}
	for c: StringName in VehicleCondition.COMPONENTS:
		var interval: float = float(cat.component(c).get("service_km", 0))
		if interval <= 0.0:
			continue
		var left: int = roundi(interval - float(t.condition.km_since_service.get(c, 0.0)))
		if best.is_empty() or left < int(best["km_left"]):
			best = {"component": c, "key": component_key(cat, c), "km_left": left}
	return best


## Condition meters: [{component, key, percent, km_since, interval_km}].
static func condition_rows(cat: TruckCatalog, t: FleetTruck) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c: StringName in VehicleCondition.COMPONENTS:
		out.append({"component": c, "key": component_key(cat, c), "percent": roundi(t.condition.get_c(c) * 100.0),
			"km_since": roundi(float(t.condition.km_since_service.get(c, 0.0))),
			"interval_km": int(cat.component(c).get("service_km", 0)), "failed": t.condition.failures.has(c)})
	return out


## Upgrade table rows: one per upgrade, with price and fit status.
static func upgrade_rows(cat: TruckCatalog, t: FleetTruck) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for u: StringName in cat.upgrade_ids():
		var problem: StringName = t.upgrade_problem(cat, u)
		var status: StringName = &"UPG_STATUS_AVAILABLE"
		if problem == &"ERR_UPGRADE_ALREADY_FITTED":
			status = &"UPG_STATUS_FITTED"
		elif problem != &"":
			status = &"UPG_STATUS_NOT_COMPATIBLE"
		out.append({"id": u, "name_key": StringName(cat.upgrade(u)["name_key"]), "cost": FleetPricing.upgrade_cost(cat, t.model, u),
			"status_key": status, "kg": int(cat.upgrade(u).get("kg", 0)), "problem": problem})
	return out


## Before → after for every spec figure an upgrade changes (preview, §6).
static func upgrade_preview(cat: TruckCatalog, t: FleetTruck, upgrade_id: StringName) -> Array[Dictionary]:
	var a: TruckSpec = t.build_spec(cat)
	var u: Dictionary = cat.upgrade(upgrade_id)
	if a == null or u.is_empty():
		return []
	var b: TruckSpec = t.build_spec(cat)
	FleetTruck.apply_upgrade_to_spec(b, u)
	var out: Array[Dictionary] = []
	var pairs: Array = [
		[&"GAR_SPEC_TORQUE", &"GAR_VALUE_NM", _peak_torque(a), _peak_torque(b)],
		[&"GAR_SPEC_POWER", &"GAR_VALUE_KW", _peak_power_kw(a), _peak_power_kw(b)],
		[&"GAR_SPEC_GEARBOX", &"GAR_VALUE_GEARS", float(a.gearbox.gear_count()), float(b.gearbox.gear_count())],
		[&"GAR_SPEC_FINAL_DRIVE", &"UI_COMMON_DECIMAL_VALUE", a.gearbox.final_drive, b.gearbox.final_drive],
		[&"GAR_SPEC_KERB", &"GAR_VALUE_KG", a.kerb_mass_kg, b.kerb_mass_kg],
		[&"GAR_SPEC_TANK", &"GAR_VALUE_LITRES", a.fuel_tank_l, b.fuel_tank_l],
		[&"GAR_SPEC_EXHAUST_BRAKE", &"GAR_VALUE_NM", a.exhaust_brake_nm, b.exhaust_brake_nm],
		[&"GAR_SPEC_RETARDER", &"GAR_VALUE_NM", a.retarder_max_nm, b.retarder_max_nm],
		[&"GAR_SPEC_ROLLING_RES", &"UI_COMMON_DECIMAL_VALUE", a.tyre.rolling_resistance * 1000.0, b.tyre.rolling_resistance * 1000.0],
		[&"GAR_SPEC_ABS", &"UI_COMMON_INT_VALUE", 1.0 if a.has_abs else 0.0, 1.0 if b.has_abs else 0.0],
	]
	for p: Array in pairs:
		if absf(float(p[2]) - float(p[3])) > 0.0005:
			out.append({"label_key": p[0], "value_key": p[1], "before": float(p[2]), "after": float(p[3])})
	var e: Dictionary = u.get("effect", {})
	for k: String in ["fade_start_add", "limiter_kmh", "spring_mul", "cooling_mul", "lamp_range_mul", "fatigue_mul"]:
		if e.has(k):
			out.append({"label_key": StringName("UPG_EFFECT_" + k.to_upper()), "value_key": &"UI_COMMON_DECIMAL_VALUE", "before": 0.0, "after": float(e[k])})
	for k2: String in e:
		if k2.ends_with("_wear_mul"):
			out.append({"label_key": StringName("UPG_EFFECT_" + k2.to_upper()), "value_key": &"UI_COMMON_DECIMAL_VALUE", "before": 1.0, "after": float(e[k2])})
	return out


## Workshop report rows (priced on the shop's reported condition).
static func workshop_rows(cat: TruckCatalog, t: FleetTruck, tier: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var rep: Dictionary = t.last_inspection.get("reported", {})
	for c: StringName in VehicleCondition.COMPONENTS:
		var has_rep: bool = rep.has(String(c))
		var cond: float = float(rep.get(String(c), 0.0))
		var interval: int = int(cat.component(c).get("service_km", 0))
		var since: int = roundi(float(t.condition.km_since_service.get(c, 0.0)))
		out.append({"component": c, "name_key": component_key(cat, c),
			"reported": roundi(cond * 100.0) if has_rep else -1,
			"service_key": &"WSH_SERVICE_DUE" if interval > 0 and since >= interval else (&"WSH_SERVICE_OK" if interval > 0 else &"WSH_SERVICE_NONE"),
			"repair": FleetPricing.component_quote(cat, t.model, c, tier, cond, false) if has_rep else 0,
			"replace": FleetPricing.component_quote(cat, t.model, c, tier, cond, true)})
	return out


## Dealer inventory rows. New: every model sold new. Used: the dealer's listings.
## `world` (optional) applies the player's new-truck discount (Business
## Negotiation) so the listed price is the price BuyNewTruck charges.
static func dealer_new_rows(cat: TruckCatalog, year: int, world: SimWorld = null) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for m: StringName in cat.ids():
		var d: Dictionary = cat.truck_data(m)
		if not bool(d.get("sold_new", true)):
			continue
		out.append({"model": m, "listing": -1, "name_key": StringName(d["name_key"]), "role_key": StringName(d.get("role_key", "")),
			"year": year, "km": 0, "condition": 100,
			"price": FleetCommands.new_truck_price(world, cat, m) if world != null else FleetPricing.new_price_paise(cat, m), "body": String(d.get("body", ""))})
	return out


## Used stock; a truck the story set aside for the player ("story": true)
## comes first.
static func dealer_used_rows(world: SimWorld, cat: TruckCatalog, dealer: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var held: Array[Dictionary] = []
	for item: Dictionary in world.fleet.dealer_listings(dealer):
		var m: StringName = StringName(item["model"])
		var d: Dictionary = cat.truck_data(m)
		var row: Dictionary = {"model": m, "listing": int(item["listing"]), "name_key": StringName(d["name_key"]), "role_key": StringName(d.get("role_key", "")),
			"year": int(item["year"]), "km": roundi(float(item["odometer_km"])), "condition": roundi(float(item["condition"]) * 100.0),
			"price": int(item["price"]), "body": String(item.get("body", "")), "story": item.has("story")}
		if item.has("story"):
			held.append(row)
		else:
			out.append(row)
	held.append_array(out)
	return held


## Finance quote: {down, principal, emi, fee, total_interest, apr_bp, min_down}.
## `world` (optional) applies the player's loan terms (skills / background).
static func finance_quote(cat: TruckCatalog, price: int, used: bool, down: int, tenure: int, world: SimWorld = null) -> Dictionary:
	if tenure <= 0:
		return {"down": price, "principal": 0, "emi": 0, "fee": 0, "total_interest": 0, "apr_bp": 0, "min_down": price}
	var principal: int = maxi(price - down, 0)
	var apr_add: int = int(RpgRules.effect(world.profile, "loan_apr_add_bp")) if world != null else 0
	var fee_mul: float = RpgRules.effect(world.profile, "processing_fee_mul") if world != null else 1.0
	var apr: int = maxi(FleetPricing.apr_bp(cat, used) + apr_add, 0)
	var emi: int = FleetPricing.emi(principal, apr, tenure)
	return {"down": down, "principal": principal, "emi": emi, "fee": int(float(FleetPricing.processing_fee(cat, principal)) * fee_mul),
		"total_interest": maxi(emi * tenure - principal, 0), "apr_bp": apr, "min_down": FleetPricing.min_down_paise(cat, price, used)}
