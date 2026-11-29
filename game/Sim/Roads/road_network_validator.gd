class_name RoadNetworkValidator
extends RefCounted
## Structural checks on a compiled RoadNetwork (world-geography section 4,
## stage-0 report section 10 "road-graph validation"). Returns readable error
## strings; an empty list means the network is valid. Used by the GUT suite
## and by WorldData/tools as a build gate.

## Grade checks use a 50 m window; this tolerance absorbs profile smoothing.
const GRADE_TOLERANCE: float = 1.05
## Pieces of different segments closer than their half-widths count as
## touching; they must meet at a shared node or be grade separated.
const OVERLAP_JUNCTION_RADIUS: float = 90.0
const MIN_SEPARATION_M: float = 4.0
## Launch targets (world-geography section 3), allowed band.
const POI_TARGETS: Dictionary = {
	&"toll": [16, 26], &"dhaba": [34, 48], &"fuel": [38, 54], &"workshop": [20, 20],
	&"dealership": [8, 8], &"depot_plot": [10, 10], &"weighbridge": [6, 6],
	&"transport_nagar": [6, 6], &"vishram_ghar": [10, 10],
}
## A representative city per region; all pairs must be mutually routable.
const REGION_HUBS: Dictionary = {
	&"konkan": &"mumbai", &"desh": &"pune", &"marathwada": &"dharashiv",
	&"vidarbha": &"nagpur", &"gujarat": &"ahmedabad", &"southern": &"hyderabad",
}

var data: WorldData
var net: RoadNetwork
var relief: MacroRelief
var errors: PackedStringArray = []


func _init(world_data: WorldData, network: RoadNetwork, macro_relief: MacroRelief) -> void:
	data = world_data
	net = network
	relief = macro_relief


func validate() -> PackedStringArray:
	errors.clear()
	_check_build_warnings()
	_check_components()
	_check_regions()
	_check_corridor_places()
	_check_segments()
	_check_grades()
	_check_overlaps()
	_check_pois()
	_check_routes()
	return errors


func _check_build_warnings() -> void:
	for w: String in net.build_warnings:
		errors.append("build warning: " + w)


func _check_components() -> void:
	var comps: Array[PackedInt32Array] = net.components()
	if comps.size() != 1:
		var sizes: PackedInt32Array = []
		for c: PackedInt32Array in comps:
			sizes.append(c.size())
		errors.append("network has %d components (sizes %s), expected 1" % [comps.size(), sizes])


func _check_regions() -> void:
	var seen: Dictionary = {}
	for n: RoadNode in net.nodes:
		if n.place_id != &"" and data.places.has(n.place_id):
			seen[data.places[n.place_id]["region"]] = true
	for r: StringName in WorldData.REGIONS:
		if not seen.has(r):
			errors.append("region %s has no road-connected place" % r)


func _check_corridor_places() -> void:
	for cv: Variant in data.corridors_doc.get("corridors", []):
		var c: Dictionary = cv
		for leg: Variant in c.get("legs", []):
			for i: int in 2:
				var pid: StringName = StringName(str((leg as Array)[i]))
				if net.node(pid) == null:
					errors.append("corridor %s: place %s has no node" % [c.get("id", "?"), pid])


func _check_segments() -> void:
	for s: RoadSegment in net.segments:
		if s.points.size() < 2 or s.points.size() != s.heights.size() or s.cum.size() != s.points.size():
			errors.append("segment %d: malformed arrays" % s.id)
			continue
		if s.length <= 0.0 or s.real_km <= 0.0:
			errors.append("segment %d: non-positive length/real_km" % s.id)
		if s.points[0].distance_to(net.nodes[s.a].pos) > 0.01 or s.points[s.points.size() - 1].distance_to(net.nodes[s.b].pos) > 0.01:
			errors.append("segment %d: endpoints do not match nodes" % s.id)
		var off_land: int = 0
		for i: int in range(0, s.points.size(), 10):
			if not relief.is_land(s.points[i]):
				off_land += 1
		if off_land > 0 and not s.bridge:
			# Only legs flagged "bridge" in corridors.json may cross water.
			errors.append("segment %d (%s %s): %d samples off land" % [s.id, s.corridor, s.cls, off_land])


func _check_grades() -> void:
	var ghats: Dictionary = data.corridors_doc.get("ghats", {})
	for s: RoadSegment in net.segments:
		var lim: float
		if s.ghat != &"":
			lim = float((ghats.get(String(s.ghat), {}) as Dictionary).get("max_grade", 0.08))
		else:
			lim = float(data.road_class(s.cls).get("max_grade", 0.07))
		var g: float = s.max_grade()
		if g > lim * GRADE_TOLERANCE:
			errors.append("segment %d (%s %s %s): grade %.3f > limit %.3f" % [s.id, s.corridor, s.cls, s.ghat, g, lim])


func _check_overlaps() -> void:
	var reported: Dictionary = {}
	for s: RoadSegment in net.segments:
		for i: int in range(0, s.points.size() - 1, 2):
			var p: Vector2 = s.points[i]
			for code: int in net.pieces_near(p, 40.0):
				var oid: int = RoadNetwork.code_segment(code)
				if oid <= s.id:
					continue
				var o: RoadSegment = net.segments[oid]
				var j: int = RoadNetwork.code_piece(code)
				var q: Vector2 = Geometry2D.get_closest_point_to_segment(p, o.points[j], o.points[j + 1])
				if p.distance_to(q) > s.half_width() + o.half_width():
					continue
				if _near_shared_node(s, o, p):
					continue
				var dh: float = absf(s.heights[i] - lerpf(o.heights[j], o.heights[j + 1], 0.5))
				if dh >= MIN_SEPARATION_M:
					continue
				var key: String = "%d-%d" % [s.id, oid]
				if reported.has(key):
					continue
				reported[key] = true
				errors.append("segments %d (%s) and %d (%s) overlap at (%.0f, %.0f) without a junction (dh %.1f m)" % [s.id, s.corridor, oid, o.corridor, p.x, p.y, dh])


func _near_shared_node(s: RoadSegment, o: RoadSegment, p: Vector2) -> bool:
	for n: int in [s.a, s.b]:
		if n == o.a or n == o.b:
			if net.nodes[n].pos.distance_to(p) < OVERLAP_JUNCTION_RADIUS:
				return true
	# Parallel carriageways / pieces meeting through a third short segment.
	for n2: int in [s.a, s.b, o.a, o.b]:
		if net.nodes[n2].pos.distance_to(p) < OVERLAP_JUNCTION_RADIUS * 0.5:
			return true
	return false


func _check_pois() -> void:
	var counts: Dictionary = {}
	for poi: RoadPoi in net.pois:
		counts[poi.kind] = int(counts.get(poi.kind, 0)) + 1
		if poi.name_key == &"":
			errors.append("poi %d (%s) has no name key" % [poi.id, poi.kind])
		if not relief.is_land(poi.pos):
			errors.append("poi %d (%s at %s) is off land" % [poi.id, poi.kind, poi.place_id])
		if poi.kind == RoadPoi.KIND_TOLL and poi.charge_real_km <= 0.0:
			errors.append("toll %d charges for no distance" % poi.id)
	for kind: StringName in POI_TARGETS:
		var band: Array = POI_TARGETS[kind]
		var n: int = int(counts.get(kind, 0))
		if n < int(band[0]) or n > int(band[1]):
			errors.append("poi count %s = %d outside target %d-%d" % [kind, n, band[0], band[1]])


func _check_routes() -> void:
	var router: RoadRouter = RoadRouter.new(net)
	var hubs: Array = REGION_HUBS.values()
	for i: int in hubs.size():
		for j: int in hubs.size():
			if i == j:
				continue
			var r: RoadRoute = router.find_places(hubs[i], hubs[j], RoadRouter.Metric.TIME)
			if not r.found:
				errors.append("no route %s -> %s" % [hubs[i], hubs[j]])
