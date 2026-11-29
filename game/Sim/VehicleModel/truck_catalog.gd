class_name TruckCatalog
extends RefCounted
## Production vehicle data (res://Data/Vehicles/*.json): truck roster,
## bodies, trailers, cargo, maintenance, upgrades and finance. Loaded once
## and validated against CMVR rule 93 / IRC 3:2021 (axle loads and
## dimensions) and internal consistency (axle-load sums). TruckSpec
## instances are built per request so callers can mutate them freely.
## Pure data; no scene tree.

const DIR: String = "res://Data/Vehicles/"
const FILES: PackedStringArray = ["trucks", "bodies", "trailers", "cargo", "maintenance", "upgrades", "finance"]

# CMVR rule 93 / IRC 3:2021 limits (kg, m).
const CMVR_SINGLE_SINGLE_TYRE_KG: float = 7500.0
const CMVR_SINGLE_DUAL_TYRE_KG: float = 11500.0
const CMVR_TANDEM_KG: float = 21000.0
const CMVR_TRIDEM_KG: float = 27000.0
const CMVR_GROUP_SPACING_M: float = 1.8        # axles closer than this form a group
const CMVR_MAX_WIDTH_M: float = 2.6
const CMVR_MAX_HEIGHT_M: float = 3.8
const CMVR_MAX_HEIGHT_ARTIC_M: float = 4.2
const CMVR_MAX_RIGID_LENGTH_M: float = 12.0
const CMVR_MAX_ARTIC_LENGTH_M: float = 18.75
## Fraction of the body length the cargo CoG height uses when unknown.
const BODY_COG_FRACTION: float = 0.4

static var _shared: TruckCatalog = null

var errors: PackedStringArray = PackedStringArray()
var _trucks: Dictionary = {}       # StringName -> Dictionary
var _order: Array[StringName] = []
var _bodies: Dictionary = {}
var _trailers: Dictionary = {}
var _trailer_order: Array[StringName] = []
var _cargo: Dictionary = {}
var _cargo_order: Array[StringName] = []
var _cargo_classes: Array[StringName] = []
var _maintenance: Dictionary = {}
var _components: Array[Dictionary] = []
var _upgrades: Dictionary = {}
var _upgrade_order: Array[StringName] = []
var _cosmetics: Dictionary = {}
var _finance: Dictionary = {}


## Process-wide catalog (data is immutable after load). Pushes an error and
## still returns the (partial) catalog if validation fails.
static func shared() -> TruckCatalog:
	if _shared == null:
		_shared = load_from(DIR)
		for e: String in _shared.errors:
			push_error("TruckCatalog: " + e)
	return _shared


static func load_from(dir: String) -> TruckCatalog:
	var c: TruckCatalog = TruckCatalog.new()
	var raw: Dictionary = {}
	for f: String in FILES:
		raw[f] = c._read(dir.path_join(f + ".json"))
	if not c.errors.is_empty():
		return c
	c._ingest(raw)
	c.errors.append_array(c.validate())
	return c


func _read(path: String) -> Dictionary:
	var fa: FileAccess = FileAccess.open(path, FileAccess.READ)
	if fa == null:
		errors.append("cannot open %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(fa.get_as_text())
	if not parsed is Dictionary:
		errors.append("%s is not a JSON object" % path)
		return {}
	return parsed


func _ingest(raw: Dictionary) -> void:
	for t: Dictionary in raw["trucks"]["trucks"]:
		var id: StringName = StringName(t["id"])
		_trucks[id] = t
		_order.append(id)
	for b: Dictionary in raw["bodies"]["bodies"]:
		_bodies[StringName(b["id"])] = b
	for t: Dictionary in raw["trailers"]["trailers"]:
		_trailers[StringName(t["id"])] = t
		_trailer_order.append(StringName(t["id"]))
	for cls: Variant in raw["cargo"]["classes"]:
		_cargo_classes.append(StringName(cls))
	for c: Dictionary in raw["cargo"]["cargo"]:
		_cargo[StringName(c["id"])] = c
		_cargo_order.append(StringName(c["id"]))
	_maintenance = raw["maintenance"]
	for comp: Dictionary in _maintenance["components"]:
		_components.append(comp)
	for u: Dictionary in raw["upgrades"]["upgrades"]:
		_upgrades[StringName(u["id"])] = u
		_upgrade_order.append(StringName(u["id"]))
	_cosmetics = raw["upgrades"]["cosmetics"]
	_finance = raw["finance"]


# --- queries -------------------------------------------------------------

func ids() -> Array[StringName]:
	return _order.duplicate()


func has_truck(id: StringName) -> bool:
	return _trucks.has(id)


func truck_data(id: StringName) -> Dictionary:
	return _trucks.get(id, {})


func body(id: StringName) -> Dictionary:
	return _bodies.get(id, {})


func body_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for k: StringName in _bodies:
		out.append(k)
	return out


func trailer(id: StringName) -> Dictionary:
	return _trailers.get(id, {})


func trailer_ids() -> Array[StringName]:
	return _trailer_order.duplicate()


func cargo(id: StringName) -> Dictionary:
	return _cargo.get(id, {})


func cargo_ids() -> Array[StringName]:
	return _cargo_order.duplicate()


func cargo_classes() -> Array[StringName]:
	return _cargo_classes.duplicate()


func components() -> Array[Dictionary]:
	return _components.duplicate()


func component(id: StringName) -> Dictionary:
	for c: Dictionary in _components:
		if StringName(c["id"]) == id:
			return c
	return {}


func maintenance() -> Dictionary:
	return _maintenance


func workshop_tier(tier: int) -> Dictionary:
	for t: Dictionary in _maintenance["workshop_tiers"]:
		if int(t["tier"]) == tier:
			return t
	return {}


func upgrade(id: StringName) -> Dictionary:
	return _upgrades.get(id, {})


func upgrade_ids() -> Array[StringName]:
	return _upgrade_order.duplicate()


func cosmetics() -> Dictionary:
	return _cosmetics


func finance() -> Dictionary:
	return _finance


## Kerb mass (kg) of a body fitted to a truck's body length.
func body_mass_kg(body_id: StringName, body_length_m: float) -> float:
	var b: Dictionary = body(body_id)
	if b.is_empty():
		return 0.0
	return float(b["base_kg"]) + float(b["kg_per_m"]) * body_length_m


## TruckSpec for a roster truck carrying `payload_kg` (rigid: on the deck;
## tractor: kingpin load) with `body_id` fitted (&"" = the truck's default,
## &"none" = bare chassis). The body's kerb mass is added to the chassis
## kerb and distributed over the axles like the payload; its height raises
## the kerb CoG.
func spec(id: StringName, payload_kg: float = 0.0, body_id: StringName = &"") -> TruckSpec:
	var d: Dictionary = truck_data(id)
	if d.is_empty():
		push_error("TruckCatalog: unknown truck %s" % id)
		return null
	var s: TruckSpec = TruckSpec.from_dict(d, payload_kg)
	var bid: StringName = s.body_id if body_id == &"" else body_id
	if bid == &"none":
		bid = &""
	s.body_id = bid
	if bid != &"" and not s.is_tractor():
		var b: Dictionary = body(bid)
		var bm: float = body_mass_kg(bid, s.body_length_m)
		var bh: float = float(b.get("h", 1.5))
		var shares: PackedFloat32Array = PackedFloat32Array()
		for i: int in s.axles.size():
			shares.append(s.payload_share(i))
		for i: int in s.axles.size():
			s.axles[i].kerb_load_kg += bm * shares[i]
		var chassis: float = s.kerb_mass_kg
		s.kerb_cog_height_m = (chassis * s.kerb_cog_height_m + bm * (s.deck_height_m + bh * BODY_COG_FRACTION)) / (chassis + bm)
		s.kerb_mass_kg = chassis + bm
		s.drag_cda_m2 += float(b.get("cda_add", 0.0))
		s.height_m = maxf(s.height_m, s.deck_height_m + bh)
		# Cargo CoG: half the body's load height for closed/high bodies.
		s.cargo_cog_above_deck_m = clampf(bh * 0.5, 0.3, TruckSpec.DEFAULT_CARGO_COG_ABOVE_DECK_M * 2.0)
	return s


## Bodied kerb mass (kg) of a truck with its default (or given) body.
func kerb_with_body(id: StringName, body_id: StringName = &"") -> float:
	var s: TruckSpec = spec(id, 0.0, body_id)
	return s.kerb_mass_kg if s != null else 0.0


# --- validation ----------------------------------------------------------

## Returns human-readable problems (empty = valid).
func validate() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for id: StringName in _order:
		var d: Dictionary = _trucks[id]
		var kerb_sum: float = 0.0
		var gvw_sum: float = 0.0
		for a: Dictionary in d["axles"]:
			kerb_sum += float(a["kerb_kg"])
			gvw_sum += float(a["gvw_kg"])
		if absf(kerb_sum - float(d["kerb_kg"])) > 1.0:
			out.append("%s: axle kerb loads sum %.0f != kerb %.0f" % [id, kerb_sum, float(d["kerb_kg"])])
		if absf(gvw_sum - float(d["gvw_kg"])) > 1.0:
			out.append("%s: axle GVW loads sum %.0f != GVW %.0f" % [id, gvw_sum, float(d["gvw_kg"])])
		out.append_array(axle_limit_problems(String(id), d["axles"]))
		var dims: Dictionary = d["dims"]
		if float(dims["width"]) > CMVR_MAX_WIDTH_M + 1e-6:
			out.append("%s: width %.2f m > %.2f" % [id, float(dims["width"]), CMVR_MAX_WIDTH_M])
		var tractor: bool = d.has("fifth_wheel")
		if not tractor and float(dims["length"]) > CMVR_MAX_RIGID_LENGTH_M + 1e-6:
			out.append("%s: rigid length %.2f m > %.1f" % [id, float(dims["length"]), CMVR_MAX_RIGID_LENGTH_M])
		var bid: StringName = StringName(d.get("body", ""))
		if bid != &"" and not _bodies.has(bid):
			out.append("%s: unknown default body %s" % [id, bid])
		for b: Variant in d.get("bodies", []):
			if not _bodies.has(StringName(b)):
				out.append("%s: unknown body %s" % [id, b])
			else:
				var h: float = float(dims["deck_height"]) + float(_bodies[StringName(b)]["h"])
				if h > CMVR_MAX_HEIGHT_M + 1e-6:
					out.append("%s+%s: height %.2f m > %.1f" % [id, b, h, CMVR_MAX_HEIGHT_M])
		if float(dims["height"]) > CMVR_MAX_HEIGHT_M + 1e-6:
			out.append("%s: cab height %.2f m > %.1f" % [id, float(dims["height"]), CMVR_MAX_HEIGHT_M])
		var bodied_kerb: float = float(d["kerb_kg"]) + body_mass_kg(bid, float(dims.get("body_length", 0.0)))
		if bodied_kerb >= float(d["gvw_kg"]) * 0.75 and not tractor:
			out.append("%s: bodied kerb %.0f leaves too little payload" % [id, bodied_kerb])
	for tid: StringName in _trailer_order:
		var t: Dictionary = _trailers[tid]
		if bool(t.get("odc", false)):
			continue  # ODC moves need a permit (§4); exempt from the CMVR envelope
		if float(t["width"]) > CMVR_MAX_WIDTH_M + 1e-6:
			out.append("%s: width %.2f m > %.2f" % [tid, float(t["width"]), CMVR_MAX_WIDTH_M])
		if float(t["deck_height"]) + float(t["body_h"]) > CMVR_MAX_HEIGHT_ARTIC_M + 1e-6:
			out.append("%s: height > %.1f m" % [tid, CMVR_MAX_HEIGHT_ARTIC_M])
	for cid: StringName in _cargo_order:
		var c: Dictionary = _cargo[cid]
		if not _cargo_classes.has(StringName(c["class"])):
			out.append("%s: unknown cargo class %s" % [cid, c["class"]])
	var starter: Dictionary = _finance.get("starter", {})
	if not _trucks.has(StringName(starter.get("model", ""))):
		out.append("finance.starter: unknown model")
	return out


## CMVR axle and axle-group limits for an axle list (dictionaries with
## offset/steer/dual/gvw_kg). Non-steered axles closer than
## CMVR_GROUP_SPACING_M form tandem/tridem groups.
static func axle_limit_problems(label: String, axles: Array) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var group: Array = []
	var groups: Array = []
	for a: Dictionary in axles:
		var load: float = float(a["gvw_kg"])
		var lim: float = CMVR_SINGLE_DUAL_TYRE_KG if bool(a["dual"]) else CMVR_SINGLE_SINGLE_TYRE_KG
		if load > lim + 1e-3:
			out.append("%s: axle at %.2f m carries %.0f kg > %.0f" % [label, float(a["offset"]), load, lim])
		if bool(a["steer"]):
			if group.size() > 0:
				groups.append(group)
			group = []
			continue
		if group.size() > 0 and float(a["offset"]) - float(group[-1]["offset"]) >= CMVR_GROUP_SPACING_M:
			groups.append(group)
			group = []
		group.append(a)
	if group.size() > 0:
		groups.append(group)
	for g: Array in groups:
		if g.size() < 2:
			continue
		var sum: float = 0.0
		for a: Dictionary in g:
			sum += float(a["gvw_kg"])
		var lim: float = CMVR_TANDEM_KG if g.size() == 2 else CMVR_TRIDEM_KG
		if g.size() > 3:
			out.append("%s: %d-axle group needs an ODC permit" % [label, g.size()])
		elif sum > lim + 1e-3:
			out.append("%s: %d-axle group carries %.0f kg > %.0f" % [label, g.size(), sum, lim])
	return out
