class_name TileBuilder
extends RefCounted
## Builds the content of one 1 km world tile as plain arrays (no nodes, no
## resources), so it can run on a WorkerThreadPool thread: it only reads the
## shared, read-only Sim data (RoadNetwork, MacroRelief, WorldData).
## WorldTile turns the result into meshes, colliders and instances on the
## main thread. Vertex positions are relative to the tile's
## north-west corner (world x = tx * TILE, z = tz * TILE), so values stay
## below 1 km whatever the floating origin is.

const TILE: float = 1000.0
const TERRAIN_STEP: float = 12.5
const TERRAIN_N: int = 81  # TILE / TERRAIN_STEP + 1
## Terrain sits this far below the road surface under the carriageway.
const ROAD_SINK: float = 0.3
## Flattened shoulder beyond the road edge, then a blend back to relief.
const FLAT_MARGIN: float = 6.0
const BLEND: float = 40.0
const SEA_FLOOR: float = -6.0
const SKIRT: float = 0.8
const PAINT_LIFT: float = 0.02
const LINE_W: float = 0.15
const DASH: float = 3.0
const GAP: float = 4.5
## No markings this close to a junction node (the junction pad is plain).
const MARK_CLEAR: float = 14.0
const BARRIER_W: float = 0.5
const BARRIER_H: float = 0.8
const VEG_TREES: int = 70
const VEG_SHRUBS: int = 140
const BUILDING_STEP: float = 26.0
## Stage 6 C yards: apron grid step and lift above the terrain mesh.
const YARD_STEP: float = 4.0
const YARD_LIFT: float = 0.12
const BAY_LINE_W: float = 0.2

var net: RoadNetwork
var relief: MacroRelief
var data: WorldData
var tx: int
var tz: int
var origin: Vector2
var _hs: PackedFloat32Array = []
## Yards whose apron may reach into this tile (kept clear of trees and
## frontage buildings).
var _near_yards: Array[Dictionary] = []
var _noise: FastNoiseLite
var _salt: int = 0


func _init(network: RoadNetwork, macro_relief: MacroRelief, world_data: WorldData, tile: Vector2i) -> void:
	net = network
	relief = macro_relief
	data = world_data
	tx = tile.x
	tz = tile.y
	origin = Vector2(tx * TILE, tz * TILE)
	_noise = FastNoiseLite.new()
	_noise.seed = data.gen_seed()  # fixed world seed (WorldData.gen_seed)
	_salt = WorldData.seed_salt(data.gen_seed())
	_noise.frequency = 1.0 / 90.0
	_noise.fractal_octaves = 3


static func tile_of(world: Vector2) -> Vector2i:
	return Vector2i(floori(world.x / TILE), floori(world.y / TILE))


## Has any land or road (sea-only tiles are skipped by the streamer).
static func is_relevant(network: RoadNetwork, macro_relief: MacroRelief, tile: Vector2i) -> bool:
	var o: Vector2 = Vector2(tile.x * TILE, tile.y * TILE)
	for i: int in 3:
		for j: int in 3:
			if macro_relief.is_land(o + Vector2(250.0 + i * 250.0, 250.0 + j * 250.0)):
				return true
	return not network.pieces_in_rect(Rect2(o, Vector2(TILE, TILE))).is_empty()


func build() -> Dictionary:
	var pieces: Dictionary = _pieces_by_segment()
	_near_yards = _yards_near(Rect2(origin, Vector2(TILE, TILE)).grow(80.0))
	var out: Dictionary = {"tile": Vector2i(tx, tz)}
	out["terrain"] = _terrain()
	out["roads"] = _roads(pieces)
	out["vegetation"] = _vegetation()
	out["buildings"] = _buildings(pieces)
	out["signs"] = _signs(pieces)
	out["pois"] = _pois()
	out["yards"] = _yards()
	out["region"] = relief.region_at(origin + Vector2(TILE * 0.5, TILE * 0.5))
	return out


# ------------------------------------------------------------------ terrain

## Ground height at a world point: macro relief + detail noise, conformed to
## nearby roads (lowest road wins under an overpass).
func ground_height(p: Vector2) -> float:
	if not relief.is_land(p):
		return SEA_FLOOR
	var base: float = relief.height_at(p) + _noise.get_noise_2d(p.x, p.y) * 2.5
	var best_w: float = 0.0
	var best_h: float = base
	var flat_h: float = INF
	for code: int in net.pieces_near(p, 70.0):
		var s: RoadSegment = net.segments[RoadNetwork.code_segment(code)]
		if s.bridge:
			continue
		var i: int = RoadNetwork.code_piece(code)
		var a: Vector2 = s.points[i]
		var b: Vector2 = s.points[i + 1]
		var q: Vector2 = Geometry2D.get_closest_point_to_segment(p, a, b)
		var d: float = p.distance_to(q)
		var t: float = 0.0 if a.distance_squared_to(b) < 1e-6 else a.distance_to(q) / a.distance_to(b)
		var rh: float = lerpf(s.heights[i], s.heights[i + 1], t) - ROAD_SINK
		var flat: float = s.half_width() + FLAT_MARGIN
		if d <= flat:
			flat_h = minf(flat_h, rh)
		elif d < flat + BLEND:
			var w: float = smoothstep(0.0, 1.0, 1.0 - (d - flat) / BLEND)
			if w > best_w:
				best_w = w
				best_h = rh
	if flat_h < INF:
		return flat_h
	return lerpf(base, best_h, best_w)


func _terrain() -> Dictionary:
	var n: int = TERRAIN_N
	var hs: PackedFloat32Array = []
	hs.resize(n * n)
	for j: int in n:
		for i: int in n:
			hs[j * n + i] = ground_height(origin + Vector2(i * TERRAIN_STEP, j * TERRAIN_STEP))
	var verts: PackedVector3Array = []
	var normals: PackedVector3Array = []
	var colors: PackedColorArray = []
	verts.resize(n * n)
	normals.resize(n * n)
	colors.resize(n * n)
	var region: StringName = relief.region_at(origin + Vector2(TILE * 0.5, TILE * 0.5))
	var soil: Color = soil_color(region)
	for j: int in n:
		for i: int in n:
			var h: float = hs[j * n + i]
			verts[j * n + i] = Vector3(i * TERRAIN_STEP, h, j * TERRAIN_STEP)
			var hl: float = hs[j * n + maxi(i - 1, 0)]
			var hr: float = hs[j * n + mini(i + 1, n - 1)]
			var hu: float = hs[maxi(j - 1, 0) * n + i]
			var hd: float = hs[mini(j + 1, n - 1) * n + i]
			var nrm: Vector3 = Vector3(hl - hr, 2.0 * TERRAIN_STEP, hu - hd).normalized()
			normals[j * n + i] = nrm
			var slope: float = 1.0 - nrm.y
			var c: Color = soil
			if h <= 0.5:
				c = Color("c9b98f")  # beach / mud flat
			elif slope > 0.08:
				c = soil.darkened(0.25).lerp(Color("6f6a5e"), clampf((slope - 0.08) * 6.0, 0.0, 1.0))
			var nz: float = _noise.get_noise_2d(origin.x + i * TERRAIN_STEP * 3.1, origin.y + j * TERRAIN_STEP * 3.1)
			colors[j * n + i] = c.lightened(clampf(nz * 0.12, 0.0, 0.2)).darkened(clampf(-nz * 0.12, 0.0, 0.2))
	var idx: PackedInt32Array = []
	for j: int in n - 1:
		for i: int in n - 1:
			var a: int = j * n + i
			var b: int = a + 1
			var c2: int = a + n
			var d: int = c2 + 1
			# Plane(a, b, c) must face up (Godot front-face convention).
			for tri: PackedInt32Array in [PackedInt32Array([a, b, d]), PackedInt32Array([a, d, c2])]:
				var t: PackedInt32Array = tri
				if Plane(verts[t[0]], verts[t[1]], verts[t[2]]).normal.y < 0.0:
					t = PackedInt32Array([t[0], t[2], t[1]])
				idx.append_array(t)
	_hs = hs
	return {"verts": verts, "normals": normals, "colors": colors, "indices": idx, "heights": hs}


## Height of the terrain mesh (the triangles _terrain builds) at a world
## point; ground_height outside this tile.
func terrain_mesh_height(p: Vector2) -> float:
	var l: Vector2 = (p - origin) / TERRAIN_STEP
	var i: int = int(floorf(l.x))
	var j: int = int(floorf(l.y))
	if _hs.is_empty() or i < 0 or j < 0 or i >= TERRAIN_N - 1 or j >= TERRAIN_N - 1:
		return ground_height(p)
	var u: float = l.x - float(i)
	var v: float = l.y - float(j)
	var n: int = TERRAIN_N
	var ha: float = _hs[j * n + i]
	var hb: float = _hs[j * n + i + 1]
	var hc: float = _hs[(j + 1) * n + i]
	var hd: float = _hs[(j + 1) * n + i + 1]
	if u >= v:   # triangle a-b-d
		return ha + (hb - ha) * u + (hd - hb) * v
	return ha + (hd - hc) * u + (hc - ha) * v   # triangle a-d-c


static func soil_color(region: StringName) -> Color:
	match region:
		&"konkan":
			return Color("6f7d45")  # laterite + paddy green
		&"marathwada":
			return Color("6b5a45")  # black cotton soil, dry fields
		&"vidarbha":
			return Color("7a6a4c")
		&"gujarat":
			return Color("a89870")  # pale alluvium / saline flats
		&"southern":
			return Color("8a6448")  # red soil
	return Color("857252")  # Deccan plateau (Desh)


# -------------------------------------------------------------------- roads

## Segment id -> sorted piece indices whose midpoint lies in this tile (each
## piece belongs to exactly one tile, so neighbouring tiles never overlap).
func _pieces_by_segment() -> Dictionary:
	var rect: Rect2 = Rect2(origin, Vector2(TILE, TILE))
	var out: Dictionary = {}
	for code: int in net.pieces_in_rect(rect):
		var sid: int = RoadNetwork.code_segment(code)
		var i: int = RoadNetwork.code_piece(code)
		var s: RoadSegment = net.segments[sid]
		var mid: Vector2 = (s.points[i] + s.points[i + 1]) * 0.5
		if not rect.has_point(mid):
			continue
		if not out.has(sid):
			out[sid] = PackedInt32Array()
		var arr: PackedInt32Array = out[sid]
		if not arr.has(i):
			arr.append(i)
		out[sid] = arr
	for k: Variant in out.keys():
		var arr2: PackedInt32Array = out[k]
		arr2.sort()
		out[k] = arr2
	return out


func _local(p: Vector2, h: float) -> Vector3:
	return Vector3(p.x - origin.x, h, p.y - origin.y)


static func _push_tri(dst: Dictionary, a: Vector3, b: Vector3, c: Vector3, want: Vector3, uva: Vector2, uvb: Vector2, uvc: Vector2) -> void:
	var verts: PackedVector3Array = dst["verts"]
	var uvs: PackedVector2Array = dst["uvs"]
	var nrm: PackedVector3Array = dst["normals"]
	var n: Vector3 = Plane(a, b, c).normal
	if n.dot(want) < 0.0:
		var t: Vector3 = b
		b = c
		c = t
		var tu: Vector2 = uvb
		uvb = uvc
		uvc = tu
		n = -n
	verts.append_array([a, b, c])
	uvs.append_array([uva, uvb, uvc])
	nrm.append_array([n, n, n])
	dst["verts"] = verts
	dst["uvs"] = uvs
	dst["normals"] = nrm


static func _quad(dst: Dictionary, a: Vector3, b: Vector3, c: Vector3, d: Vector3, want: Vector3, uv: Array[Vector2]) -> void:
	# a-b on the near edge, d-c on the far edge.
	_push_tri(dst, a, b, c, want, uv[0], uv[1], uv[2])
	_push_tri(dst, a, c, d, want, uv[0], uv[2], uv[3])


static func _surface() -> Dictionary:
	return {"verts": PackedVector3Array(), "uvs": PackedVector2Array(), "normals": PackedVector3Array()}


func _roads(pieces: Dictionary) -> Dictionary:
	var asphalt: Dictionary = _surface()
	var concrete: Dictionary = _surface()
	var paint_w: Dictionary = _surface()
	var paint_y: Dictionary = _surface()
	var barrier: Dictionary = _surface()
	var collision: Dictionary = {}  # dry surface id -> PackedVector3Array faces
	var keys: Array = pieces.keys()
	keys.sort()
	for k: Variant in keys:
		var sid: int = int(k)
		var s: RoadSegment = net.segments[sid]
		var list: PackedInt32Array = pieces[k]
		# Group into consecutive runs.
		var run: PackedInt32Array = []
		var runs: Array[PackedInt32Array] = []
		for i: int in list:
			if not run.is_empty() and i != run[run.size() - 1] + 1:
				runs.append(run)
				run = PackedInt32Array()
			run.append(i)
		if not run.is_empty():
			runs.append(run)
		var deck: Dictionary = concrete if s.surface == &"concrete_dry" else asphalt
		var lift: float = 0.004 * float(sid % 5)  # stable order where ribbons overlap at junctions
		for r: PackedInt32Array in runs:
			_ribbon(s, r, lift, deck, paint_w, paint_y, barrier, collision)
	return {"asphalt": asphalt, "concrete": concrete, "paint_white": paint_w, "paint_yellow": paint_y,
		"barrier": barrier, "collision": collision}


static func _add_faces(col: Dictionary, surface: StringName, faces: PackedVector3Array) -> void:
	var arr: PackedVector3Array = col.get(surface, PackedVector3Array())
	arr.append_array(faces)
	col[surface] = arr


func _cross(s: RoadSegment, k: int) -> Vector2:
	var a: Vector2 = s.points[maxi(k - 1, 0)]
	var b: Vector2 = s.points[mini(k + 1, s.points.size() - 1)]
	var t: Vector2 = (b - a).normalized()
	return Vector2(t.y, -t.x)  # left of a -> b (matches RoadSegment.left_at)


func _ribbon(s: RoadSegment, run: PackedInt32Array, lift: float, deck: Dictionary, paint_w: Dictionary, paint_y: Dictionary, barrier: Dictionary, collision: Dictionary) -> void:
	var hw: float = s.half_width()
	var k0: int = run[0]
	var k1: int = run[run.size() - 1] + 1
	var up: Vector3 = Vector3.UP
	var na: Vector2 = net.nodes[s.a].pos
	var nb: Vector2 = net.nodes[s.b].pos
	for k: int in range(k0, k1):
		var p0: Vector2 = s.points[k]
		var p1: Vector2 = s.points[k + 1]
		var l0: Vector2 = _cross(s, k)
		var l1: Vector2 = _cross(s, k + 1)
		var h0: float = s.heights[k] + lift
		var h1: float = s.heights[k + 1] + lift
		var v0: float = s.cum[k] / 4.0
		var v1: float = s.cum[k + 1] / 4.0
		var a: Vector3 = _local(p0 - l0 * hw, h0)
		var b: Vector3 = _local(p0 + l0 * hw, h0)
		var c: Vector3 = _local(p1 + l1 * hw, h1)
		var d: Vector3 = _local(p1 - l1 * hw, h1)
		var uv: Array[Vector2] = [Vector2(-hw / 4.0, v0), Vector2(hw / 4.0, v0), Vector2(hw / 4.0, v1), Vector2(-hw / 4.0, v1)]
		_quad(deck, a, b, c, d, up, uv)
		_add_faces(collision, s.surface, _quad_faces(a, b, c, d))
		# Skirts down to the terrain on both edges (hide seams on fills).
		var down: Vector3 = Vector3(0, -SKIRT, 0)
		var out_r: Vector3 = Vector3(l0.x, 0, l0.y)
		_quad(deck, b, b + down, c + down, c, out_r, uv)
		_quad(deck, a, a + down, d + down, d, -out_r, uv)
		# Markings, kept clear of junction nodes.
		var mid: Vector2 = (p0 + p1) * 0.5
		if mid.distance_to(na) < MARK_CLEAR + hw or mid.distance_to(nb) < MARK_CLEAR + hw:
			continue
		_markings(s, k, p0, p1, l0, l1, h0 + PAINT_LIFT, h1 + PAINT_LIFT, paint_w, paint_y)
		if s.median_w > 0.0:
			_barrier_piece(p0, p1, l0, l1, h0, h1, barrier, collision)


static func _quad_faces(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> PackedVector3Array:
	var f: PackedVector3Array = []
	for tri: Array in [[a, b, c], [a, c, d]]:
		var x: Vector3 = tri[0]
		var y: Vector3 = tri[1]
		var z: Vector3 = tri[2]
		if Plane(x, y, z).normal.y < 0.0:
			f.append_array([x, z, y])
		else:
			f.append_array([x, y, z])
	return f


func _strip(dst: Dictionary, p0: Vector2, p1: Vector2, l0: Vector2, l1: Vector2, h0: float, h1: float, off: float, w: float, t0: float, t1: float) -> void:
	# Lateral band [off - w/2, off + w/2] between fractions t0..t1 of the piece.
	var q0: Vector2 = p0.lerp(p1, t0)
	var q1: Vector2 = p0.lerp(p1, t1)
	var m0: Vector2 = l0.lerp(l1, t0).normalized()
	var m1: Vector2 = l0.lerp(l1, t1).normalized()
	var g0: float = lerpf(h0, h1, t0)
	var g1: float = lerpf(h0, h1, t1)
	var uv: Array[Vector2] = [Vector2.ZERO, Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	_quad(dst, _local(q0 + m0 * (off - w * 0.5), g0), _local(q0 + m0 * (off + w * 0.5), g0),
		_local(q1 + m1 * (off + w * 0.5), g1), _local(q1 + m1 * (off - w * 0.5), g1), Vector3.UP, uv)


func _dashed(dst: Dictionary, s: RoadSegment, k: int, p0: Vector2, p1: Vector2, l0: Vector2, l1: Vector2, h0: float, h1: float, off: float) -> void:
	var c0: float = s.cum[k]
	var c1: float = s.cum[k + 1]
	var period: float = DASH + GAP
	var start: float = floorf(c0 / period) * period
	while start < c1:
		var a: float = maxf(start, c0)
		var b: float = minf(start + DASH, c1)
		if b > a:
			_strip(dst, p0, p1, l0, l1, h0, h1, off, LINE_W, (a - c0) / (c1 - c0), (b - c0) / (c1 - c0))
		start += period


func _markings(s: RoadSegment, k: int, p0: Vector2, p1: Vector2, l0: Vector2, l1: Vector2, h0: float, h1: float, paint_w: Dictionary, paint_y: Dictionary) -> void:
	if s.marking == &"none":
		return
	var lanes_w: float = float(s.lanes_per_dir) * s.lane_w
	var inner: float = s.median_w * 0.5
	if s.median_w <= 0.0:
		# Undivided: centre line (solid yellow on ghats = no overtaking).
		if s.ghat != &"":
			_strip(paint_y, p0, p1, l0, l1, h0, h1, -0.12, LINE_W, 0.0, 1.0)
			_strip(paint_y, p0, p1, l0, l1, h0, h1, 0.12, LINE_W, 0.0, 1.0)
		else:
			_dashed(paint_w, s, k, p0, p1, l0, l1, h0, h1, 0.0)
	for side: float in [-1.0, 1.0]:
		# Outer edge line, then lane lines between lanes of this direction.
		_strip(paint_w, p0, p1, l0, l1, h0, h1, side * (inner + lanes_w - 0.1), LINE_W, 0.0, 1.0)
		if s.median_w > 0.0:
			_strip(paint_y, p0, p1, l0, l1, h0, h1, side * (inner + 0.15), LINE_W, 0.0, 1.0)
		for lane: int in range(1, s.lanes_per_dir):
			_dashed(paint_w, s, k, p0, p1, l0, l1, h0, h1, side * (inner + lane * s.lane_w))


func _barrier_piece(p0: Vector2, p1: Vector2, l0: Vector2, l1: Vector2, h0: float, h1: float, dst: Dictionary, collision: Dictionary) -> void:
	var w: float = BARRIER_W * 0.5
	var a0: Vector3 = _local(p0 - l0 * w, h0)
	var b0: Vector3 = _local(p0 + l0 * w, h0)
	var a1: Vector3 = _local(p1 - l1 * w, h1)
	var b1: Vector3 = _local(p1 + l1 * w, h1)
	var up: Vector3 = Vector3(0, BARRIER_H, 0)
	var uv: Array[Vector2] = [Vector2.ZERO, Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	var lv: Vector3 = Vector3(l0.x, 0, l0.y)
	_quad(dst, b0, b0 + up, b1 + up, b1, lv, uv)
	_quad(dst, a0, a0 + up, a1 + up, a1, -lv, uv)
	_quad(dst, a0 + up, b0 + up, b1 + up, a1 + up, Vector3.UP, uv)
	# Collision: the two side walls (both windings so the wall is solid from
	# either carriageway).
	_add_faces(collision, &"concrete_dry", PackedVector3Array([b0, b0 + up, b1 + up, b0, b1 + up, b1,
		a0, a1 + up, a0 + up, a0, a1, a1 + up]))


# --------------------------------------------------------------- vegetation

func _hash(i: int, salt: int) -> float:
	return (RoadNetworkBuilder.noise1((tx * 92821 + tz * 68917 + salt) ^ _salt, i) + 1.0) * 0.5


func _clear_of_roads(p: Vector2, margin: float) -> bool:
	for y: Dictionary in _near_yards:
		var l: Vector2 = YardRules.to_yard(y, p)
		if absf(l.x) < YardRules.APRON_HALF_W + margin and l.y > YardRules.APRON_NEAR - margin and l.y < YardRules.BAY_BACK + margin:
			return false
	for code: int in net.pieces_near(p, margin + 15.0):
		var s: RoadSegment = net.segments[RoadNetwork.code_segment(code)]
		var i: int = RoadNetwork.code_piece(code)
		if Geometry2D.get_closest_point_to_segment(p, s.points[i], s.points[i + 1]).distance_to(p) < s.half_width() + margin:
			return false
	return true


func _near_settlement(p: Vector2) -> float:
	var best: float = INF
	for id: StringName in data.place_order:
		if not data.is_settlement(id):
			continue
		best = minf(best, (data.places[id]["pos"] as Vector2).distance_to(p))
	return best


func _vegetation() -> Dictionary:
	var trees: Array[Transform3D] = []
	var shrubs: Array[Transform3D] = []
	var region: StringName = relief.region_at(origin + Vector2(TILE * 0.5, TILE * 0.5))
	var density: float = 1.4 if region == &"konkan" else (0.6 if region == &"gujarat" else 1.0)
	for kind: int in 2:
		var count: int = int((VEG_TREES if kind == 0 else VEG_SHRUBS) * density)
		for i: int in count:
			var p: Vector2 = origin + Vector2(_hash(i, 11 + kind * 7) * TILE, _hash(i, 13 + kind * 7) * TILE)
			if not relief.is_land(p) or not _clear_of_roads(p, 8.0):
				continue
			var h: float = ground_height(p)
			if h < 1.0:
				continue
			var sc: float = 0.7 + 0.6 * _hash(i, 17 + kind)
			var basis: Basis = Basis(Vector3.UP, _hash(i, 19 + kind) * TAU).scaled(Vector3(sc, sc, sc))
			var xf: Transform3D = Transform3D(basis, _local(p, h - 0.1))
			if kind == 0:
				trees.append(xf)
			else:
				shrubs.append(xf)
	return {"trees": trees, "shrubs": shrubs}


# ---------------------------------------------------------------- buildings

## Town frontage along urban/town streets and near settlement centres:
## shop rows close to the centre, houses farther out (Tier B blocking).
func _buildings(pieces: Dictionary) -> Dictionary:
	var houses: Array[Transform3D] = []
	var shops: Array[Transform3D] = []
	var boxes: Array = []  # [Transform3D, Vector3 size]: main masses (collision + occluders)
	var details: Array = []  # [Transform3D, Vector3 size]: stairs, awnings (collision only)
	var keys: Array = pieces.keys()
	keys.sort()
	for k: Variant in keys:
		var s: RoadSegment = net.segments[int(k)]
		if not s.is_local or s.cls == &"village":
			continue
		var list: PackedInt32Array = pieces[k]
		for i: int in list:
			var c0: float = s.cum[i]
			var c1: float = s.cum[i + 1]
			var first: float = ceilf(c0 / BUILDING_STEP) * BUILDING_STEP
			var at: float = first
			while at < c1:
				for side: float in [-1.0, 1.0]:
					var idx: int = int(at / BUILDING_STEP) * 2 + (1 if side > 0.0 else 0) + s.id * 7919
					if _hash(idx, 31) < 0.25:
						continue  # gaps, lanes, open plots
					var p: Vector2 = s.point_at(at)
					var left: Vector2 = s.left_at(at)
					var dist_c: float = _near_settlement(p)
					var shop: bool = dist_c < 900.0 and _hash(idx, 37) < 0.7
					var depth: float = 8.0 if shop else 10.0
					var setback: float = s.half_width() + 4.0 + depth * 0.5
					var q: Vector2 = p + left * side * setback
					if not relief.is_land(q) or not _clear_of_roads(q, depth * 0.5 + 1.0):
						continue
					var face: Vector2 = -left * side  # building front (+Z) faces the road
					var basis: Basis = Basis.looking_at(Vector3(-face.x, 0, -face.y), Vector3.UP)
					var h: float = ground_height(q)
					var xf: Transform3D = Transform3D(basis, _local(q, h - 0.2))
					(shops if shop else houses).append(xf)
					# Colliders match the kit mesh at real scale (KitDims).
					var cols: Array = KitDims.BUILDING_COLLIDERS[&"shop" if shop else &"house"]
					for ci: int in cols.size():
						var e: Array = cols[ci]
						(boxes if ci == 0 else details).append([xf.translated_local(e[0]), e[1]])
				at += BUILDING_STEP
	return {"houses": houses, "shops": shops, "boxes": boxes, "details": details, "occluder": box_occluder(boxes)}


## Occluder geometry for building boxes ([Transform3D centre, Vector3 size]):
## each box shrunk to 90 % so an occluder never pokes out of its mesh
## (occluders hide whatever is behind them, so they must be conservative).
static func box_occluder(boxes: Array) -> Dictionary:
	const FACES: Array[int] = [0, 1, 2, 0, 2, 3, 4, 6, 5, 4, 7, 6, 0, 4, 5, 0, 5, 1, 1, 5, 6, 1, 6, 2, 2, 6, 7, 2, 7, 3, 3, 7, 4, 3, 4, 0]
	var verts: PackedVector3Array = []
	var idx: PackedInt32Array = []
	for e: Array in boxes:
		var xf: Transform3D = e[0]
		var h: Vector3 = (e[1] as Vector3) * 0.45
		var base: int = verts.size()
		for y: float in [-h.y, h.y]:
			verts.append(xf * Vector3(-h.x, y, -h.z))
			verts.append(xf * Vector3(h.x, y, -h.z))
			verts.append(xf * Vector3(h.x, y, h.z))
			verts.append(xf * Vector3(-h.x, y, h.z))
		for f: int in FACES:
			idx.append(base + f)
	return {"verts": verts, "indices": idx}


# -------------------------------------------------------------------- signs

## Direction signs ~120 m after the start of every corridor segment (both
## directions) and ghat warnings at both ends of ghat legs. Text is resolved
## on the main thread (tr) from the keys returned here.
func _signs(pieces: Dictionary) -> Array:
	var out: Array = []
	var rect: Rect2 = Rect2(origin, Vector2(TILE, TILE))
	var keys: Array = pieces.keys()
	keys.sort()
	for k: Variant in keys:
		var s: RoadSegment = net.segments[int(k)]
		if s.is_local or s.length < 300.0:
			continue
		for dir: int in [1, -1]:
			var at: float = 120.0 if dir == 1 else s.length - 120.0
			var p: Vector2 = s.point_at(at)
			if not rect.has_point(p):
				continue
			var fwd: Vector2 = s.tangent_at(at) * float(dir)
			var left: Vector2 = Vector2(fwd.y, -fwd.x)
			# Left-hand traffic: signs stand on the left verge.
			var q: Vector2 = p + left * (s.half_width() + 2.0)
			var dest: Array = _next_place(s, dir)
			var basis: Basis = Basis.looking_at(Vector3(fwd.x, 0, fwd.y), Vector3.UP)  # board faces oncoming traffic
			var xf: Transform3D = Transform3D(basis, _local(q, s.height_at_s(at)))
			if s.ghat != &"":
				out.append({"kind": &"warning", "xform": xf, "text_key": &"WORLD_SIGN_GHAT_SECTION_AHEAD", "args": {}})
			elif not dest.is_empty():
				out.append({"kind": &"direction", "xform": xf, "place_key": StringName(dest[0]), "km": int(roundf(float(dest[1]))),
					"nh": s.nh, "color": s.sign_color})
	return out


## Next named place along a segment chain in direction `dir` and its real-km
## distance from the sign: [name_key, km] or [].
func _next_place(s: RoadSegment, dir: int) -> Array:
	var km: float = s.real_km * (1.0 - 120.0 / maxf(s.length, 1.0))
	var seg: RoadSegment = s
	var node_id: int = s.b if dir == 1 else s.a
	for _hop: int in 12:
		var n: RoadNode = net.nodes[node_id]
		if n.place_id != &"":
			var key: StringName = StringName((data.places[n.place_id] as Dictionary).get("name_key", &""))
			if key != &"":
				return [key, km]
		# Continue along the same corridor proto.
		var next: RoadSegment = null
		for sid: int in n.segments:
			var o: RoadSegment = net.segments[sid]
			if o.id != seg.id and o.corridor == seg.corridor and not o.is_local:
				next = o
				break
		if next == null:
			return []
		km += next.real_km
		node_id = next.b if next.a == node_id else next.a
		seg = next
	return []


# --------------------------------------------------------------------- POIs

func _pois() -> Array:
	var out: Array = []
	var rect: Rect2 = Rect2(origin, Vector2(TILE, TILE))
	for poi: RoadPoi in net.pois:
		if not rect.has_point(poi.pos):
			continue
		var s: RoadSegment = net.segments[poi.segment]
		var fwd: Vector2 = s.tangent_at(poi.s)
		var face: Vector2 = Vector2.ZERO
		if poi.side != 0:
			face = -s.left_at(poi.s) * float(poi.side)
		var h: float = s.height_at_s(poi.s) if poi.side == 0 else ground_height(poi.pos)
		out.append({"id": poi.id, "kind": poi.kind, "name_key": poi.name_key, "place": poi.place_id, "road_class": poi.road_class, "pos": _local(poi.pos, h),
			"forward": Vector3(fwd.x, 0, fwd.y), "face": Vector3(face.x, 0, face.y), "half_width": s.half_width(),
			"lanes": s.lanes_per_dir, "lane_w": s.lane_w, "median_w": s.median_w})
	return out


# -------------------------------------------------------------------- yards

## Stage 6 C: concrete aprons with a painted bay at workshop, dealer, depot
## and freight yards whose POI lies in this tile (YardRules geometry). The
## apron follows the terrain mesh (YARD_LIFT above it, sampled every
## YARD_STEP) and is drivable (concrete collider).
func _yards() -> Dictionary:
	var apron: Dictionary = {"verts": PackedVector3Array(), "normals": PackedVector3Array(), "uvs": PackedVector2Array()}
	var paint: Dictionary = {"verts": PackedVector3Array(), "normals": PackedVector3Array(), "uvs": PackedVector2Array()}
	var rect: Rect2 = Rect2(origin, Vector2(TILE, TILE))
	var count: int = 0
	for poi: RoadPoi in net.pois:
		if not rect.has_point(poi.pos):
			continue
		var y: Dictionary = YardRules.yard(net, poi)
		if y.is_empty():
			continue
		count += 1
		var nx: int = int(ceilf(2.0 * YardRules.APRON_HALF_W / YARD_STEP))
		var nd: int = int(ceilf((YardRules.BAY_BACK - YardRules.APRON_NEAR) / YARD_STEP))
		var grid: Array[Vector3] = []
		for jd: int in nd + 1:
			for ix: int in nx + 1:
				var lx: float = lerpf(-YardRules.APRON_HALF_W, YardRules.APRON_HALF_W, float(ix) / float(nx))
				var ld: float = lerpf(YardRules.APRON_NEAR, YardRules.BAY_BACK, float(jd) / float(nd))
				grid.append(_yard_point(y, Vector2(lx, ld), _yard_lift(ld)))
		for jd2: int in nd:
			for ix2: int in nx:
				var k: int = jd2 * (nx + 1) + ix2
				var uv: Array[Vector2] = [Vector2(ix2, jd2) * 0.25, Vector2(ix2 + 1, jd2) * 0.25, Vector2(ix2 + 1, jd2 + 1) * 0.25, Vector2(ix2, jd2 + 1) * 0.25]
				_quad(apron, grid[k], grid[k + 1], grid[k + nx + 2], grid[k + nx + 1], Vector3.UP, uv)
		# Bay outline: two side lines and the dock-face line, painted.
		var b0: float = YardRules.BAY_BACK - YardRules.BAY_LEN
		var b1: float = YardRules.BAY_BACK - 0.3
		var hw: float = YardRules.BAY_HALF_W
		for seg: Array in [[Vector2(-hw, b0), Vector2(-hw, b1)], [Vector2(hw, b0), Vector2(hw, b1)], [Vector2(-hw, b1), Vector2(hw, b1)]]:
			_yard_line(paint, y, seg[0], seg[1])
	var col: PackedVector3Array = apron["verts"]
	return {"count": count, "apron": apron, "paint": paint, "collision": col.duplicate()}


## Lift above the ground at yard depth `ld`: flush with the carriageway on
## the flattened shoulder (ground there is ROAD_SINK below the road), then a
## driveway ramp down to YARD_LIFT over 8 m.
static func _yard_lift(ld: float) -> float:
	var e: float = ld + RoadsidePlanner.SETBACK_M   # metres from the road edge
	return lerpf(ROAD_SINK + 0.02, YARD_LIFT, clampf((e - FLAT_MARGIN) / 8.0, 0.0, 1.0))


func _yards_near(r: Rect2) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for poi: RoadPoi in net.pois:
		if r.has_point(poi.pos):
			var y: Dictionary = YardRules.yard(net, poi)
			if not y.is_empty():
				out.append(y)
	return out


func _yard_point(y: Dictionary, local: Vector2, lift: float) -> Vector3:
	var g: Vector2 = YardRules.from_yard(y, local)
	return _local(g, maxf(terrain_mesh_height(g), ground_height(g)) + lift)


## A painted line on the apron, split every YARD_STEP so it follows it.
func _yard_line(dst: Dictionary, y: Dictionary, a: Vector2, b: Vector2) -> void:
	var dir: Vector2 = (b - a).normalized()
	var side: Vector2 = Vector2(-dir.y, dir.x) * BAY_LINE_W * 0.5
	var n: int = maxi(1, int(ceilf(a.distance_to(b) / YARD_STEP)))
	for i: int in n:
		var p0: Vector2 = a.lerp(b, float(i) / float(n))
		var p1: Vector2 = a.lerp(b, float(i + 1) / float(n))
		var l0: float = _yard_lift(p0.y) + PAINT_LIFT
		var l1: float = _yard_lift(p1.y) + PAINT_LIFT
		var uv: Array[Vector2] = [Vector2.ZERO, Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		_quad(dst, _yard_point(y, p0 - side, l0), _yard_point(y, p0 + side, l0), _yard_point(y, p1 + side, l1), _yard_point(y, p1 - side, l1), Vector3.UP, uv)
