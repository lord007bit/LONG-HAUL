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
const PAINT_LIFT: float = 0.032
const LINE_W: float = 0.15
const DASH: float = 3.0
const GAP: float = 4.5
## No markings this close to a major junction node (the junction pad is plain).
const MARK_CLEAR: float = 14.0
const BARRIER_W: float = 0.5
const BARRIER_H: float = 0.8
const VEG_TREES: int = 72
const VEG_SHRUBS: int = 165
const BUILDING_STEP: float = 26.0
const KM_STONE_STEP: float = 200.0
const POLE_STEP: float = 55.0
const GUARDRAIL_STEP: float = 4.0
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
## Yards and roadside POIs whose aprons may reach into this tile (kept clear
## of trees, poles and frontage buildings).
var _near_yards: Array[Dictionary] = []
var _near_pois: Array[RoadPoi] = []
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
	var search_rect: Rect2 = Rect2(origin, Vector2(TILE, TILE)).grow(80.0)
	_near_yards = _yards_near(search_rect)
	_near_pois = _pois_near(search_rect)
	var out: Dictionary = {"tile": Vector2i(tx, tz)}
	out["terrain"] = _terrain(pieces)
	out["roads"] = _roads(pieces)
	out["vegetation"] = _vegetation(pieces)
	out["buildings"] = _buildings(pieces)
	out["dressing"] = _dressing(pieces)
	out["signs"] = _signs(pieces)
	out["pois"] = _pois()
	out["poi_aprons"] = _poi_aprons()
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


func _road_shoulder_mask(pieces: Dictionary) -> PackedByteArray:
	var n: int = TERRAIN_N
	var mask: PackedByteArray = PackedByteArray()
	mask.resize(n * n)
	for k: Variant in pieces.keys():
		var s: RoadSegment = net.segments[int(k)]
		var pad: float = s.half_width() + 14.0
		var pad2: float = pad * pad
		var list: PackedInt32Array = pieces[k]
		for pi: int in list:
			var a: Vector2 = s.points[pi] - origin
			var b: Vector2 = s.points[pi + 1] - origin
			var i0: int = clampi(int(floorf((minf(a.x, b.x) - pad) / TERRAIN_STEP)), 0, n - 1)
			var i1: int = clampi(int(ceilf((maxf(a.x, b.x) + pad) / TERRAIN_STEP)), 0, n - 1)
			var j0: int = clampi(int(floorf((minf(a.y, b.y) - pad) / TERRAIN_STEP)), 0, n - 1)
			var j1: int = clampi(int(ceilf((maxf(a.y, b.y) + pad) / TERRAIN_STEP)), 0, n - 1)
			for j: int in range(j0, j1 + 1):
				for i: int in range(i0, i1 + 1):
					var p: Vector2 = Vector2(i * TERRAIN_STEP, j * TERRAIN_STEP)
					if Geometry2D.get_closest_point_to_segment(p, a, b).distance_squared_to(p) <= pad2:
						mask[j * n + i] = 1
	return mask


func _terrain(pieces: Dictionary = {}) -> Dictionary:
	var n: int = TERRAIN_N
	var hs: PackedFloat32Array = []
	hs.resize(n * n)
	for j: int in n:
		for i: int in n:
			hs[j * n + i] = ground_height(origin + Vector2(i * TERRAIN_STEP, j * TERRAIN_STEP))
	var verge_mask: PackedByteArray = _road_shoulder_mask(pieces)
	var verts: PackedVector3Array = []
	var normals: PackedVector3Array = []
	var colors: PackedColorArray = []
	verts.resize(n * n)
	normals.resize(n * n)
	colors.resize(n * n)
	var region: StringName = relief.region_at(origin + Vector2(TILE * 0.5, TILE * 0.5))
	var soil: Color = soil_color(region)
	var green_crop: Color = _crop_green_color(region)
	var dry_stubble: Color = _stubble_color(region)
	var fallow_soil: Color = soil.darkened(0.22) if region == &"marathwada" or region == &"vidarbha" else soil.darkened(0.14)
	var green_share: float = 0.56 if region == &"konkan" else (0.24 if region == &"gujarat" else 0.38)
	for j: int in n:
		for i: int in n:
			var idx_v: int = j * n + i
			var h: float = hs[idx_v]
			verts[idx_v] = Vector3(i * TERRAIN_STEP, h, j * TERRAIN_STEP)
			var hl: float = hs[j * n + maxi(i - 1, 0)]
			var hr: float = hs[j * n + mini(i + 1, n - 1)]
			var hu: float = hs[maxi(j - 1, 0) * n + i]
			var hd: float = hs[mini(j + 1, n - 1) * n + i]
			var nrm: Vector3 = Vector3(hl - hr, 2.0 * TERRAIN_STEP, hu - hd).normalized()
			normals[idx_v] = nrm
			var slope: float = 1.0 - nrm.y
			var wx: float = origin.x + i * TERRAIN_STEP
			var wz: float = origin.y + j * TERRAIN_STEP
			var c: Color = soil
			if h <= 0.5:
				c = Color("c9b98f")  # beach / mud flat
			elif slope > 0.08:
				c = soil.darkened(0.25).lerp(Color("6f6a5e"), clampf((slope - 0.08) * 6.0, 0.0, 1.0))
			elif verge_mask[idx_v] == 0:
				# Stage 8 E3 (V2): deterministic survey-scale field patches,
				# post-monsoon green crops, dry jowar/wheat stubble and bunds.
				var fwx: float = wx + _noise.get_noise_2d(wx * 0.22, wz * 0.22) * 26.0
				var fwz: float = wz + _noise.get_noise_2d(wx * 0.22 + 317.0, wz * 0.22 - 193.0) * 26.0
				var cell_w: float = 95.0
				var cell_d: float = 115.0
				var cx: int = floori(fwx / cell_w)
				var cz: int = floori(fwz / cell_d)
				var u_f: float = fposmod(fwx, cell_w)
				var v_f: float = fposmod(fwz, cell_d)
				var bund_d: float = minf(minf(u_f, cell_w - u_f), minf(v_f, cell_d - v_f))
				var plot_r: float = (RoadNetworkBuilder.noise1(((cx * 73856093) ^ (cz * 19349663)) ^ _salt, 5) + 1.0) * 0.5
				var plot_tint: float = RoadNetworkBuilder.noise1(((cx * 83492791) ^ (cz * 297121507)) ^ _salt, 11) * 0.08
				if bund_d < 7.0:
					c = soil.darkened(0.24).lerp(Color("4c5b34"), 0.42)
				elif plot_r < green_share:
					c = soil.lerp(green_crop, 0.72).lightened(maxf(plot_tint, 0.0)).darkened(maxf(-plot_tint, 0.0))
				elif plot_r < green_share + 0.34:
					c = soil.lerp(dry_stubble, 0.68).lightened(maxf(plot_tint, 0.0)).darkened(maxf(-plot_tint, 0.0))
				else:
					c = fallow_soil.lightened(maxf(plot_tint, 0.0)).darkened(maxf(-plot_tint, 0.0))
			var nz: float = _noise.get_noise_2d(wx * 3.1, wz * 3.1)
			colors[idx_v] = c.lightened(clampf(nz * 0.11, 0.0, 0.18)).darkened(clampf(-nz * 0.11, 0.0, 0.18))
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
			return Color("57493a")  # black cotton regur soil
		&"vidarbha":
			return Color("665740")
		&"gujarat":
			return Color("a89870")  # pale alluvium / saline flats
		&"southern":
			return Color("8a6448")  # red soil
	return Color("786649")  # Deccan plateau (Desh)


static func _crop_green_color(region: StringName) -> Color:
	match region:
		&"konkan":
			return Color("456f2e")
		&"gujarat":
			return Color("627842")
		&"southern":
			return Color("4e7334")
	return Color("4c6d36")


static func _stubble_color(region: StringName) -> Color:
	match region:
		&"konkan":
			return Color("8b824a")
		&"gujarat":
			return Color("b5a26d")
	return Color("98824f")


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


static func _road_lift(s: RoadSegment, sid: int) -> float:
	if s.cls == &"village":
		return 0.0
	if s.cls == &"sh2" or s.cls == &"nh2":
		return 0.006 + 0.002 * float(sid % 3)
	return 0.014 + 0.002 * float(sid % 3)


## Stage 8 E3 (V7): minor village side-links, ghat crest waypoints and dead-end
## street stubs must NOT clear the through-highway's lane paint or median.
static func _clears_markings(nd: RoadNode) -> bool:
	return nd.kind != &"village_link" and nd.kind != &"waypoint" \
		and nd.kind != &"street_end" and nd.kind != &"village_proc"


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
		var lift: float = _road_lift(s, sid)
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
	var node_a: RoadNode = net.nodes[s.a]
	var node_b: RoadNode = net.nodes[s.b]
	var clear_a: bool = _clears_markings(node_a)
	var clear_b: bool = _clears_markings(node_b)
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
		# Markings, kept clear of major junction nodes only.
		var mid: Vector2 = (p0 + p1) * 0.5
		if (clear_a and mid.distance_to(node_a.pos) < MARK_CLEAR + hw) \
				or (clear_b and mid.distance_to(node_b.pos) < MARK_CLEAR + hw):
			continue
		_markings(s, k, p0, p1, l0, l1, h0 + PAINT_LIFT, h1 + PAINT_LIFT, paint_w, paint_y)
		if s.median_w > 0.0:
			# Leave a short median break right at a village side-link so rural traffic can turn.
			var vlink_gap: bool = (node_a.kind == &"village_link" and mid.distance_to(node_a.pos) < 8.0) \
				or (node_b.kind == &"village_link" and mid.distance_to(node_b.pos) < 8.0)
			if not vlink_gap:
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
		if s.ghat != &"":
			_strip(paint_y, p0, p1, l0, l1, h0, h1, -0.12, LINE_W, 0.0, 1.0)
			_strip(paint_y, p0, p1, l0, l1, h0, h1, 0.12, LINE_W, 0.0, 1.0)
		else:
			_dashed(paint_w, s, k, p0, p1, l0, l1, h0, h1, 0.0)
	for side: float in [-1.0, 1.0]:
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
	for poi: RoadPoi in _near_pois:
		if p.distance_to(poi.pos) < 22.0 + margin:
			return false
	for code: int in net.pieces_near(p, margin + 15.0):
		var s: RoadSegment = net.segments[RoadNetwork.code_segment(code)]
		var i: int = RoadNetwork.code_piece(code)
		if Geometry2D.get_closest_point_to_segment(p, s.points[i], s.points[i + 1]).distance_to(p) < s.half_width() + margin:
			return false
	return true


func _near_settlement_info(p: Vector2) -> Array:
	var best_d: float = INF
	var best_kind: StringName = &"town"
	for id: StringName in data.place_order:
		if not data.is_settlement(id):
			continue
		var pl: Dictionary = data.places[id]
		var d: float = (pl["pos"] as Vector2).distance_to(p)
		if d < best_d:
			best_d = d
			best_kind = StringName(str(pl.get("kind", "town")))
	return [best_d, best_kind]


func _near_settlement(p: Vector2) -> float:
	return float(_near_settlement_info(p)[0])


static func _foliage_tint(r0: float, r1: float, is_shrub: bool) -> Color:
	# Multiplies the base leaf colour: varies between lush monsoon green,
	# dusty olive and dry sun-warmed ochre-sage.
	var lush: Color = Color(0.84, 1.06, 0.82) if not is_shrub else Color(0.86, 1.08, 0.80)
	var olive: Color = Color(1.04, 0.98, 0.82)
	var dry: Color = Color(1.18, 1.02, 0.74) if not is_shrub else Color(1.22, 1.04, 0.72)
	var base: Color = lush.lerp(olive, clampf(r0 * 1.4, 0.0, 1.0)) if r0 < 0.65 else olive.lerp(dry, (r0 - 0.65) / 0.35)
	var v: float = 0.88 + 0.24 * r1
	return Color(clampf(base.r * v, 0.0, 1.5), clampf(base.g * v, 0.0, 1.5), clampf(base.b * v, 0.0, 1.5), 1.0)


func _vegetation(pieces: Dictionary = {}) -> Dictionary:
	var trees: Array[Transform3D] = []
	var shrubs: Array[Transform3D] = []
	var tree_tints: PackedColorArray = PackedColorArray()
	var shrub_tints: PackedColorArray = PackedColorArray()
	var rect: Rect2 = Rect2(origin, Vector2(TILE, TILE))
	var region: StringName = relief.region_at(origin + Vector2(TILE * 0.5, TILE * 0.5))
	var density: float = 1.4 if region == &"konkan" else (0.65 if region == &"gujarat" else 1.0)
	# 1. Regional scatter across fields and hills.
	for kind: int in 2:
		var count: int = int((VEG_TREES if kind == 0 else VEG_SHRUBS) * density)
		for i: int in count:
			var p: Vector2 = origin + Vector2(_hash(i, 11 + kind * 7) * TILE, _hash(i, 13 + kind * 7) * TILE)
			if not relief.is_land(p) or not _clear_of_roads(p, 8.0 if kind == 0 else 4.0):
				continue
			var h: float = ground_height(p)
			if h < 1.0:
				continue
			if kind == 0:
				var sc: float = 0.58 + 0.88 * _hash(i, 17)
				var basis: Basis = Basis(Vector3.UP, _hash(i, 19) * TAU).scaled(Vector3(sc, sc, sc))
				trees.append(Transform3D(basis, _local(p, h - 0.1)))
				tree_tints.append(_foliage_tint(_hash(i, 23), _hash(i, 29), false))
			else:
				var sx: float = 0.55 + 1.10 * _hash(i, 24)
				var sy: float = sx * (0.72 + 0.52 * _hash(i, 26))
				var basis_s: Basis = Basis(Vector3.UP, _hash(i, 20) * TAU).scaled(Vector3(sx, sy, sx))
				shrubs.append(Transform3D(basis_s, _local(p, h - 0.08)))
				shrub_tints.append(_foliage_tint(_hash(i, 27), _hash(i, 33), true))
	# 2. Stage 8 E3 (V6): roadside avenue trees and verge bush clusters.
	var keys: Array = pieces.keys()
	keys.sort()
	for k: Variant in keys:
		var s: RoadSegment = net.segments[int(k)]
		if s.bridge or s.cls == &"expressway":
			continue
		var list: PackedInt32Array = pieces[k]
		for pi: int in list:
			var c0: float = s.cum[pi]
			var c1: float = s.cum[pi + 1]
			# Avenue neem trees every ~48 m along rural corridors.
			if not s.is_local:
				var t_step: float = 48.0
				var at_t: float = ceilf(c0 / t_step) * t_step
				while at_t < c1:
					for side: float in [-1.0, 1.0]:
						var seed_i: int = int(at_t / t_step) * 2 + (1 if side > 0.0 else 0) + s.id * 4099
						if _hash(seed_i, 41) < 0.42:
							continue
						var p_t: Vector2 = s.point_at(at_t) + s.left_at(at_t) * side * (s.half_width() + 6.5 + 2.5 * _hash(seed_i, 43))
						if not rect.has_point(p_t) or not relief.is_land(p_t) or not _clear_of_roads(p_t, 5.5):
							continue
						var h_t: float = ground_height(p_t)
						if h_t < 1.0:
							continue
						var sc_t: float = 0.68 + 0.72 * _hash(seed_i, 47)
						var b_t: Basis = Basis(Vector3.UP, _hash(seed_i, 53) * TAU).scaled(Vector3(sc_t, sc_t, sc_t))
						trees.append(Transform3D(b_t, _local(p_t, h_t - 0.1)))
						tree_tints.append(_foliage_tint(_hash(seed_i, 59), _hash(seed_i, 61), false))
					at_t += t_step
			# Verge bushes every ~22 m along shoulders.
			var b_step: float = 22.0
			var at_b: float = ceilf(c0 / b_step) * b_step
			while at_b < c1:
				for side_b: float in [-1.0, 1.0]:
					var b_i: int = int(at_b / b_step) * 2 + (1 if side_b > 0.0 else 0) + s.id * 6151
					if _hash(b_i, 67) < 0.48:
						continue
					var p_b: Vector2 = s.point_at(at_b) + s.left_at(at_b) * side_b * (s.half_width() + 3.4 + 4.2 * _hash(b_i, 71))
					if not rect.has_point(p_b) or not relief.is_land(p_b) or not _clear_of_roads(p_b, 2.4):
						continue
					var h_b: float = ground_height(p_b)
					if h_b < 1.0:
						continue
					var sbx: float = 0.48 + 0.95 * _hash(b_i, 73)
					var sby: float = sbx * (0.68 + 0.48 * _hash(b_i, 79))
					var b_s: Basis = Basis(Vector3.UP, _hash(b_i, 83) * TAU).scaled(Vector3(sbx, sby, sbx))
					shrubs.append(Transform3D(b_s, _local(p_b, h_b - 0.08)))
					shrub_tints.append(_foliage_tint(_hash(b_i, 89), _hash(b_i, 97), true))
				at_b += b_step
	return {"trees": trees, "shrubs": shrubs, "tree_tints": tree_tints, "shrub_tints": shrub_tints}


# ---------------------------------------------------------------- buildings

## Stage 8 E3 (V6): town frontage along urban/town streets, highway ribbon
## frontage entering/leaving settlements (such as Dharashiv on NH52), and
## small house clusters at roadside villages.
func _buildings(pieces: Dictionary) -> Dictionary:
	var houses: Array[Transform3D] = []
	var shops: Array[Transform3D] = []
	var boxes: Array = []    # [Transform3D, Vector3 size]: main masses (collision + occluders)
	var details: Array = []  # [Transform3D, Vector3 size]: stairs, awnings (collision only)
	var rect: Rect2 = Rect2(origin, Vector2(TILE, TILE))
	var keys: Array = pieces.keys()
	keys.sort()
	for k: Variant in keys:
		var s: RoadSegment = net.segments[int(k)]
		if s.bridge or s.cls == &"expressway":
			continue
		var is_village: bool = s.cls == &"village"
		var is_corridor: bool = not s.is_local
		var list: PackedInt32Array = pieces[k]
		for i: int in list:
			var c0: float = s.cum[i]
			var c1: float = s.cum[i + 1]
			var step_m: float = 30.0 if is_corridor else BUILDING_STEP
			var first: float = ceilf(c0 / step_m) * step_m
			var at: float = first
			while at < c1:
				var p: Vector2 = s.point_at(at)
				var info: Array = _near_settlement_info(p)
				var dist_c: float = float(info[0])
				var s_kind: StringName = info[1]
				var max_corridor_r: float = 1050.0 if (s_kind == &"metro" or s_kind == &"city" or s_kind == &"port") else 680.0
				if is_corridor and dist_c > max_corridor_r:
					at += step_m
					continue
				if is_village and p.distance_to(net.nodes[s.b].pos) > 190.0:
					at += step_m
					continue
				for side: float in [-1.0, 1.0]:
					var idx: int = int(at / step_m) * 2 + (1 if side > 0.0 else 0) + s.id * 7919
					var skip_prob: float = 0.52 if is_village else (0.38 if is_corridor else 0.25)
					if _hash(idx, 31) < skip_prob:
						continue
					var left: Vector2 = s.left_at(at)
					var shop: bool = (not is_village) and dist_c < (420.0 if is_corridor else 900.0) and _hash(idx, 37) < 0.68
					var depth: float = 8.0 if shop else 10.0
					var extra_gap: float = 6.5 if is_corridor else 4.0
					var setback: float = s.half_width() + extra_gap + depth * 0.5
					var q: Vector2 = p + left * side * setback
					if not rect.has_point(q) or not relief.is_land(q) or not _clear_of_roads(q, depth * 0.5 + 1.2):
						continue
					var face: Vector2 = -left * side
					var basis: Basis = Basis.looking_at(Vector3(-face.x, 0, -face.y), Vector3.UP)
					var h: float = ground_height(q)
					var xf: Transform3D = Transform3D(basis, _local(q, h - 0.2))
					(shops if shop else houses).append(xf)
					var cols: Array = KitDims.BUILDING_COLLIDERS[&"shop" if shop else &"house"]
					for ci: int in cols.size():
						var e: Array = cols[ci]
						(boxes if ci == 0 else details).append([xf.translated_local(e[0]), e[1]])
				at += step_m
	return {"houses": houses, "shops": shops, "boxes": boxes, "details": details, "occluder": box_occluder(boxes)}


## Occluder geometry for building boxes ([Transform3D centre, Vector3 size]).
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


# --------------------------------------------------------- roadside dressing

## Stage 8 E3 (V6): deterministic km stones (1 km and 200 m), utility-pole
## lines, and W-beam guardrails on embankments, ghats and bridges.
func _dressing(pieces: Dictionary) -> Dictionary:
	var km_stones: Array[Transform3D] = []
	var km_colors: PackedColorArray = PackedColorArray()
	var poles: Array[Transform3D] = []
	var guardrails: Array[Transform3D] = []
	var rect: Rect2 = Rect2(origin, Vector2(TILE, TILE))
	var keys: Array = pieces.keys()
	keys.sort()
	for k: Variant in keys:
		var s: RoadSegment = net.segments[int(k)]
		var list: PackedInt32Array = pieces[k]
		var hw: float = s.half_width()
		var node_a: RoadNode = net.nodes[s.a]
		var node_b: RoadNode = net.nodes[s.b]
		for pi: int in list:
			var c0: float = s.cum[pi]
			var c1: float = s.cum[pi + 1]
			# 1. 1 km and 200 m stones on non-local corridors (left verge).
			if not s.is_local and not s.bridge:
				var at_m: float = ceilf(c0 / KM_STONE_STEP) * KM_STONE_STEP
				while at_m < c1:
					if at_m > 30.0 and at_m < s.length - 30.0:
						var pm: Vector2 = s.point_at(at_m)
						var left_m: Vector2 = s.left_at(at_m)
						var fwd_m: Vector2 = s.tangent_at(at_m)
						var qm: Vector2 = pm + left_m * (hw + 1.45)
						if rect.has_point(qm) and relief.is_land(qm) and _clear_of_roads(qm, 0.6):
							var is_major: bool = posmod(int(roundf(at_m / KM_STONE_STEP)), 5) == 0
							var sc_m: float = 1.12 if is_major else 0.62
							var b_m: Basis = Basis.looking_at(Vector3(fwd_m.x, 0, fwd_m.y), Vector3.UP).scaled(Vector3(sc_m, sc_m, sc_m))
							km_stones.append(Transform3D(b_m, _local(qm, ground_height(qm) - 0.04)))
							if not is_major:
								km_colors.append(Color("dfddd4"))
							elif s.cls == &"expressway":
								km_colors.append(Color("1f5fbf"))
							elif s.cls == &"sh2":
								km_colors.append(Color("1a7a42"))
							else:
								km_colors.append(Color("f0b818"))
					at_m += KM_STONE_STEP
			# 2. Utility-pole lines along corridors and town roads (right verge).
			if not s.bridge and s.cls != &"expressway" and s.cls != &"village":
				var at_p: float = ceilf(c0 / POLE_STEP) * POLE_STEP
				while at_p < c1:
					var pp: Vector2 = s.point_at(at_p)
					if pp.distance_to(node_a.pos) > 22.0 and pp.distance_to(node_b.pos) > 22.0:
						var left_p: Vector2 = s.left_at(at_p)
						var fwd_p: Vector2 = s.tangent_at(at_p)
						var qp: Vector2 = pp - left_p * (hw + 4.2)
						if rect.has_point(qp) and relief.is_land(qp) and _clear_of_roads(qp, 2.0):
							var b_p: Basis = Basis.looking_at(Vector3(fwd_p.x, 0, fwd_p.y), Vector3.UP)
							poles.append(Transform3D(b_p, _local(qp, ground_height(qp) - 0.25)))
					at_p += POLE_STEP
			# 3. W-beam guardrails on bridges, ghat hairpins and raised embankments.
			if s.cls != &"village":
				var at_g: float = ceilf(c0 / GUARDRAIL_STEP) * GUARDRAIL_STEP
				while at_g + 0.5 < c1:
					var pg: Vector2 = s.point_at(at_g)
					if (_clears_markings(node_a) and pg.distance_to(node_a.pos) < MARK_CLEAR + hw) \
							or (_clears_markings(node_b) and pg.distance_to(node_b.pos) < MARK_CLEAR + hw):
						at_g += GUARDRAIL_STEP
						continue
					var rh_g: float = s.height_at_s(at_g)
					var left_g: Vector2 = s.left_at(at_g)
					var fwd_g: Vector2 = s.tangent_at(at_g)
					for side_g: float in [-1.0, 1.0]:
						var out_probe: Vector2 = pg + left_g * side_g * (hw + 9.0)
						var drop: float = rh_g - relief.height_at(out_probe)
						if not s.bridge and s.ghat == &"" and drop < 2.2:
							continue
						var qg: Vector2 = pg + left_g * side_g * (hw - 0.15)
						if not rect.has_point(qg) or _near_poi_driveway(qg):
							continue
						# prop_crash_barrier length is along local Z (4 m) and post/beam face inward.
						var b_g: Basis = Basis.looking_at(Vector3(fwd_g.x * side_g, 0, fwd_g.y * side_g), Vector3.UP)
						guardrails.append(Transform3D(b_g, _local(qg, rh_g)))
					at_g += GUARDRAIL_STEP
	return {"km_stones": km_stones, "km_colors": km_colors, "poles": poles, "guardrails": guardrails}


func _near_poi_driveway(p: Vector2) -> bool:
	for y: Dictionary in _near_yards:
		var l: Vector2 = YardRules.to_yard(y, p)
		if absf(l.x) < YardRules.APRON_HALF_W + 4.0 and l.y > YardRules.APRON_NEAR - 4.0 and l.y < YardRules.BAY_BACK + 4.0:
			return true
	for poi: RoadPoi in _near_pois:
		if p.distance_to(poi.pos) < 26.0:
			return true
	return false


# -------------------------------------------------------------------- signs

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
			var q: Vector2 = p + left * (s.half_width() + 2.0)
			var dest: Array = _next_place(s, dir)
			var basis: Basis = Basis.looking_at(Vector3(fwd.x, 0, fwd.y), Vector3.UP)
			var xf: Transform3D = Transform3D(basis, _local(q, s.height_at_s(at)))
			if s.ghat != &"":
				out.append({"kind": &"warning", "xform": xf, "text_key": &"WORLD_SIGN_GHAT_SECTION_AHEAD", "args": {}})
			elif not dest.is_empty():
				out.append({"kind": &"direction", "xform": xf, "place_key": StringName(dest[0]), "km": int(roundf(float(dest[1]))),
					"nh": s.nh, "color": s.sign_color})
	return out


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


func _pois_near(r: Rect2) -> Array[RoadPoi]:
	var out: Array[RoadPoi] = []
	for poi: RoadPoi in net.pois:
		if r.has_point(poi.pos) and poi.side != 0 and YardRules.yard(net, poi).is_empty():
			out.append(poi)
	return out


## Stage 8 E3 (V6): flared paved apron and shoulder driveway for every
## non-yard roadside POI (fuel pumps, dhabas, rest stops, landmarks, weighbridges).
func _poi_aprons() -> Dictionary:
	var apron: Dictionary = _surface()
	var paint: Dictionary = _surface()
	var rect: Rect2 = Rect2(origin, Vector2(TILE, TILE))
	var count: int = 0
	for poi: RoadPoi in net.pois:
		if not rect.has_point(poi.pos):
			continue
		if not YardRules.yard(net, poi).is_empty():
			continue
		if poi.kind == &"toll":
			continue
		var s: RoadSegment = net.segments[poi.segment]
		var side_sign: float = float(poi.side) if poi.side != 0 else 1.0
		var outward: Vector2 = s.left_at(poi.s) * side_sign
		var along: Vector2 = s.tangent_at(poi.s)
		var center_road: Vector2 = s.point_at(poi.s)
		var d_near: float = maxf(s.half_width() - 0.35, 1.5)
		var d_far: float = s.half_width() + (12.0 if poi.kind == &"weighbridge" else 28.0)
		var w_near: float = 19.0 if poi.kind == &"weighbridge" else 22.0
		var w_far: float = 10.0 if poi.kind == &"weighbridge" else 15.0
		var nx: int = 8
		var nd: int = 6
		var road_h: float = s.height_at_s(poi.s)
		var grid: Array[Vector3] = []
		for jd: int in nd + 1:
			var vf: float = float(jd) / float(nd)
			var dist_out: float = lerpf(d_near, d_far, vf)
			var half_span: float = lerpf(w_near, w_far, vf)
			for ix: int in nx + 1:
				var uf: float = float(ix) / float(nx)
				var lat: float = lerpf(-half_span, half_span, uf)
				var g: Vector2 = center_road + along * lat + outward * dist_out
				var gh: float = maxf(terrain_mesh_height(g), ground_height(g)) + YARD_LIFT
				var h_pt: float = lerpf(road_h + 0.01, gh, smoothstep(0.0, 0.45, vf))
				grid.append(_local(g, h_pt))
		for jd2: int in nd:
			for ix2: int in nx:
				var k: int = jd2 * (nx + 1) + ix2
				var uv: Array[Vector2] = [Vector2(ix2, jd2) * 0.5, Vector2(ix2 + 1, jd2) * 0.5, Vector2(ix2 + 1, jd2 + 1) * 0.5, Vector2(ix2, jd2 + 1) * 0.5]
				_quad(apron, grid[k], grid[k + 1], grid[k + nx + 2], grid[k + nx + 1], Vector3.UP, uv)
		# White edge tapers guiding the driver off and back onto the shoulder.
		for edge_ix: int in [0, nx]:
			for jd3: int in nd:
				var p_a: Vector3 = grid[jd3 * (nx + 1) + edge_ix] + Vector3(0, PAINT_LIFT, 0)
				var p_b: Vector3 = grid[(jd3 + 1) * (nx + 1) + edge_ix] + Vector3(0, PAINT_LIFT, 0)
				var in_dir: Vector3 = (grid[jd3 * (nx + 1) + nx / 2] - p_a)
				in_dir.y = 0.0
				in_dir = in_dir.normalized() * 0.16
				var uv_l: Array[Vector2] = [Vector2.ZERO, Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
				_quad(paint, p_a, p_a + in_dir, p_b + in_dir, p_b, Vector3.UP, uv_l)
		count += 1
	var col: PackedVector3Array = apron["verts"]
	return {"count": count, "apron": apron, "paint": paint, "collision": col.duplicate()}


# -------------------------------------------------------------------- yards

func _yards() -> Dictionary:
	var apron: Dictionary = _surface()
	var paint: Dictionary = _surface()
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
		var b0: float = YardRules.BAY_BACK - YardRules.BAY_LEN
		var b1: float = YardRules.BAY_BACK - 0.3
		var hw: float = YardRules.BAY_HALF_W
		for seg: Array in [[Vector2(-hw, b0), Vector2(-hw, b1)], [Vector2(hw, b0), Vector2(hw, b1)], [Vector2(-hw, b1), Vector2(hw, b1)]]:
			_yard_line(paint, y, seg[0], seg[1])
	var col: PackedVector3Array = apron["verts"]
	return {"count": count, "apron": apron, "paint": paint, "collision": col.duplicate()}


static func _yard_lift(ld: float) -> float:
	var e: float = ld + RoadsidePlanner.SETBACK_M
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
