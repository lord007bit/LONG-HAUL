class_name ServiceFinder
extends RefCounted
## Nearest roadside service by driving time (Stage 6, A5): after a breakdown
## without the Roadside Rescue skill the player limps to the nearest workshop,
## so the HUD and the map need "which one, and how far by road". Workshops
## are RoadPois with a place; the few nearest by straight line are routed
## (time metric, the truck's own router) and the quickest wins. Pure and
## deterministic: ties break on the POI id.

## How many straight-line candidates are routed. Roads in the Deccan bend,
## but the quickest workshop is always among the four closest.
const CANDIDATES: int = 4


## {poi: RoadPoi, place: StringName, route: RoadRoute, real_km: float,
## hours: float}, or {} when no workshop is reachable from `from_node`.
static func nearest(network: RoadNetwork, router: RoadRouter, from_node: int, g2: Vector2,
		kind: StringName = &"workshop") -> Dictionary:
	if from_node < 0:
		return {}
	var cands: Array[RoadPoi] = []
	for poi: RoadPoi in network.pois_of_kind(kind):
		if poi.place_id != &"" and network.node(poi.place_id) != null:
			cands.append(poi)
	cands.sort_custom(func(a: RoadPoi, b: RoadPoi) -> bool:
		var da: float = a.pos.distance_squared_to(g2)
		var db: float = b.pos.distance_squared_to(g2)
		return da < db if da != db else a.id < b.id)
	var best: Dictionary = {}
	for i: int in mini(CANDIDATES, cands.size()):
		var poi: RoadPoi = cands[i]
		var to: RoadNode = network.node(poi.place_id)
		var r: RoadRoute
		if to.id == from_node:
			r = RoadRoute.new()
			r.found = true
			r.nodes = PackedInt32Array([from_node])
		else:
			r = router.find(from_node, to.id, RoadRouter.Metric.TIME)
		if not r.found:
			continue
		if best.is_empty() or r.hours < float(best["hours"]) - 1e-9 \
				or (absf(r.hours - float(best["hours"])) <= 1e-9 and poi.id < (best["poi"] as RoadPoi).id):
			best = {"poi": poi, "place": poi.place_id, "route": r, "real_km": r.real_km, "hours": r.hours}
	return best
