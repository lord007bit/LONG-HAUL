class_name RoadNetworkBuilder
extends RefCounted
## Compiles the authored corridors (Data/World/corridors.json) into a
## RoadNetwork (world-geography §7 "world compiler"). Deterministic: no
## randomness except hash-seeded noise from stable ids.
##
## Steps: 1 place nodes + heights from the macro relief; 2 corridor legs as
## meandering curves (ghat legs as sweeping curves or hairpin switchbacks long
## enough for their grade limit); 3 local roads (town radials, metro rings,
## village links); 4 at-grade crossings found and split; 5 grade-limited
## height profiles pinned at the nodes; 6 economic (real-equivalent) km.

const STEP: float = 10.0
const VILLAGE_SPACING: float = 2800.0
## Crossing roads closer than this in height meet at grade; otherwise one
## passes over the other (grade separation, no junction).
const AT_GRADE_MAX_DH: float = 4.0
const MIN_SPLIT_GAP: float = 40.0
const CROSSING_BUMP: float = 300.0
## Real-equivalent scale of local roads (world-geography §2.1: town cores are
## shown at about 1:4-1:6, countryside at 1:20+).
const TOWN_STREET_SCALE: float = 5.0
const VILLAGE_ROAD_SCALE: float = 20.0
const LOCAL_SPEC: Dictionary = {
	&"metro": {"radials": 3, "len": 800.0, "cls": &"urban4", "ring": 700.0},
	&"city": {"radials": 3, "len": 450.0, "cls": &"urban4", "ring": 0.0},
	&"port": {"radials": 2, "len": 450.0, "cls": &"urban4", "ring": 0.0},
	&"town": {"radials": 2, "len": 350.0, "cls": &"sh2", "ring": 0.0},
}

var data: WorldData
var relief: MacroRelief
var net: RoadNetwork
var warnings: PackedStringArray = []
var _protos: Array[Dictionary] = []
var _village_count: int = 0
## Crossing candidates [proto1, s1, proto2, s2, point]; resolved after the
## profiles exist (at grade or overpass).
var _candidates: Array = []


func _init(p_data: WorldData, p_relief: MacroRelief) -> void:
	data = p_data
	relief = p_relief


func build() -> RoadNetwork:
	net = RoadNetwork.new()
	_protos.clear()
	_build_corridor_protos()
	_build_local_protos()
	_find_crossings()
	_profiles()
	_split_into_segments()
	_assign_real_km()
	net.build_index()
	var planner: RoadsidePlanner = RoadsidePlanner.new(data, net)
	net.pois = planner.plan()
	warnings.append_array(planner.warnings)
	net.build_warnings = warnings
	return net


# ------------------------------------------------------------------ helpers

static func noise1(seed_value: int, i: int) -> float:
	var x: int = (seed_value * 374761393 + i * 668265263) & 0x7fffffff
	x = ((x ^ (x >> 13)) * 1274126177) & 0x7fffffff
	x = (x ^ (x >> 16)) & 0x7fffffff
	return float(x) / float(0x7fffffff) * 2.0 - 1.0


static func seed_of(text: String) -> int:
	return text.hash() & 0x7fffffff


## Stream seed for a stable id under this world's fixed gen seed (WorldData).
func _seed(text: String) -> int:
	return seed_of(text) ^ WorldData.seed_salt(data.gen_seed())


func _add_node(key: StringName, pos: Vector2, kind: StringName, place_id: StringName = &"") -> RoadNode:
	if net.node_by_key.has(key):
		return net.node_by_key[key]
	var n: RoadNode = RoadNode.new()
	n.id = net.nodes.size()
	n.key = key
	n.pos = pos
	n.kind = kind
	n.place_id = place_id
	n.height = _ground(pos)
	net.nodes.append(n)
	net.node_by_key[key] = n
	return n


## Smoothed macro height (game metres), never below the coast.
func _ground(p: Vector2) -> float:
	var h: float = 0.0
	for o: Vector2 in [Vector2.ZERO, Vector2(80, 0), Vector2(-80, 0), Vector2(0, 80), Vector2(0, -80)]:
		h += relief.height_at(p + o)
	return maxf(h / 5.0, 2.0)


static func resample(pts: PackedVector2Array, step: float) -> PackedVector2Array:
	var out: PackedVector2Array = [pts[0]]
	var carry: float = 0.0
	for i: int in range(pts.size() - 1):
		var p0: Vector2 = pts[i]
		var p1: Vector2 = pts[i + 1]
		var d: float = p0.distance_to(p1)
		if d <= 0.0:
			continue
		var t: float = step - carry
		while t <= d:
			out.append(p0.lerp(p1, t / d))
			t += step
		carry = d - (t - step)
	if out[out.size() - 1].distance_to(pts[pts.size() - 1]) > step * 0.3:
		out.append(pts[pts.size() - 1])
	else:
		out[out.size() - 1] = pts[pts.size() - 1]
	return out


static func catmull(ctrl: PackedVector2Array, per_seg: int) -> PackedVector2Array:
	var out: PackedVector2Array = []
	var n: int = ctrl.size()
	for i: int in range(n - 1):
		var p0: Vector2 = ctrl[maxi(i - 1, 0)] if i > 0 else ctrl[0] * 2.0 - ctrl[1]
		var p1: Vector2 = ctrl[i]
		var p2: Vector2 = ctrl[i + 1]
		var p3: Vector2 = ctrl[i + 2] if i + 2 < n else ctrl[n - 1] * 2.0 - ctrl[n - 2]
		for k: int in per_seg:
			var t: float = float(k) / per_seg
			var t2: float = t * t
			var t3: float = t2 * t
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	out.append(ctrl[n - 1])
	return out


static func chaikin(pts: PackedVector2Array, iterations: int) -> PackedVector2Array:
	var cur: PackedVector2Array = pts
	for _it: int in iterations:
		var nxt: PackedVector2Array = [cur[0]]
		for i: int in range(cur.size() - 1):
			nxt.append(cur[i].lerp(cur[i + 1], 0.25))
			nxt.append(cur[i].lerp(cur[i + 1], 0.75))
		nxt.append(cur[cur.size() - 1])
		cur = nxt
	return cur


static func poly_length(pts: PackedVector2Array) -> float:
	var l: float = 0.0
	for i: int in range(pts.size() - 1):
		l += pts[i].distance_to(pts[i + 1])
	return l


# ------------------------------------------------------- 1-2 corridors

func _build_corridor_protos() -> void:
	var ghats: Dictionary = data.corridors_doc.get("ghats", {})
	var pair_count: Dictionary = {}
	for cv: Variant in data.corridors_doc.get("corridors", []):
		var c: Dictionary = cv
		var cid: StringName = StringName(str(c.get("id", "")))
		var legs: Array = c.get("legs", [])
		for li: int in legs.size():
			var leg: Array = legs[li]
			var a_id: StringName = StringName(str(leg[0]))
			var b_id: StringName = StringName(str(leg[1]))
			var ov: Dictionary = leg[2] if leg.size() > 2 else {}
			if not data.places.has(a_id) or not data.places.has(b_id):
				warnings.append("corridor %s leg %d: unknown place %s/%s" % [cid, li, a_id, b_id])
				continue
			var cls: StringName = StringName(str(ov.get("class", c.get("class", "nh2"))))
			if data.road_class(cls).is_empty():
				warnings.append("corridor %s leg %d: unknown class %s" % [cid, li, cls])
				continue
			var na: RoadNode = _add_node(a_id, data.places[a_id]["pos"], StringName(data.places[a_id]["kind"]), a_id)
			var nb: RoadNode = _add_node(b_id, data.places[b_id]["pos"], StringName(data.places[b_id]["kind"]), b_id)
			var pair: String = "%s|%s" % [mini(na.id, nb.id), maxi(na.id, nb.id)]
			var parallel: int = int(pair_count.get(pair, 0))
			pair_count[pair] = parallel + 1
			var ghat: StringName = StringName(str(ov.get("ghat", "")))
			if ghat != &"":
				# Ghat crests that are bare waypoints (no town terrain to match)
				# keep their authored climb: the smoothed relief would otherwise
				# shave a narrow pass such as Kashedi flat.
				# The crest is lifted to keep the authored climb above the foot.
				var ea: float = float(data.places[a_id]["elev_m"])
				var eb: float = float(data.places[b_id]["elev_m"])
				var crest: RoadNode = nb if eb > ea else na
				var foot: RoadNode = na if eb > ea else nb
				if crest.kind == &"waypoint":
					crest.height = maxf(crest.height, foot.height + data.projection.game_height(absf(eb - ea)))
			var seed_value: int = _seed("%s/%d" % [cid, li])
			var pts: PackedVector2Array
			if ghat != &"" and ghats.has(String(ghat)):
				pts = _ghat_curve(na, nb, ghats[String(ghat)], seed_value, parallel)
			else:
				pts = _meander_curve(na.pos, nb.pos, cls, seed_value, parallel)
			_protos.append({
				"pts": pts, "a": na.id, "b": nb.id, "corridor": cid, "leg": li, "cls": cls,
				"nh": str(ov.get("nh", c.get("nh", ""))), "label": StringName(str(c.get("label_key", ""))),
				"ghat": ghat, "ghat_key": StringName(str((ghats.get(String(ghat), {}) as Dictionary).get("name_key", ""))),
				"local": false, "splits": [], "corridor_real_km": float(c.get("real_km", 0.0)),
				"bridge": bool(ov.get("bridge", false)),
			})


const WIGGLE: Dictionary = {&"expressway": 0.35, &"nh6": 0.8, &"nh4": 1.0, &"nh2": 1.3, &"sh2": 1.5, &"urban4": 0.6, &"village": 1.8}


func _meander_curve(pa: Vector2, pb: Vector2, cls: StringName, seed_value: int, parallel: int) -> PackedVector2Array:
	var d: float = pa.distance_to(pb)
	var u: Vector2 = (pb - pa) / maxf(d, 0.001)
	var v: Vector2 = Vector2(-u.y, u.x)
	var k: int = clampi(int(d / 700.0), 1, 80)
	var amp: float = minf(d * 0.06, 220.0) * float(WIGGLE.get(cls, 1.0))
	var bias: float = 260.0 * parallel * (1.0 if parallel % 2 == 1 else -1.0)
	var ctrl: PackedVector2Array = [pa]
	for i: int in range(1, k + 1):
		var t: float = float(i) / (k + 1)
		var off: float = (amp * noise1(seed_value, i) + bias) * sin(PI * t)
		ctrl.append(pa.lerp(pb, t) + v * off)
	ctrl.append(pb)
	return resample(catmull(ctrl, 12), STEP)


func _ghat_curve(na: RoadNode, nb: RoadNode, spec: Dictionary, seed_value: int, parallel: int) -> PackedVector2Array:
	var d: float = na.pos.distance_to(nb.pos)
	var dh: float = absf(nb.height - na.height)
	var g: float = float(spec.get("max_grade", 0.07))
	# Eased profile: the steepest grade is ~1.2x the average.
	var target: float = dh / g * 1.2
	if target <= d * 1.12:
		return _meander_curve(na.pos, nb.pos, &"nh2", seed_value, parallel)
	var u: Vector2 = (nb.pos - na.pos) / d
	var v: Vector2 = Vector2(-u.y, u.x)
	var avoid: Array[PackedVector2Array] = []
	if parallel > 0:
		for pr: Dictionary in _protos:
			var pa_id: int = int(pr["a"])
			var pb_id: int = int(pr["b"])
			if (pa_id == na.id and pb_id == nb.id) or (pa_id == nb.id and pb_id == na.id):
				avoid.append(pr["pts"])
	if str(spec.get("style", "hairpin")) == "sweeping" and avoid.is_empty():
		var halfwaves: int = maxi(2, roundi(d / 350.0))
		var lo: float = 0.0
		var hi: float = d * 0.45
		var best: PackedVector2Array = []
		for _it: int in 30:
			var amp: float = (lo + hi) * 0.5
			var pts: PackedVector2Array = []
			for i: int in 401:
				var t: float = i / 400.0
				pts.append(na.pos + u * (d * t) + v * (amp * sin(PI * halfwaves * t)))
			best = pts
			if poly_length(pts) < target:
				lo = amp
			else:
				hi = amp
		if poly_length(best) >= target * 0.97:
			return resample(best, STEP)
	# A parallel ghat road (old road beside a new one) moves its switchback
	# band sideways until it clears the first road by PARALLEL_CLEARANCE.
	var out: PackedVector2Array = []
	# Attempts alternate sides of the first road with a growing offset, so
	# the band stays as close (and the old road as steep) as clearance allows.
	for attempt: int in 16:
		var side_sign: float = 1.0 if attempt % 2 == 0 else -1.0
		out = _hairpins(na.pos, u, v, d, target, seed_value, parallel, 60.0 * float(attempt / 2), side_sign)
		if avoid.is_empty() or _clearance(out, avoid, na.pos, nb.pos) >= PARALLEL_CLEARANCE:
			break
		if attempt == 15:
			warnings.append("ghat %s-%s: parallel road clearance not met (%.0f m)" % [na.key, nb.key, _clearance(out, avoid, na.pos, nb.pos)])
	return out


const PARALLEL_CLEARANCE: float = 60.0


## Smallest distance from `pts` to any polyline in `others`, ignoring points
## within 150 m of the shared end nodes (where the roads meet anyway).
static func _clearance(pts: PackedVector2Array, others: Array[PackedVector2Array], pa: Vector2, pb: Vector2) -> float:
	var best: float = INF
	for i: int in range(0, pts.size(), 2):
		var p: Vector2 = pts[i]
		if p.distance_to(pa) < 150.0 or p.distance_to(pb) < 150.0:
			continue
		for o: PackedVector2Array in others:
			for j: int in range(0, o.size() - 1, 2):
				best = minf(best, p.distance_to(o[j]))
	return best


func _hairpins(pa: Vector2, u: Vector2, v: Vector2, d: float, target: float, seed_value: int, parallel: int, extra_shift: float = 0.0, side_sign: float = 1.0) -> PackedVector2Array:
	var n: int = 1
	var w: float = 0.0
	while true:
		w = (target - d) / n
		if w <= 520.0 or d / (n + 1) < 70.0:
			break
		n += 1
	var pts: PackedVector2Array = []
	for _iter: int in 4:
		pts = _hairpin_points(pa, u, v, d, n, w, seed_value, parallel, extra_shift, side_sign)
		var l: float = poly_length(pts)
		if absf(l - target) < target * 0.03:
			break
		w = maxf(w * (1.0 + (target - l) / maxf(n * w, 1.0)), 40.0)
	return resample(pts, STEP)


func _hairpin_points(pa: Vector2, u: Vector2, v: Vector2, d: float, n: int, w: float, seed_value: int, parallel: int, extra_shift: float = 0.0, side_sign: float = 1.0) -> PackedVector2Array:
	var raw: PackedVector2Array = [pa]
	var spacing: float = d / (n + 1)
	var shift: float = w * 0.15 * noise1(seed_value, 7)
	# A second road between the same places (old ghat road beside a new one)
	# gets its own switchback band beside the first.
	if parallel > 0:
		shift += (w * 0.5 + 160.0 + extra_shift) * (1.0 if parallel % 2 == 1 else -1.0) * side_sign
	for k: int in n:
		var uk: float = spacing * (k + 1)
		var s: float = -1.0 if k % 2 == 0 else 1.0
		var start: Vector2 = pa + u * uk + v * (s * w * 0.5 + shift)
		var end: Vector2 = pa + u * uk + v * (-s * w * 0.5 + shift)
		raw.append(start)
		# Slight lateral bow so legs are not ruler-straight.
		raw.append(start.lerp(end, 0.5) + u * (spacing * 0.12 * noise1(seed_value, k)))
		raw.append(end)
		if k < n - 1:
			# Hairpin: half circle to the next leg.
			var r: float = spacing * 0.5
			var centre: Vector2 = end + u * r
			for j: int in range(1, 6):
				var ang: float = PI * j / 6.0
				raw.append(centre - u * (r * cos(ang)) + v * (-s * r * sin(ang) * 0.6))
	raw.append(pa + u * d)
	return chaikin(raw, 3)


# ------------------------------------------------------------- 3 local roads

func _build_local_protos() -> void:
	# Town radials and metro rings.
	for id: StringName in data.place_order:
		if not net.node_by_key.has(id):
			continue
		var pl: Dictionary = data.places[id]
		var kind: StringName = StringName(pl["kind"])
		if not LOCAL_SPEC.has(kind):
			continue
		var spec: Dictionary = LOCAL_SPEC[kind]
		var centre: RoadNode = net.node_by_key[id]
		var used: Array[float] = []
		for pr: Dictionary in _protos:
			if int(pr["a"]) == centre.id:
				var pts: PackedVector2Array = pr["pts"]
				used.append((pts[mini(20, pts.size() - 1)] - centre.pos).angle())
			elif int(pr["b"]) == centre.id:
				var pts2: PackedVector2Array = pr["pts"]
				used.append((pts2[maxi(pts2.size() - 21, 0)] - centre.pos).angle())
		var seed_value: int = _seed("local/%s" % id)
		var count: int = int(spec["radials"])
		var made: int = 0
		for k: int in count * 3:
			if made >= count:
				break
			var ang: float = TAU * (float(k) / (count * 3)) + 0.4 * noise1(seed_value, k)
			var ok: bool = true
			for a: float in used:
				if absf(angle_difference(a, ang)) < deg_to_rad(40.0):
					ok = false
					break
			if not ok:
				continue
			var end: Vector2 = centre.pos + Vector2.from_angle(ang) * float(spec["len"])
			if not relief.is_land(end):
				continue
			var street: PackedVector2Array = _meander_curve(centre.pos, end, &"village", seed_value + k, 0)
			if not _local_ok(street):
				continue
			used.append(ang)
			made += 1
			var nb: RoadNode = _add_node(StringName("%s_st%d" % [id, made]), end, &"street_end")
			_add_local_proto(centre.id, nb.id, street, StringName(spec["cls"]), &"town", TOWN_STREET_SCALE)
		var ring_r: float = float(spec["ring"])
		if ring_r > 0.0:
			var corners: PackedVector2Array = []
			for k: int in 8:
				corners.append(centre.pos + Vector2.from_angle(TAU * k / 8.0 + 0.2) * ring_r * (1.0 + 0.12 * noise1(seed_value, 40 + k)))
			for k: int in 8:
				var q0: Vector2 = corners[k]
				var q1: Vector2 = corners[(k + 1) % 8]
				var mid: Vector2 = q0.lerp(q1, 0.5) + (q0.lerp(q1, 0.5) - centre.pos).normalized() * ring_r * 0.08
				var ring_pts: PackedVector2Array = resample(PackedVector2Array([q0, mid, q1]), STEP)
				if not _local_ok(ring_pts):
					continue
				# Corner nodes are created only for legs that exist (no orphans).
				var c0: RoadNode = _add_node(StringName("%s_ring%d" % [id, k]), q0, &"ring")
				var c1: RoadNode = _add_node(StringName("%s_ring%d" % [id, (k + 1) % 8]), q1, &"ring")
				_add_local_proto(c0.id, c1.id, ring_pts, &"urban4", &"town", TOWN_STREET_SCALE)
	# Village links off the main corridors.
	var corridor_protos: Array[Dictionary] = []
	for pr: Dictionary in _protos:
		if not bool(pr["local"]) and StringName(pr["cls"]) in [&"nh6", &"nh4", &"nh2", &"sh2"] and StringName(pr["ghat"]) == &"":
			corridor_protos.append(pr)
	for pr: Dictionary in corridor_protos:
		var pts: PackedVector2Array = pr["pts"]
		var cum: PackedFloat32Array = _cum(pts)
		var length: float = cum[cum.size() - 1]
		var seed_value: int = _seed("village/%s/%d" % [pr["corridor"], pr["leg"]])
		var s: float = VILLAGE_SPACING * (0.35 + 0.3 * absf(noise1(seed_value, 1)))
		var side: float = 1.0 if noise1(seed_value, 2) > 0.0 else -1.0
		var k: int = 0
		while s < length - 800.0:
			k += 1
			var idx: int = clampi(cum.bsearch(s), 1, pts.size() - 2)
			var p: Vector2 = pts[idx]
			var t: Vector2 = (pts[mini(idx + 1, pts.size() - 1)] - pts[maxi(idx - 1, 0)]).normalized()
			var left: Vector2 = Vector2(t.y, -t.x)
			var off: float = 450.0 + 350.0 * absf(noise1(seed_value, 10 + k))
			var end: Vector2 = p + left * side * off + t * (150.0 * noise1(seed_value, 30 + k))
			var lane: PackedVector2Array = _meander_curve(p, end, &"village", seed_value + k, 0)
			if s > 600.0 and relief.is_land(end) and not _near_place(end, 900.0) and _local_ok(lane):
				var vkey: StringName = StringName("v%d" % _village_count)
				_village_count += 1
				var attach: RoadNode = _add_node(StringName("%s_a" % vkey), p, &"village_link")
				var vn: RoadNode = _add_node(vkey, end, &"village_proc")
				(pr["splits"] as Array).append([cum[idx], attach.id])
				_add_local_proto(attach.id, vn.id, lane, &"village", &"village", VILLAGE_ROAD_SCALE)
			side = -side
			s += VILLAGE_SPACING * (0.8 + 0.4 * absf(noise1(seed_value, 50 + k)))


func _near_place(p: Vector2, r: float) -> bool:
	for id: StringName in data.place_order:
		if data.is_settlement(id) and (data.places[id]["pos"] as Vector2).distance_to(p) < r:
			return true
	return false


## Local roads stay on land and keep clear of ghat legs (a street cannot
## cross a hairpin stack at grade, and is not worth a bridge).
func _local_ok(pts: PackedVector2Array) -> bool:
	for i: int in range(0, pts.size(), 5):
		if not relief.is_land(pts[i]):
			return false
	if not relief.is_land(pts[pts.size() - 1]):
		return false
	var box: Rect2 = Rect2(pts[0], Vector2.ZERO)
	for p: Vector2 in pts:
		box = box.expand(p)
	box = box.grow(LOCAL_GHAT_CLEARANCE)
	for pr: Dictionary in _protos:
		if bool(pr["local"]) or StringName(pr["ghat"]) == &"":
			continue
		if not box.intersects(_proto_box(pr)):
			continue
		var gp: PackedVector2Array = pr["pts"]
		for i: int in range(0, pts.size(), 2):
			for j: int in range(0, gp.size(), 2):
				if pts[i].distance_squared_to(gp[j]) < LOCAL_GHAT_CLEARANCE * LOCAL_GHAT_CLEARANCE:
					return false
	return true


const LOCAL_GHAT_CLEARANCE: float = 40.0


func _proto_box(pr: Dictionary) -> Rect2:
	if pr.has("_box"):
		return pr["_box"]
	var gp: PackedVector2Array = pr["pts"]
	var box: Rect2 = Rect2(gp[0], Vector2.ZERO)
	for p: Vector2 in gp:
		box = box.expand(p)
	pr["_box"] = box
	return box


func _add_local_proto(a: int, b: int, pts: PackedVector2Array, cls: StringName, corridor: StringName, scale: float) -> void:
	_protos.append({
		"pts": pts, "a": a, "b": b, "corridor": corridor, "leg": _protos.size(), "cls": cls, "nh": "",
		"label": &"", "ghat": &"", "ghat_key": &"", "local": true, "splits": [], "corridor_real_km": 0.0,
		"econ_scale": scale,
	})


func village_count() -> int:
	return _village_count


# ------------------------------------------------------------- 4 crossings

func _cum(pts: PackedVector2Array) -> PackedFloat32Array:
	var c: PackedFloat32Array = []
	c.resize(pts.size())
	var acc: float = 0.0
	for i: int in pts.size():
		if i > 0:
			acc += pts[i].distance_to(pts[i - 1])
		c[i] = acc
	return c


func _split_ok(pr: Dictionary, s: float) -> bool:
	var length: float = (pr["cum"] as PackedFloat32Array)[(pr["cum"] as PackedFloat32Array).size() - 1]
	if s < MIN_SPLIT_GAP or s > length - MIN_SPLIT_GAP:
		return false
	for sp: Variant in pr["splits"]:
		if absf(float((sp as Array)[0]) - s) < MIN_SPLIT_GAP:
			return false
	return true


func _find_crossings() -> void:
	var cell: float = 200.0
	var grid: Dictionary = {}
	for pi: int in _protos.size():
		var pr: Dictionary = _protos[pi]
		pr["cum"] = _cum(pr["pts"])
		var pts: PackedVector2Array = pr["pts"]
		for i: int in range(pts.size() - 1):
			var k: Vector2i = Vector2i(floori((pts[i].x + pts[i + 1].x) * 0.5 / cell), floori((pts[i].y + pts[i + 1].y) * 0.5 / cell))
			if not grid.has(k):
				grid[k] = []
			(grid[k] as Array).append(Vector2i(pi, i))
	var found: Array = []
	var keys: Array = grid.keys()
	keys.sort()
	for kv: Variant in keys:
		var k: Vector2i = kv
		var here: Array = grid[k]
		var cand: Array = []
		for dz: int in range(-1, 2):
			for dx: int in range(-1, 2):
				var nk: Vector2i = k + Vector2i(dx, dz)
				if grid.has(nk):
					cand.append_array(grid[nk])
		for e1v: Variant in here:
			var e1: Vector2i = e1v
			for e2v: Variant in cand:
				var e2: Vector2i = e2v
				if e2.x <= e1.x:
					continue
				var p1: Dictionary = _protos[e1.x]
				var p2: Dictionary = _protos[e2.x]
				var a1: PackedVector2Array = p1["pts"]
				var a2: PackedVector2Array = p2["pts"]
				var hit: Variant = Geometry2D.segment_intersects_segment(a1[e1.y], a1[e1.y + 1], a2[e2.y], a2[e2.y + 1])
				if hit == null:
					continue
				found.append([e1.x, e1.y, e2.x, e2.y, hit])
	found.sort_custom(func(x: Array, y: Array) -> bool:
		return x[0] < y[0] or (x[0] == y[0] and (x[1] < y[1] or (x[1] == y[1] and (x[2] < y[2] or (x[2] == y[2] and x[3] < y[3]))))))
	for f: Array in found:
		if StringName(_protos[f[0]]["ghat"]) != &"" or StringName(_protos[f[2]]["ghat"]) != &"":
			net.overpasses += 1
			continue
		var p1: Dictionary = _protos[f[0]]
		var p2: Dictionary = _protos[f[2]]
		var hit: Vector2 = f[4]
		# Shared end node (roads meeting at a junction) is not a crossing.
		var shared_node: bool = false
		for na: int in [int(p1["a"]), int(p1["b"])]:
			if (na == int(p2["a"]) or na == int(p2["b"])) and net.nodes[na].pos.distance_to(hit) < 60.0:
				shared_node = true
		if shared_node:
			continue
		var pts1: PackedVector2Array = p1["pts"]
		var pts2: PackedVector2Array = p2["pts"]
		var s1: float = (p1["cum"] as PackedFloat32Array)[f[1]] + pts1[f[1]].distance_to(hit)
		var s2: float = (p2["cum"] as PackedFloat32Array)[f[3]] + pts2[f[3]].distance_to(hit)
		if not _split_ok(p1, s1) or not _split_ok(p2, s2):
			continue
		for cand: Variant in _candidates:
			var cd: Array = cand
			if (cd[4] as Vector2).distance_to(hit) < MIN_SPLIT_GAP:
				shared_node = true
		if shared_node:
			continue
		_candidates.append([f[0], s1, f[2], s2, hit])


# ------------------------------------------------------------- 5 profiles

func _profiles() -> void:
	# Order matters: corridors first, then corridor/corridor crossings, then
	# village attachment heights, then local roads, then crossings involving
	# local roads (which bump only the local road), so a corridor never moves
	# after something has been attached to it.
	for pr: Dictionary in _protos:
		if not bool(pr["local"]):
			_profile(pr)
	_resolve_crossings(false)
	for pr: Dictionary in _protos:
		if not bool(pr["local"]):
			for sp: Variant in pr["splits"]:
				var n: RoadNode = net.nodes[int((sp as Array)[1])]
				if n.kind == &"village_link":
					n.height = _h_at(pr, float((sp as Array)[0]))
	for pr: Dictionary in _protos:
		if bool(pr["local"]):
			# Dead ends (street ends, villages) take a height reachable at the
			# class grade limit from their attachment.
			var nb: RoadNode = net.nodes[int(pr["b"])]
			if nb.kind == &"street_end" or nb.kind == &"village_proc":
				var reach: float = float(data.road_class(StringName(pr["cls"])).get("max_grade", 0.07)) * poly_length(pr["pts"]) * 0.85
				var ha: float = net.nodes[int(pr["a"])].height
				nb.height = clampf(nb.height, ha - reach, ha + reach)
			_profile(pr)
	_resolve_crossings(true)


## Turns crossing candidates into at-grade junctions (heights within
## AT_GRADE_MAX_DH) or overpasses. with_local=false handles corridor pairs.
func _resolve_crossings(with_local: bool) -> void:
	for cand: Variant in _candidates:
		var cd: Array = cand
		var p1: Dictionary = _protos[int(cd[0])]
		var p2: Dictionary = _protos[int(cd[2])]
		var involves_local: bool = bool(p1["local"]) or bool(p2["local"])
		if involves_local != with_local:
			continue
		var s1: float = float(cd[1])
		var s2: float = float(cd[3])
		if not _split_ok(p1, s1) or not _split_ok(p2, s2):
			continue
		var h1: float = _h_at(p1, s1)
		var h2: float = _h_at(p2, s2)
		if absf(h1 - h2) > AT_GRADE_MAX_DH:
			net.overpasses += 1
			continue
		var xn: RoadNode = _add_node(StringName("x%d" % net.crossings), cd[4], &"crossing")
		net.crossings += 1
		if StringName(p1["cls"]) == &"expressway" or StringName(p2["cls"]) == &"expressway":
			xn.no_turn = true
			net.crossings_no_turn += 1
		var h: float
		if bool(p1["local"]) == bool(p2["local"]):
			h = (h1 + h2) * 0.5
			_bump(p1, s1, h)
			_bump(p2, s2, h)
		elif bool(p1["local"]):
			h = h2
			_bump(p1, s1, h)
		else:
			h = h1
			_bump(p2, s2, h)
		xn.height = h
		(p1["splits"] as Array).append([s1, xn.id])
		(p2["splits"] as Array).append([s2, xn.id])


func _h_at(pr: Dictionary, s: float) -> float:
	var c: PackedFloat32Array = pr["cum"]
	var hs: PackedFloat32Array = pr["h"]
	var i: int = clampi(c.bsearch(s) - 1, 0, c.size() - 2)
	var seg: float = c[i + 1] - c[i]
	var t: float = clampf((s - c[i]) / seg, 0.0, 1.0) if seg > 0.0 else 0.0
	return lerpf(hs[i], hs[i + 1], t)


func _bump(pr: Dictionary, s0: float, h: float) -> void:
	var delta: float = h - _h_at(pr, s0)
	var c: PackedFloat32Array = pr["cum"]
	var hs: PackedFloat32Array = pr["h"]
	for i: int in c.size():
		var d: float = absf(c[i] - s0)
		if d < CROSSING_BUMP:
			hs[i] += delta * 0.5 * (1.0 + cos(PI * d / CROSSING_BUMP))
	pr["h"] = hs


func _profile(pr: Dictionary) -> void:
	var pts: PackedVector2Array = pr["pts"]
	pr["cum"] = _cum(pts)
	var c: PackedFloat32Array = pr["cum"]
	var n: int = pts.size()
	var ha: float = net.nodes[int(pr["a"])].height
	var hb: float = net.nodes[int(pr["b"])].height
	var length: float = c[n - 1]
	var hs: PackedFloat32Array = []
	hs.resize(n)
	if StringName(pr["ghat"]) != &"":
		for i: int in n:
			hs[i] = lerpf(ha, hb, smoothstep(0.0, 1.0, c[i] / length) * 0.3 + (c[i] / length) * 0.7)
		pr["h"] = hs
		return
	var raw: PackedFloat32Array = []
	raw.resize(n)
	for i: int in n:
		raw[i] = maxf(relief.height_at(pts[i]), 2.0)
	# Moving average over ~300 m.
	var win: int = 15
	for i: int in n:
		var acc: float = 0.0
		var cnt: int = 0
		for j: int in range(maxi(i - win, 0), mini(i + win + 1, n)):
			acc += raw[j]
			cnt += 1
		hs[i] = acc / cnt
	var ca: float = ha - hs[0]
	var cb: float = hb - hs[n - 1]
	for i: int in n:
		hs[i] += lerpf(ca, cb, c[i] / maxf(length, 0.001))
	var g: float = float(data.road_class(StringName(pr["cls"])).get("max_grade", 0.06))
	if absf(hb - ha) > g * length:
		# Infeasible at the class limit: a straight ramp (reported; the
		# network test requires zero of these).
		warnings.append("%s leg %s: %.1f m over %.0f m exceeds max grade %.3f" % [pr["corridor"], pr["leg"], hb - ha, length, g])
		for i: int in n:
			hs[i] = lerpf(ha, hb, c[i] / length)
		pr["h"] = hs
		return
	# Two-sided cone: every height must stay reachable from both ends at the
	# grade limit; then forward/backward passes limit the local grade.
	for _pass: int in 3:
		for i: int in n:
			var up: float = minf(ha + g * c[i], hb + g * (length - c[i]))
			var lo: float = maxf(ha - g * c[i], hb - g * (length - c[i]))
			hs[i] = clampf(hs[i], lo, up)
		for i: int in range(1, n):
			var dsl: float = (c[i] - c[i - 1]) * g
			hs[i] = clampf(hs[i], hs[i - 1] - dsl, hs[i - 1] + dsl)
		for i: int in range(n - 2, -1, -1):
			var dsl2: float = (c[i + 1] - c[i]) * g
			hs[i] = clampf(hs[i], hs[i + 1] - dsl2, hs[i + 1] + dsl2)
	hs[0] = ha
	hs[n - 1] = hb
	for i: int in n:
		hs[i] = maxf(hs[i], 2.0)
	pr["h"] = hs


# ------------------------------------------------------------- 6 segments

func _split_into_segments() -> void:
	for pi: int in _protos.size():
		var pr: Dictionary = _protos[pi]
		pr["index"] = pi
		var splits: Array = pr["splits"]
		splits.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
		var pts: PackedVector2Array = pr["pts"]
		var c: PackedFloat32Array = pr["cum"]
		var hs: PackedFloat32Array = pr["h"]
		var cuts: Array = splits.duplicate()
		cuts.append([c[c.size() - 1] + 1.0, int(pr["b"])])
		var start_node: int = int(pr["a"])
		var cur_pts: PackedVector2Array = [pts[0]]
		var cur_h: PackedFloat32Array = [hs[0]]
		var i: int = 1
		for cut: Variant in cuts:
			var cs: float = float((cut as Array)[0])
			var end_node: int = int((cut as Array)[1])
			while i < pts.size() and c[i] < cs - 0.01:
				cur_pts.append(pts[i])
				cur_h.append(hs[i])
				i += 1
			if end_node == int(pr["b"]) and cs > c[c.size() - 1]:
				pass
			else:
				var n_end: RoadNode = net.nodes[end_node]
				cur_pts.append(n_end.pos)
				cur_h.append(_h_at(pr, cs) if n_end.kind == &"village_link" else n_end.height)
			_emit(pr, start_node, end_node, cur_pts, cur_h)
			start_node = end_node
			cur_pts = [net.nodes[end_node].pos]
			cur_h = [net.nodes[end_node].height]


func _emit(pr: Dictionary, a: int, b: int, pts: PackedVector2Array, hs: PackedFloat32Array) -> void:
	if pts.size() < 2:
		return
	pts[0] = net.nodes[a].pos
	pts[pts.size() - 1] = net.nodes[b].pos
	hs[0] = net.nodes[a].height
	hs[hs.size() - 1] = net.nodes[b].height
	var s: RoadSegment = RoadSegment.new()
	s.id = net.segments.size()
	s.corridor = StringName(pr["corridor"])
	s.leg_index = int(pr["leg"])
	s.proto = int(pr["index"])
	s.cls = StringName(pr["cls"])
	s.nh = str(pr["nh"])
	s.label_key = StringName(pr["label"])
	s.ghat = StringName(pr["ghat"])
	s.ghat_name_key = StringName(pr["ghat_key"])
	s.is_local = bool(pr["local"])
	s.bridge = bool(pr.get("bridge", false))
	s.a = a
	s.b = b
	s.points = pts
	s.heights = hs
	s.rebuild_cum()
	var rc: Dictionary = data.road_class(s.cls)
	s.lanes_per_dir = int(rc.get("lanes_per_dir", 1))
	s.lane_w = float(rc.get("lane_w", 3.5))
	s.median_w = float(rc.get("median_w", 0.0))
	s.shoulder_w = float(rc.get("shoulder_w", 1.0))
	s.truck_kmh = float(rc.get("truck_kmh", 60))
	s.car_kmh = float(rc.get("car_kmh", 80))
	s.surface = StringName(str(rc.get("surface", "asphalt_dry")))
	s.sign_color = StringName(str(rc.get("sign", "green")))
	s.traffic_context = StringName(str(rc.get("traffic_context", "nh_rural")))
	s.marking = StringName(str(rc.get("marking", "dashed")))
	s.density_per_km = float(rc.get("density_per_km", 10))
	s.quality = float(rc.get("quality", 0.7))
	s.real_km = s.length * float(pr.get("econ_scale", 20.0)) / 1000.0
	pr["_segments"] = (pr.get("_segments", []) as Array) + [s.id]
	net.segments.append(s)
	net.nodes[a].segments.append(s.id)
	net.nodes[b].segments.append(s.id)


func _assign_real_km() -> void:
	# Corridor totals (world-geography §2.3) are spread over their legs by game
	# length; corridors without a total use 1.2 x the straight-line distance.
	var by_corridor: Dictionary = {}
	for pr: Dictionary in _protos:
		if bool(pr["local"]):
			continue
		var cid: StringName = StringName(pr["corridor"])
		if not by_corridor.has(cid):
			by_corridor[cid] = []
		(by_corridor[cid] as Array).append(pr)
	for cidv: Variant in by_corridor.keys():
		var prs: Array = by_corridor[cidv]
		var total_real: float = float((prs[0] as Dictionary)["corridor_real_km"])
		var total_len: float = 0.0
		for prv: Variant in prs:
			for sid: Variant in (prv as Dictionary).get("_segments", []):
				total_len += net.segments[int(sid)].length
		for prv: Variant in prs:
			var pr: Dictionary = prv
			for sid: Variant in pr.get("_segments", []):
				var s: RoadSegment = net.segments[int(sid)]
				if total_real > 0.0:
					s.real_km = total_real * s.length / total_len
				else:
					var straight: float = net.nodes[int(pr["a"])].pos.distance_to(net.nodes[int(pr["b"])].pos)
					var pr_len: float = 0.0
					for sid2: Variant in pr.get("_segments", []):
						pr_len += net.segments[int(sid2)].length
					s.real_km = data.projection.real_km(straight) * 1.2 * s.length / maxf(pr_len, 0.001)
