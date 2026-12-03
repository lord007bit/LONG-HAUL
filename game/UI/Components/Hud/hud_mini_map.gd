class_name HudMiniMap
extends Control
## Heading-up vector mini-map for WorldHud (Stage 8 E5, item-e-audit G2):
## renders nearby road corridors, active GPS route segments, nearby roadside
## POIs, a north compass pointer and the player truck chevron.

const SCENE: String = "res://UI/Components/Hud/hud_mini_map.tscn"
const VIEW_RADIUS_M: float = 1800.0

var _network: RoadNetwork = null
var _pos: Vector2 = Vector2.ZERO
var _heading_rad: float = 0.0
var _route_set: Dictionary = {}


static func create() -> HudMiniMap:
	return Kit.instantiate(SCENE) as HudMiniMap


func set_map_state(network: RoadNetwork, pos: Vector2, heading_rad: float, route: RoadRoute) -> void:
	_network = network
	_pos = pos
	_heading_rad = heading_rad
	_route_set.clear()
	if route != null:
		for sid: int in route.segments:
			_route_set[sid] = true
	visible = _network != null
	if visible:
		queue_redraw()


func _to_mini(world_pt: Vector2, center: Vector2, scale_px: float, cos_h: float, sin_h: float) -> Vector2:
	var d: Vector2 = (world_pt - _pos) * scale_px
	# Truck forward (+Z in world_at / heading_rad = atan2(fwd.x, -fwd.z)) maps up (-Y on screen).
	var rx: float = d.x * cos_h - d.y * sin_h
	var ry: float = d.x * sin_h + d.y * cos_h
	return center + Vector2(rx, ry)


func _draw() -> void:
	var rect: Rect2 = Rect2(Vector2.ZERO, size)
	draw_rect(rect, Color(0.05, 0.08, 0.10, 0.88))
	draw_rect(rect, Color(0.28, 0.34, 0.40, 0.75), false, 1.2)
	if _network == null:
		return
	var center: Vector2 = size * 0.5 + Vector2(0.0, 10.0)
	var scale_px: float = (minf(size.x, size.y) * 0.56) / VIEW_RADIUS_M
	var cos_h: float = cos(-_heading_rad)
	var sin_h: float = sin(-_heading_rad)
	var cull_r2: float = (VIEW_RADIUS_M * 1.65) * (VIEW_RADIUS_M * 1.65)

	# Nearby road corridors (decimated polylines)
	for seg: RoadSegment in _network.segments:
		if seg.points.size() < 2:
			continue
		var mid: Vector2 = seg.points[seg.points.size() / 2]
		if mid.distance_squared_to(_pos) > cull_r2 and seg.points[0].distance_squared_to(_pos) > cull_r2 \
				and seg.points[seg.points.size() - 1].distance_squared_to(_pos) > cull_r2:
			continue
		var on_route: bool = _route_set.has(seg.id)
		var col: Color = Color(0.98, 0.76, 0.22, 0.96) if on_route else (
			Color(0.46, 0.52, 0.58, 0.65) if seg.is_local else Color(0.68, 0.74, 0.80, 0.82))
		var width_px: float = 3.0 if on_route else (1.3 if seg.is_local else 2.0)
		var stride: int = maxi(1, seg.points.size() / 18)
		var prev: Vector2 = _to_mini(seg.points[0], center, scale_px, cos_h, sin_h)
		var idx: int = stride
		while idx < seg.points.size():
			var cur: Vector2 = _to_mini(seg.points[idx], center, scale_px, cos_h, sin_h)
			draw_line(prev, cur, col, width_px, true)
			prev = cur
			idx += stride
		var last_pt: Vector2 = _to_mini(seg.points[seg.points.size() - 1], center, scale_px, cos_h, sin_h)
		if prev.distance_squared_to(last_pt) > 0.5:
			draw_line(prev, last_pt, col, width_px, true)

	# Nearby POIs
	var poi_r2: float = VIEW_RADIUS_M * VIEW_RADIUS_M
	for poi: RoadPoi in _network.pois:
		if poi.pos.distance_squared_to(_pos) > poi_r2:
			continue
		var p2: Vector2 = _to_mini(poi.pos, center, scale_px, cos_h, sin_h)
		if not rect.grow(-3.0).has_point(p2):
			continue
		var pcol: Color = Color(0.38, 0.84, 0.96, 0.9) if poi.kind == RoadPoi.KIND_FUEL else (
			Color(0.96, 0.62, 0.24, 0.9) if poi.kind == &"workshop" else Color(0.76, 0.86, 0.52, 0.8))
		draw_circle(p2, 2.3, pcol)

	# North pointer in top-right corner
	var nc: Vector2 = Vector2(size.x - 14.0, 14.0)
	var ndir: Vector2 = Vector2(sin(-_heading_rad), -cos(-_heading_rad))
	draw_circle(nc, 8.5, Color(0.10, 0.14, 0.18, 0.9))
	draw_line(nc, nc + ndir * 6.5, Color(0.95, 0.32, 0.28, 1.0), 2.0, true)

	# Player truck chevron at center
	var pts: PackedVector2Array = PackedVector2Array([
		center + Vector2(0.0, -6.5),
		center + Vector2(5.0, 5.0),
		center + Vector2(0.0, 2.5),
		center + Vector2(-5.0, 5.0),
	])
	draw_colored_polygon(pts, Color(0.98, 0.98, 1.0, 1.0))
