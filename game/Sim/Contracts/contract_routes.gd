class_name ContractRoutes
extends RefCounted
## Place-to-place routes on the launch road graph for contract generation,
## planning and the autopilot. Results are cached per process (the network is
## read-only and deterministic, so the cache never changes an outcome).
## Planner modes (Route Planning skill): fastest (default), shortest and
## (rank 2) cheapest = diesel + tolls + driver time.

static var _cache: Dictionary = {}
static var _router: RoadRouter = null


static func router() -> RoadRouter:
	if _router == null:
		_router = RoadRouter.new(RoadNetwork.shared())
		var rules: Dictionary = WorldData.shared().poi_rules()
		var axle: TollTariff.AxleClass = TollTariff.axle_class_for(2)
		for p: RoadPoi in _router.net.pois:
			var amt: int = TollTariff.charge_paise(rules, p, axle, true)
			if amt > 0:
				_router.toll_by_segment[p.segment] = int(_router.toll_by_segment.get(p.segment, 0)) + amt
	return _router


static func route(from_place: StringName, to_place: StringName, mode: StringName = &"fastest") -> RoadRoute:
	var key: String = "%s|%s|%s" % [from_place, to_place, mode]
	if _cache.has(key):
		return _cache[key]
	var metric: RoadRouter.Metric = RoadRouter.Metric.TIME
	if mode == &"shortest":
		metric = RoadRouter.Metric.DISTANCE
	elif mode == &"cheapest":
		metric = RoadRouter.Metric.COST
	var r: RoadRoute = router().find_places(from_place, to_place, metric)
	_cache[key] = r
	return r


## Economic km (rounded) between places; -1 when unreachable.
static func econ_km(from_place: StringName, to_place: StringName) -> int:
	if from_place == to_place:
		return 0
	var r: RoadRoute = route(from_place, to_place)
	return roundi(r.real_km) if r.found else -1


## True if the route crosses a named ghat section.
static func crosses_ghat(r: RoadRoute) -> bool:
	var net: RoadNetwork = RoadNetwork.shared()
	for sid: int in r.segments:
		if net.segments[sid].ghat != &"":
			return true
	return false


## Settlement places the route passes through (route order, excluding ends).
static func places_on(r: RoadRoute) -> Array[StringName]:
	var out: Array[StringName] = []
	var net: RoadNetwork = RoadNetwork.shared()
	var wd: WorldData = WorldData.shared()
	for i: int in range(1, r.nodes.size() - 1):
		var pid: StringName = net.nodes[r.nodes[i]].place_id
		if pid != &"" and wd.is_settlement(pid) and not out.has(pid):
			out.append(pid)
	return out


## Region of a place (&"" if unknown).
static func region_of(place: StringName) -> StringName:
	return StringName((WorldData.shared().places.get(place, {}) as Dictionary).get("region", ""))


## Toll for a truck's axle count along a route (paise, FASTag).
static func toll_paise(r: RoadRoute, axles: int) -> int:
	return r.toll_paise(WorldData.shared().poi_rules(), TollTariff.axle_class_for(axles), true)
