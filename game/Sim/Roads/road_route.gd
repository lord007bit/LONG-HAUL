class_name RoadRoute
extends RefCounted
## Result of RoadRouter.find(): an ordered chain of segments through nodes.

var found: bool = false
## Node ids from start to goal (segments.size() + 1 entries when found).
var nodes: PackedInt32Array = []
## Segment ids in travel order.
var segments: PackedInt32Array = []
## +1 when the segment is driven a->b, -1 when b->a.
var directions: PackedInt32Array = []
var real_km: float = 0.0
var game_m: float = 0.0
## Truck driving time at class speed limits, real hours.
var hours: float = 0.0
## Tolls, dhabas, fuel and sites passed, in travel order (RoadPoi).
var pois: Array[RoadPoi] = []


func toll_plazas() -> Array[RoadPoi]:
	var out: Array[RoadPoi] = []
	for p: RoadPoi in pois:
		if p.kind == RoadPoi.KIND_TOLL:
			out.append(p)
	return out


func toll_paise(rules: Dictionary, axle: TollTariff.AxleClass, has_fastag: bool = true) -> int:
	var sum: int = 0
	for p: RoadPoi in toll_plazas():
		sum += TollTariff.charge_paise(rules, p, axle, has_fastag)
	return sum
