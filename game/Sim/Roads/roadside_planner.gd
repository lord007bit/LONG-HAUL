class_name RoadsidePlanner
extends RefCounted
## Places roadside POIs on a compiled RoadNetwork, deterministically.
##   * tolls / dhabas / fuel: every N real km along each corridor, on the
##     road classes listed in road_classes.json "poi_rules"; never on ghat
##     legs, never within min_gap of a junction or another POI of that kind;
##   * Tier-A sites from sites.json, snapped to roads near their settlement.
## Pure Sim code: no Nodes, no RNG (positions derive from data only).

const SETBACK_M: float = 22.0
const SITE_FIRST_M: float = 140.0
const SITE_STEP_M: float = 110.0
const SHIFT_REAL_KM: float = 6.0
const SHIFT_TRIES: int = 10
const SHORT_CORRIDOR_FRACTION: float = 0.35
## Names cycle through fictional pools (MasterText MAP_POI_*).
const DHABA_NAMES: int = 16
const FUEL_BRANDS: Array[StringName] = [&"MAP_POI_FUEL_BHARATJYOT", &"MAP_POI_FUEL_SURYA", &"MAP_POI_FUEL_NARMADA"]

var data: WorldData
var net: RoadNetwork
var rules: Dictionary
var warnings: PackedStringArray = []
var _out: Array[RoadPoi] = []


func _init(world_data: WorldData, network: RoadNetwork) -> void:
	data = world_data
	net = network
	rules = data.poi_rules()


func plan() -> Array[RoadPoi]:
	_out.clear()
	for cid: StringName in net.corridor_ids():
		_place_along(cid, RoadPoi.KIND_TOLL, "toll")
		_place_along(cid, RoadPoi.KIND_DHABA, "dhaba")
		_place_along(cid, RoadPoi.KIND_FUEL, "fuel")
	_place_sites()
	for i: int in _out.size():
		_out[i].id = i
	return _out


func _place_along(cid: StringName, kind: StringName, rule: String) -> void:
	var classes: Array = rules.get("%s_classes" % rule, [])
	var spacing: float = float(rules.get("%s_spacing_real_km" % rule, 150.0))
	var first: float = float(rules.get("%s_first_offset_real_km" % rule, 30.0))
	var segs: Array[RoadSegment] = []
	for seg: RoadSegment in net.corridor_segments(cid):
		if classes.has(String(seg.cls)):
			segs.append(seg)
	if segs.is_empty():
		return
	var total: float = 0.0
	for seg: RoadSegment in segs:
		total += seg.real_km
	var before: int = _out.size()
	var target: float = first
	while target < total - first * 0.5:
		var placed: bool = false
		for t: int in SHIFT_TRIES:
			var mark: float = target + SHIFT_REAL_KM * t
			if mark >= total:
				break
			if _try_place(kind, segs, mark):
				placed = true
				target = mark
				break
		if not placed:
			warnings.append("%s: no valid %s spot near %.0f real km" % [cid, kind, target])
		target += spacing
	# A tolled corridor shorter than the spacing still gets one plaza
	# (e.g. the Mumbai-Pune Expressway).
	if kind == RoadPoi.KIND_TOLL and _out.size() == before and total >= spacing * SHORT_CORRIDOR_FRACTION:
		for t2: int in SHIFT_TRIES:
			if _try_place(kind, segs, total * 0.5 + SHIFT_REAL_KM * t2 * (1.0 if t2 % 2 == 0 else -1.0)):
				break
	if kind == RoadPoi.KIND_TOLL and _out.size() > before:
		var share: float = total / float(_out.size() - before)
		for i: int in range(before, _out.size()):
			_out[i].charge_real_km = share


func _try_place(kind: StringName, segs: Array[RoadSegment], mark: float) -> bool:
	var acc: float = 0.0
	for seg: RoadSegment in segs:
		if mark > acc + seg.real_km:
			acc += seg.real_km
			continue
		if seg.ghat != &"" or seg.real_km <= 0.0:
			return false
		var s: float = (mark - acc) / seg.real_km * seg.length
		var gap: float = float(rules.get("min_gap_game_m", 400.0))
		if s < gap * 0.5 or s > seg.length - gap * 0.5:
			return false
		var p: Vector2 = seg.point_at(s)
		if kind == RoadPoi.KIND_TOLL and _in_settlement(p):
			return false
		for o: RoadPoi in _out:
			if o.kind == kind and o.pos.distance_to(p) < gap:
				return false
		var side: int = 0
		if not RoadPoi.SPANNING.has(kind):
			side = 1 if (_count(kind) % 2) == 0 else -1
		var poi: RoadPoi = _make(kind, seg, s, side)
		poi.real_km_mark = mark
		poi.road_class = seg.cls
		poi.place_id = _nearest_place(p)
		match kind:
			RoadPoi.KIND_DHABA:
				poi.name_key = StringName("MAP_POI_DHABA_%02d" % (_count(kind) % DHABA_NAMES + 1))
			RoadPoi.KIND_FUEL:
				poi.name_key = FUEL_BRANDS[_count(kind) % FUEL_BRANDS.size()]
			_:
				poi.name_key = &"MAP_PIN_TOLL"
		_out.append(poi)
		return true
	return false


func _place_sites() -> void:
	var doc: Dictionary = data.sites_doc
	var per_place: Dictionary = {}
	for row: Variant in doc.get("sites", []):
		var r: Array = row
		var kind: StringName = StringName(str(r[0]))
		var place: StringName = StringName(str(r[1]))
		var node: RoadNode = net.node(place)
		if node == null or node.segments.is_empty():
			warnings.append("site %s at %s: place has no road node" % [kind, place])
			continue
		var k: int = int(per_place.get(place, 0))
		per_place[place] = k + 1
		# Prefer town streets (urban roads around the centre), then corridors.
		var cand: Array[int] = []
		for sid: int in node.segments:
			if net.segments[sid].is_local:
				cand.append(sid)
		for sid: int in node.segments:
			if not net.segments[sid].is_local and net.segments[sid].ghat == &"":
				cand.append(sid)
		if cand.is_empty():
			cand.append(node.segments[0])
		var sid2: int = cand[k % cand.size()]
		var seg: RoadSegment = net.segments[sid2]
		var dist: float = SITE_FIRST_M + SITE_STEP_M * float(k / cand.size())
		dist = minf(dist, seg.length * 0.8)
		var s: float = dist if seg.a == node.id else seg.length - dist
		var side: int = 0 if RoadPoi.SPANNING.has(kind) else (1 if k % 2 == 0 else -1)
		var poi: RoadPoi = _make(kind, seg, s, side)
		poi.place_id = place
		poi.name_key = StringName(str(r[2]))
		_out.append(poi)


func _make(kind: StringName, seg: RoadSegment, s: float, side: int) -> RoadPoi:
	var poi: RoadPoi = RoadPoi.new()
	poi.kind = kind
	poi.segment = seg.id
	poi.s = s
	poi.side = side
	var off: float = 0.0 if side == 0 else float(side) * (seg.half_width() + SETBACK_M)
	poi.pos = seg.point_at(s) + seg.left_at(s) * off
	poi.height = seg.height_at_s(s)
	return poi


func _count(kind: StringName) -> int:
	var n: int = 0
	for o: RoadPoi in _out:
		if o.kind == kind:
			n += 1
	return n


func _in_settlement(p: Vector2) -> bool:
	for id: StringName in data.place_order:
		var pl: Dictionary = data.places[id]
		var kind: StringName = StringName(pl["kind"])
		var r: float = 1200.0 if kind == &"metro" else (700.0 if kind == &"city" else (400.0 if kind == &"town" else 0.0))
		if r > 0.0 and (pl["pos"] as Vector2).distance_to(p) < r:
			return true
	return false


func _nearest_place(p: Vector2) -> StringName:
	var best: StringName = &""
	var bd: float = INF
	for id: StringName in data.place_order:
		if not data.is_settlement(id):
			continue
		var d: float = (data.places[id]["pos"] as Vector2).distance_to(p)
		if d < bd:
			bd = d
			best = id
	return best
