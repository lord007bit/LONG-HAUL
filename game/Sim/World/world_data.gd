class_name WorldData
extends RefCounted
## Loads the authored world source (res://Data/World/*.json): projection,
## land polygon, relief anchors, places, corridors and road classes. Pure data;
## validation lives in RoadNetworkBuilder and the GUT suites.

const DIR: String = "res://Data/World/"
const REGIONS: Array[StringName] = [&"konkan", &"desh", &"marathwada", &"vidarbha", &"gujarat", &"southern"]
const SETTLEMENT_KINDS: Array[StringName] = [&"metro", &"city", &"town", &"village", &"port"]

var world: Dictionary = {}
var places_doc: Dictionary = {}
var corridors_doc: Dictionary = {}
var sites_doc: Dictionary = {}
var classes_doc: Dictionary = {}
var projection: GeoProjection
## id -> {id, lat, lon, elev_m, kind, region, name_key, pos: Vector2}
var places: Dictionary = {}
var place_order: Array[StringName] = []
var errors: PackedStringArray = []

## Fixed world-generation seed (user requirement, 2026-11-29: regenerated
## world files must be identical every time). world.json "gen_seed" is the
## one seed behind every procedural choice in world generation: corridor
## meanders, ghat hairpins, local and village roads (RoadNetworkBuilder),
## detail terrain noise, vegetation and building scatter (TileBuilder). The
## macro relief compiler (tools/world/build_relief.gd) uses no randomness at
## all. Nothing in world generation reads the clock, the global RNG or the
## career seed. SHIPPED_GEN_SEED is the shipped world; derived streams are
## `base ^ seed_salt(seed)` with seed_salt(SHIPPED_GEN_SEED) == 0, so the
## shipped seed reproduces the Stage 2 world bit for bit and any other seed
## regenerates a different, equally deterministic world.
const SHIPPED_GEN_SEED: int = 7

static var _cached: WorldData = null


## Shared, read-only instance (the source files never change at runtime).
static func shared() -> WorldData:
	if _cached == null:
		_cached = WorldData.load_from(DIR)
	return _cached


static func load_from(dir: String) -> WorldData:
	var d: WorldData = WorldData.new()
	d.world = _read_json(dir + "world.json", d.errors)
	d.places_doc = _read_json(dir + "places.json", d.errors)
	d.corridors_doc = _read_json(dir + "corridors.json", d.errors)
	d.classes_doc = _read_json(dir + "road_classes.json", d.errors)
	d.sites_doc = _read_json(dir + "sites.json", d.errors)
	d.projection = GeoProjection.from_dict(d.world.get("projection", {}))
	var cols: Array = d.places_doc.get("columns", [])
	for row: Variant in d.places_doc.get("places", []):
		var r: Array = row
		if r.size() != cols.size():
			d.errors.append("places.json: row %s has %d columns, expected %d" % [str(r), r.size(), cols.size()])
			continue
		var id: StringName = StringName(str(r[0]))
		if d.places.has(id):
			d.errors.append("places.json: duplicate id %s" % id)
			continue
		var lat: float = float(r[1])
		var lon: float = float(r[2])
		var region: StringName = StringName(str(r[5]))
		if not REGIONS.has(region):
			d.errors.append("places.json: %s has unknown region %s" % [id, region])
		d.places[id] = {
			"id": id, "lat": lat, "lon": lon, "elev_m": float(r[3]), "kind": StringName(str(r[4])),
			"region": region, "name_key": StringName(str(r[6])), "pos": d.projection.to_game(lat, lon),
		}
		d.place_order.append(id)
	d._validate_refs()
	return d


const SITE_KINDS: Array[StringName] = [&"depot_plot", &"dealership", &"workshop", &"weighbridge", &"transport_nagar", &"vishram_ghar", &"freight_site", &"landmark"]


## Cross-file reference checks (corridor legs, sites, classes, ghats).
func _validate_refs() -> void:
	var ghats: Dictionary = corridors_doc.get("ghats", {})
	for cv: Variant in corridors_doc.get("corridors", []):
		var c: Dictionary = cv
		if road_class(StringName(str(c.get("class", "")))).is_empty():
			errors.append("corridors.json: %s has unknown class %s" % [c.get("id", "?"), c.get("class", "")])
		for leg: Variant in c.get("legs", []):
			var l: Array = leg
			for i: int in 2:
				if not places.has(StringName(str(l[i]))):
					errors.append("corridors.json: %s references unknown place %s" % [c.get("id", "?"), l[i]])
			var ov: Dictionary = l[2] if l.size() > 2 else {}
			if ov.has("ghat") and not ghats.has(str(ov["ghat"])):
				errors.append("corridors.json: %s references unknown ghat %s" % [c.get("id", "?"), ov["ghat"]])
			if ov.has("class") and road_class(StringName(str(ov["class"]))).is_empty():
				errors.append("corridors.json: %s leg has unknown class %s" % [c.get("id", "?"), ov["class"]])
	for row: Variant in sites_doc.get("sites", []):
		var r: Array = row
		if r.size() != 3:
			errors.append("sites.json: malformed row %s" % str(r))
			continue
		if not SITE_KINDS.has(StringName(str(r[0]))):
			errors.append("sites.json: unknown kind %s" % r[0])
		if not places.has(StringName(str(r[1]))):
			errors.append("sites.json: unknown place %s" % r[1])


static func _read_json(path: String, errs: PackedStringArray) -> Dictionary:
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		errs.append("cannot open %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if not (parsed is Dictionary):
		errs.append("%s is not a JSON object" % path)
		return {}
	return parsed


func gen_seed() -> int:
	return int(world.get("gen_seed", SHIPPED_GEN_SEED))


## Per-world salt XORed into every derived generation stream.
static func seed_salt(seed_value: int) -> int:
	return ((seed_value - SHIPPED_GEN_SEED) * 0x9E3779B1) & 0x7fffffff


func road_classes() -> Dictionary:
	return classes_doc.get("classes", {})


func road_class(id: StringName) -> Dictionary:
	return road_classes().get(String(id), {})


func poi_rules() -> Dictionary:
	return classes_doc.get("poi_rules", {})


func traffic_mix() -> Dictionary:
	return classes_doc.get("traffic_mix", {})


func is_settlement(id: StringName) -> bool:
	return places.has(id) and SETTLEMENT_KINDS.has(StringName(places[id]["kind"]))


func region_index(region: StringName) -> int:
	return REGIONS.find(region)


## Land polygon in game coordinates.
func land_polygon() -> PackedVector2Array:
	return _poly(world.get("land_polygon", []))


func salt_flat_polygons() -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for sf: Variant in world.get("salt_flats", []):
		out.append(_poly((sf as Dictionary).get("polygon", [])))
	return out


func _poly(pts: Array) -> PackedVector2Array:
	var out: PackedVector2Array = []
	for p: Variant in pts:
		var a: Array = p
		out.append(projection.to_game(float(a[0]), float(a[1])))
	return out


## Game-space bounds of the authored map (Rect2 in x/z).
func bounds() -> Rect2:
	var b: Dictionary = world.get("bounds_deg", {})
	var nw: Vector2 = projection.to_game(float(b.get("lat_max", 23.8)), float(b.get("lon_min", 68.6)))
	var se: Vector2 = projection.to_game(float(b.get("lat_min", 15.0)), float(b.get("lon_max", 79.8)))
	return Rect2(nw, se - nw)
