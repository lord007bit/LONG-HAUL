class_name RoadNetwork
extends RefCounted
## The compiled road graph: nodes, segments, adjacency and a spatial index of
## polyline pieces for nearest-road and corridor queries. Built by
## RoadNetworkBuilder; read-only afterwards (safe to share across threads).

const INDEX_CELL: float = 250.0

var nodes: Array[RoadNode] = []
var segments: Array[RoadSegment] = []
var node_by_key: Dictionary = {}
var crossings: int = 0
var crossings_no_turn: int = 0
## Roads that cross at different heights without a junction.
var overpasses: int = 0
var build_warnings: PackedStringArray = []
## Roadside points of interest (tolls, dhabas, fuel, Tier-A sites), in a
## deterministic order; see RoadsidePlanner.
var pois: Array[RoadPoi] = []
## Vector2i cell -> PackedInt64Array of (segment_id << 20 | piece_index).
var _index: Dictionary = {}

static var _shared: RoadNetwork = null


## The launch network, built once per process from the shared world data.
static func shared() -> RoadNetwork:
	if _shared == null:
		_shared = RoadNetworkBuilder.new(WorldData.shared(), MacroRelief.shared()).build()
	return _shared


func node(key: StringName) -> RoadNode:
	return node_by_key.get(key, null)


func other_end(seg_id: int, node_id: int) -> int:
	var s: RoadSegment = segments[seg_id]
	return s.b if s.a == node_id else s.a


func build_index() -> void:
	_index.clear()
	for s: RoadSegment in segments:
		for i: int in range(s.points.size() - 1):
			var p0: Vector2 = s.points[i]
			var p1: Vector2 = s.points[i + 1]
			var c0: Vector2i = Vector2i(floori(minf(p0.x, p1.x) / INDEX_CELL), floori(minf(p0.y, p1.y) / INDEX_CELL))
			var c1: Vector2i = Vector2i(floori(maxf(p0.x, p1.x) / INDEX_CELL), floori(maxf(p0.y, p1.y) / INDEX_CELL))
			for cz: int in range(c0.y, c1.y + 1):
				for cx: int in range(c0.x, c1.x + 1):
					var k: Vector2i = Vector2i(cx, cz)
					if not _index.has(k):
						_index[k] = PackedInt64Array()
					var arr: PackedInt64Array = _index[k]
					arr.append((s.id << 20) | i)
					_index[k] = arr


## Piece codes whose cells intersect the square of half-size `radius`.
func pieces_near(p: Vector2, radius: float) -> PackedInt64Array:
	var out: PackedInt64Array = []
	var c0: Vector2i = Vector2i(floori((p.x - radius) / INDEX_CELL), floori((p.y - radius) / INDEX_CELL))
	var c1: Vector2i = Vector2i(floori((p.x + radius) / INDEX_CELL), floori((p.y + radius) / INDEX_CELL))
	var seen: Dictionary = {}
	for cz: int in range(c0.y, c1.y + 1):
		for cx: int in range(c0.x, c1.x + 1):
			var k: Vector2i = Vector2i(cx, cz)
			if not _index.has(k):
				continue
			for code: int in (_index[k] as PackedInt64Array):
				if not seen.has(code):
					seen[code] = true
					out.append(code)
	return out


## Index cells covering the square around `p` (callers that walk the index
## a few cells at a time, e.g. TrafficSim's time-sliced length sums).
func cells_near(p: Vector2, radius: float) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var c0: Vector2i = Vector2i(floori((p.x - radius) / INDEX_CELL), floori((p.y - radius) / INDEX_CELL))
	var c1: Vector2i = Vector2i(floori((p.x + radius) / INDEX_CELL), floori((p.y + radius) / INDEX_CELL))
	for cz: int in range(c0.y, c1.y + 1):
		for cx: int in range(c0.x, c1.x + 1):
			var k: Vector2i = Vector2i(cx, cz)
			if _index.has(k):
				out.append(k)
	return out


func cell_pieces(cell: Vector2i) -> PackedInt64Array:
	return _index.get(cell, PackedInt64Array())


## Pieces intersecting a rectangle (tile queries).
func pieces_in_rect(r: Rect2) -> PackedInt64Array:
	var c: Vector2 = r.get_center()
	return pieces_near(c, maxf(r.size.x, r.size.y) * 0.5)


static func code_segment(code: int) -> int:
	return code >> 20


static func code_piece(code: int) -> int:
	return code & 0xFFFFF


## Nearest road point within max_dist: {seg, s, dist, point, height} or {}.
func nearest(p: Vector2, max_dist: float = 200.0) -> Dictionary:
	var best: Dictionary = {}
	var best_d: float = max_dist
	for code: int in pieces_near(p, max_dist):
		var s: RoadSegment = segments[code_segment(code)]
		var i: int = code_piece(code)
		var q: Vector2 = Geometry2D.get_closest_point_to_segment(p, s.points[i], s.points[i + 1])
		var d: float = p.distance_to(q)
		if d < best_d:
			best_d = d
			var along: float = s.cum[i] + s.points[i].distance_to(q)
			best = {"seg": s.id, "s": along, "dist": d, "point": q, "height": s.height_at_s(along)}
	return best


func total_length(include_local: bool = true) -> float:
	var t: float = 0.0
	for s: RoadSegment in segments:
		if include_local or not s.is_local:
			t += s.length
	return t


func total_real_km(include_local: bool = true) -> float:
	var t: float = 0.0
	for s: RoadSegment in segments:
		if include_local or not s.is_local:
			t += s.real_km
	return t


## Connected components over all nodes (by node id): Array[PackedInt32Array].
func components() -> Array[PackedInt32Array]:
	var seen: PackedByteArray = []
	seen.resize(nodes.size())
	var out: Array[PackedInt32Array] = []
	for start: int in nodes.size():
		if seen[start] != 0:
			continue
		var comp: PackedInt32Array = []
		var stack: PackedInt32Array = [start]
		seen[start] = 1
		while not stack.is_empty():
			var n: int = stack[stack.size() - 1]
			stack.remove_at(stack.size() - 1)
			comp.append(n)
			for sid: int in nodes[n].segments:
				var o: int = other_end(sid, n)
				if seen[o] == 0:
					seen[o] = 1
					stack.append(o)
		out.append(comp)
	return out


## Deterministic fingerprint of the compiled geometry (tests, saves).
func fingerprint() -> String:
	var ctx: HashingContext = HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	for s: RoadSegment in segments:
		ctx.update(("%d|%s|%d|%d|%d|%.3f|%.3f;" % [s.id, s.cls, s.a, s.b, s.points.size(), s.length, s.real_km]).to_utf8_buffer())
		ctx.update(s.points.to_byte_array())
		ctx.update(s.heights.to_byte_array())
	for poi: RoadPoi in pois:
		ctx.update(("%s|%s|%d|%.2f|%d;" % [poi.kind, poi.name_key, poi.segment, poi.s, poi.side]).to_utf8_buffer())
	return ctx.finish().hex_encode()


func pois_of_kind(kind: StringName) -> Array[RoadPoi]:
	var out: Array[RoadPoi] = []
	for poi: RoadPoi in pois:
		if poi.kind == kind:
			out.append(poi)
	return out


## Segments of one corridor in travel order (builder emission order).
func corridor_segments(corridor: StringName) -> Array[RoadSegment]:
	var out: Array[RoadSegment] = []
	for s: RoadSegment in segments:
		if s.corridor == corridor and not s.is_local:
			out.append(s)
	return out


func corridor_ids() -> Array[StringName]:
	var seen: Dictionary = {}
	var out: Array[StringName] = []
	for s: RoadSegment in segments:
		if not s.is_local and not seen.has(s.corridor):
			seen[s.corridor] = true
			out.append(s.corridor)
	return out
