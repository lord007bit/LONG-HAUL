class_name FleetTruck
extends RefCounted
## One owned truck (authoritative business state). Its physical behaviour is
## derived: build_spec() turns model + body + model year + installed upgrades
## into the TruckSpec that the physics model drives, so every upgrade changes
## a real parameter (vehicles-physics §6). Wear lives in `condition` and is
## written back from driving through FleetCommands.RecordTruckUse.

var id: StringName = &""
var model: StringName = &""
var model_year: int = 2026
var plate: String = ""
var body_id: StringName = &""
var paint: StringName = &"sahyadri_orange"
var decal: StringName = &"none"
var accessories: Array[StringName] = []
var upgrades: Array[StringName] = []
var condition: VehicleCondition = VehicleCondition.new()
var purchase_price_paise: int = 0
## Depreciated book value: the sum over all trucks equals the ledger's
## "vehicles" account (reconciliation invariant, tested).
var book_value_paise: int = 0
var purchased_day: int = 0
var loan_id: StringName = &""
## Last workshop inspection: {"tier", "day", "reported": {component: float}}.
## Quotes are priced on what the shop *reports*, not on the hidden truth.
var last_inspection: Dictionary = {}
## Diesel in the tank (litres; Stage 4). -1 = not yet known (filled to the
## tank size when the truck joins the fleet or an older save loads).
var fuel_l: float = -1.0
## Place where the truck last stopped (Stage 4: set by pickups, drops,
## deliveries and the autopilot; new trucks start at the Dharashiv yard).
var location: StringName = &"dharashiv"
static var _tank_cache: Dictionary = {}
## Last tank answer for this truck: [model, body, upgrades copy, litres]. The
## fleet table asks every row each refresh; this skips building the key.
var _tank_last: Array = []
var _dep_carry: int = 0
var _dep_pending: int = 0


## Paint colour as a hex string from cosmetics data ("" if unknown).
func paint_hex(cat: TruckCatalog) -> String:
	return String(FleetPricing.cosmetic_entry(cat, "paints", paint).get("hex", "c4623a"))


func market_value(cat: TruckCatalog, year: int) -> int:
	return FleetPricing.market_value(cat, model, model_year, condition.odometer_km, condition.overall(cat.components()), year)


## Usable tank size (litres) including a fitted long-range tank.
## Memoised per model + body + upgrades (building a spec is costly and
## the fleet step asks for every truck each hour). Main thread only.
func tank_l(cat: TruckCatalog) -> float:
	if _tank_last.size() == 4 and _tank_last[0] == model and _tank_last[1] == body_id and _tank_last[2] == upgrades:
		return float(_tank_last[3])
	var key: String = "%s|%s|%s" % [model, body_id, ",".join(PackedStringArray(upgrades))]
	if not _tank_cache.has(key):
		var s: TruckSpec = build_spec(cat)
		_tank_cache[key] = s.fuel_tank_l if s != null else 0.0
	var v: float = _tank_cache[key]
	_tank_last = [model, body_id, upgrades.duplicate(), v]
	return v


## The physical spec of this truck as owned (payload in kg on the deck).
func build_spec(cat: TruckCatalog, payload_kg: float = 0.0) -> TruckSpec:
	var s: TruckSpec = cat.spec(model, payload_kg, body_id if body_id != &"" else &"none")
	if s == null:
		return null
	s.has_abs = model_year >= s.abs_from_year
	for u: StringName in upgrades:
		apply_upgrade_to_spec(s, cat.upgrade(u))
	return s


## Applies one upgrade's data-driven effect to a spec (vehicles-physics §6).
static func apply_upgrade_to_spec(s: TruckSpec, u: Dictionary) -> void:
	var e: Dictionary = u.get("effect", {})
	var kg: float = float(u.get("kg", 0.0))
	if kg > 0.0:
		var shares: PackedFloat32Array = PackedFloat32Array()
		for i: int in s.axles.size():
			shares.append(s.payload_share(i))
		for i: int in s.axles.size():
			s.axles[i].kerb_load_kg += kg * shares[i]
		s.kerb_mass_kg += kg
	for k: String in e:
		var v: Variant = e[k]
		match k:
			"torque_mul":
				s.engine.scale_torque(float(v))
			"bsfc_mul":
				s.bsfc_min_g_kwh *= float(v)
			"add_overdrive":
				var r: PackedFloat32Array = s.gearbox.forward_ratios.duplicate()
				r.append(float(v))
				s.gearbox.forward_ratios = r
			"final_mul":
				s.gearbox.final_drive *= float(v)
			"diff_lock":
				s.has_diff_lock = true
			"exhaust_brake_mul":
				s.exhaust_brake_nm *= float(v)
			"retarder_nm":
				s.retarder_type = &"hydraulic"
				s.retarder_max_nm = float(v)
			"tyre_type":
				s.tyre = TyreModel.preset(StringName(v))
			"fuel_tank_l":
				s.fuel_tank_l = maxf(s.fuel_tank_l, float(v))
			"abs":
				s.has_abs = true
			"fade_start_add", "spring_mul", "rear_susp", "limiter_kmh", "lamp_range_mul", "fatigue_mul", "ac", "sleeper", "gps":
				s.set_meta(StringName(k), v)
			_:
				pass   # wear / cooling multipliers live on VehicleCondition


## Wear-side effects of an upgrade (persisted on the condition).
static func apply_upgrade_to_condition(c: VehicleCondition, u: Dictionary) -> void:
	var e: Dictionary = u.get("effect", {})
	for k: String in e:
		if k.ends_with("_wear_mul"):
			var comp: StringName = StringName(k.trim_suffix("_wear_mul"))
			if comp == &"susp":
				comp = &"suspension"
			elif comp == &"brake":
				comp = &"brakes"
			c.wear_mul[comp] = float(c.wear_mul.get(comp, 1.0)) * float(e[k])
		elif k == "cooling_mul":
			c.cooling_mul *= float(e[k])


## Why an upgrade cannot be fitted (&"" = it can).
func upgrade_problem(cat: TruckCatalog, upgrade_id: StringName) -> StringName:
	var u: Dictionary = cat.upgrade(upgrade_id)
	if u.is_empty():
		return &"ERR_UPGRADE_UNKNOWN"
	if upgrades.has(upgrade_id):
		return &"ERR_UPGRADE_ALREADY_FITTED"
	var s: TruckSpec = build_spec(cat)
	if u.has("only_gears") and s.gearbox.gear_count() != int(u["only_gears"]):
		return &"ERR_UPGRADE_INCOMPATIBLE"
	if u.has("min_gvw_kg") and s.gvw_kg < float(u["min_gvw_kg"]):
		return &"ERR_UPGRADE_INCOMPATIBLE"
	var e: Dictionary = u.get("effect", {})
	if e.has("exhaust_brake_mul") and s.exhaust_brake_nm <= 0.0:
		return &"ERR_UPGRADE_INCOMPATIBLE"
	if (e.has("abs") and s.has_abs) or (e.has("retarder_nm") and s.retarder_type != &"none") \
			or (e.has("diff_lock") and s.has_diff_lock) \
			or (e.has("fuel_tank_l") and s.fuel_tank_l >= float(e["fuel_tank_l"])) \
			or (e.has("tyre_type") and s.tyre.tyre_type == StringName(e["tyre_type"])):
		return &"ERR_UPGRADE_INCOMPATIBLE"
	if e.has("rear_susp"):
		for a: TruckSpec.AxleSpec in s.axles:
			if not a.steered and a.suspension == StringName(e["rear_susp"]):
				return &"ERR_UPGRADE_INCOMPATIBLE"
	if e.has("final_mul"):
		for other: StringName in upgrades:
			if (cat.upgrade(other).get("effect", {}) as Dictionary).has("final_mul"):
				return &"ERR_UPGRADE_CONFLICT"
	return &""


func serialize() -> Dictionary:
	var acc: Array[String] = []
	for a: StringName in accessories:
		acc.append(String(a))
	var upg: Array[String] = []
	for u: StringName in upgrades:
		upg.append(String(u))
	return {"id": String(id), "model": String(model), "year": model_year, "plate": plate, "body": String(body_id),
		"paint": String(paint), "decal": String(decal), "accessories": acc, "upgrades": upg,
		"condition": condition.serialize(), "purchase": purchase_price_paise, "book": book_value_paise,
		"purchased_day": purchased_day, "loan": String(loan_id), "inspection": last_inspection.duplicate(true),
		"dep_carry": _dep_carry, "dep_pending": _dep_pending, "fuel_l": snappedf(fuel_l, 0.001), "location": String(location)}


static func deserialize(d: Dictionary) -> FleetTruck:
	var t: FleetTruck = FleetTruck.new()
	t.id = StringName(d.get("id", ""))
	t.model = StringName(d.get("model", ""))
	t.model_year = int(d.get("year", 2026))
	t.plate = String(d.get("plate", ""))
	t.body_id = StringName(d.get("body", ""))
	t.paint = StringName(d.get("paint", "sahyadri_orange"))
	t.decal = StringName(d.get("decal", "none"))
	for a: Variant in d.get("accessories", []):
		t.accessories.append(StringName(a as String))
	for u: Variant in d.get("upgrades", []):
		t.upgrades.append(StringName(u as String))
	t.condition = VehicleCondition.deserialize(d.get("condition", {}))
	t.purchase_price_paise = int(d.get("purchase", 0))
	t.book_value_paise = int(d.get("book", 0))
	t.purchased_day = int(d.get("purchased_day", 0))
	t.loan_id = StringName(d.get("loan", ""))
	t.last_inspection = (d.get("inspection", {}) as Dictionary).duplicate(true)
	t._dep_carry = int(d.get("dep_carry", 0))
	t._dep_pending = int(d.get("dep_pending", 0))
	t.fuel_l = float(d.get("fuel_l", -1.0))
	t.location = StringName(d.get("location", "dharashiv"))
	return t
