class_name RoadSegment
extends RefCounted
## One edge of the road graph: a polyline (game x/z metres) with a height
## profile, a cross-section from its road class, and the real-equivalent
## distance the economy uses (world-geography §2.1 "economic distance").
## Lanes follow left-hand traffic: lane 0 is the kerb (slow) lane.

var id: int = -1
var corridor: StringName = &""
var leg_index: int = 0
## Index of the builder prototype this piece came from: pieces of one road
## share it, so "straight on" through a junction keeps the same proto.
var proto: int = -1
var cls: StringName = &"nh2"
## Verified route number ("NH52") or "" (unverified: never displayed).
var nh: String = ""
var label_key: StringName = &""
var a: int = -1
var b: int = -1
var points: PackedVector2Array = []
var heights: PackedFloat32Array = []
var cum: PackedFloat32Array = []
var length: float = 0.0
var real_km: float = 0.0
var ghat: StringName = &""
var ghat_name_key: StringName = &""
var quality: float = 0.8
var lanes_per_dir: int = 1
var lane_w: float = 3.5
var median_w: float = 0.0
var shoulder_w: float = 1.0
var truck_kmh: float = 60.0
var car_kmh: float = 80.0
var surface: StringName = &"asphalt_dry"
var sign_color: StringName = &"green"
var traffic_context: StringName = &"nh_rural"
var marking: StringName = &"dashed"
var density_per_km: float = 10.0
var is_local: bool = false
## The leg crosses open water on a bridge (creeks, the Surajbari bridge on
## NH27); only flagged legs may leave the land mask.
var bridge: bool = false


func econ_scale() -> float:
	return real_km * 1000.0 / maxf(length, 0.001)


## Paved half width from the centreline (lanes + median half + shoulder).
func half_width() -> float:
	return median_w * 0.5 + lanes_per_dir * lane_w + shoulder_w


## Signed lateral offset of a lane centre to the LEFT of the segment's
## forward direction (a -> b). dir = +1 travels a -> b, -1 travels b -> a.
func lane_offset(dir: int, lane: int) -> float:
	var off: float = median_w * 0.5 + (lanes_per_dir - lane - 0.5) * lane_w
	return off if dir > 0 else -off


func speed_limit_kmh(is_truck: bool) -> float:
	var v: float = truck_kmh if is_truck else car_kmh
	if ghat != &"":
		v = minf(v, 40.0)
	return v


func rebuild_cum() -> void:
	cum.resize(points.size())
	var acc: float = 0.0
	for i: int in points.size():
		if i > 0:
			acc += points[i].distance_to(points[i - 1])
		cum[i] = acc
	length = acc


## Index i with cum[i] <= s < cum[i+1] (clamped).
func index_at(s: float) -> int:
	var lo: int = 0
	var hi: int = cum.size() - 1
	if s <= 0.0:
		return 0
	if s >= length:
		return maxi(hi - 1, 0)
	while hi - lo > 1:
		var mid: int = (lo + hi) >> 1
		if cum[mid] <= s:
			lo = mid
		else:
			hi = mid
	return lo


func point_at(s: float) -> Vector2:
	var i: int = index_at(s)
	if points.size() < 2:
		return points[0] if points.size() == 1 else Vector2.ZERO
	var seg_len: float = cum[i + 1] - cum[i]
	var t: float = clampf((s - cum[i]) / seg_len, 0.0, 1.0) if seg_len > 0.0 else 0.0
	return points[i].lerp(points[i + 1], t)


func height_at_s(s: float) -> float:
	var i: int = index_at(s)
	if heights.size() < 2:
		return heights[0] if heights.size() == 1 else 0.0
	var seg_len: float = cum[i + 1] - cum[i]
	var t: float = clampf((s - cum[i]) / seg_len, 0.0, 1.0) if seg_len > 0.0 else 0.0
	return lerpf(heights[i], heights[i + 1], t)


## Unit tangent (x/z) in the a -> b direction.
func tangent_at(s: float) -> Vector2:
	var i: int = index_at(s)
	if points.size() < 2:
		return Vector2.RIGHT
	var d: Vector2 = points[i + 1] - points[i]
	return d.normalized() if d.length_squared() > 0.0 else Vector2.RIGHT


## Unit vector to the left of the a -> b direction (x/z plane, Y up).
func left_at(s: float) -> Vector2:
	var t: Vector2 = tangent_at(s)
	return Vector2(t.y, -t.x)


## World position (x, height, z) of a point at arc length s and lateral
## offset `lateral` (positive = left of a -> b).
func world_at(s: float, lateral: float = 0.0) -> Vector3:
	var p: Vector2 = point_at(s) + left_at(s) * lateral
	return Vector3(p.x, height_at_s(s), p.y)


## Largest absolute grade between consecutive profile points over at least
## `window` metres (short windows exaggerate sampling noise).
func max_grade(window: float = 50.0) -> float:
	var g: float = 0.0
	var j: int = 0
	for i: int in points.size():
		while j < points.size() - 1 and cum[j] - cum[i] < window:
			j += 1
		var run: float = cum[j] - cum[i]
		if run >= window * 0.5:
			g = maxf(g, absf(heights[j] - heights[i]) / run)
	return g
