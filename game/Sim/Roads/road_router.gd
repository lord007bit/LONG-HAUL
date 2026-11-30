class_name RoadRouter
extends RefCounted
## Shortest paths over a RoadNetwork (Dijkstra on directed states).
## A state is "at node N, arrived via segment S", which lets the router honour
## no-turn junctions (straight on only: same builder proto) and forbid
## U-turns except at dead ends. Costs: economic distance (real km) or truck
## driving time at class speed limits. Deterministic (ties break on ids).

enum Metric { DISTANCE, TIME, COST }

## Cheapest-route metric (Stage 5 "cheapest" planner mode): running cost in
## paise of a nominal loaded 2-axle truck = diesel per km + the FASTag tolls
## of the plazas on the segment + the driver's time. Tolls per segment come
## from `toll_by_segment` (seg id -> paise), filled by ContractRoutes.
const COST_DIESEL_PAISE_PER_KM: float = 2400.0
const COST_TIME_PAISE_PER_H: float = 25000.0

var net: RoadNetwork
var toll_by_segment: Dictionary = {}


func _init(network: RoadNetwork) -> void:
	net = network


func find(from_node: int, to_node: int, metric: Metric = Metric.TIME) -> RoadRoute:
	var route: RoadRoute = RoadRoute.new()
	if from_node < 0 or to_node < 0 or from_node >= net.nodes.size() or to_node >= net.nodes.size():
		return route
	if from_node == to_node:
		route.found = true
		route.nodes = PackedInt32Array([from_node])
		return route
	# State index: seg * 2 + (1 if arrived at seg.b else 0). Start uses -1.
	var n_states: int = net.segments.size() * 2
	var dist: PackedFloat64Array = []
	dist.resize(n_states)
	dist.fill(INF)
	var prev: PackedInt32Array = []
	prev.resize(n_states)
	prev.fill(-2)
	var heap: _Heap = _Heap.new()
	for sid: int in net.nodes[from_node].segments:
		var st: int = _state_leaving(sid, from_node)
		var c: float = _metric_cost(net.segments[sid], metric)
		if c < dist[st]:
			dist[st] = c
			prev[st] = -1
			heap.push(c, st)
	var goal_state: int = -1
	while not heap.is_empty():
		var top: Array = heap.pop()
		var d: float = top[0]
		var st2: int = top[1]
		if d > dist[st2]:
			continue
		var seg_id: int = st2 >> 1
		var at: int = _node_of_state(st2)
		if at == to_node:
			goal_state = st2
			break
		var node: RoadNode = net.nodes[at]
		var dead_end: bool = node.segments.size() == 1
		for nsid: int in node.segments:
			if nsid == seg_id and not dead_end:
				continue
			if node.no_turn and net.segments[nsid].proto != net.segments[seg_id].proto:
				continue
			var nst: int = _state_leaving(nsid, at)
			var nd: float = d + _metric_cost(net.segments[nsid], metric)
			if nd < dist[nst] - 1e-9:
				dist[nst] = nd
				prev[nst] = st2
				heap.push(nd, nst)
	if goal_state < 0:
		return route
	var chain: PackedInt32Array = []
	var cur: int = goal_state
	while cur >= 0:
		chain.append(cur)
		cur = prev[cur]
	chain.reverse()
	route.found = true
	route.nodes.append(from_node)
	for st3: int in chain:
		var s: RoadSegment = net.segments[st3 >> 1]
		var forward: bool = (st3 & 1) == 1
		route.segments.append(s.id)
		route.directions.append(1 if forward else -1)
		route.nodes.append(s.b if forward else s.a)
		route.real_km += s.real_km
		route.game_m += s.length
		route.hours += _hours(s)
	route.pois = _pois_along(route)
	return route


func find_places(from_place: StringName, to_place: StringName, metric: Metric = Metric.TIME) -> RoadRoute:
	var a: RoadNode = net.node(from_place)
	var b: RoadNode = net.node(to_place)
	if a == null or b == null:
		return RoadRoute.new()
	return find(a.id, b.id, metric)


func _state_leaving(seg_id: int, from_node: int) -> int:
	# Leaving from a means arriving at b.
	return seg_id * 2 + (1 if net.segments[seg_id].a == from_node else 0)


func _node_of_state(st: int) -> int:
	var s: RoadSegment = net.segments[st >> 1]
	return s.b if (st & 1) == 1 else s.a


static func _hours(s: RoadSegment) -> float:
	return s.real_km / maxf(s.speed_limit_kmh(true), 5.0)


static func _cost(s: RoadSegment, metric: Metric) -> float:
	return s.real_km if metric == Metric.DISTANCE else _hours(s)


func _metric_cost(s: RoadSegment, metric: Metric) -> float:
	if metric != Metric.COST:
		return _cost(s, metric)
	return s.real_km * COST_DIESEL_PAISE_PER_KM + float(toll_by_segment.get(s.id, 0)) + _hours(s) * COST_TIME_PAISE_PER_H


func _pois_along(route: RoadRoute) -> Array[RoadPoi]:
	var by_seg: Dictionary = {}
	for p: RoadPoi in net.pois:
		if not by_seg.has(p.segment):
			by_seg[p.segment] = []
		(by_seg[p.segment] as Array).append(p)
	var out: Array[RoadPoi] = []
	for i: int in route.segments.size():
		var list: Array = by_seg.get(route.segments[i], [])
		if list.is_empty():
			continue
		var fwd: bool = route.directions[i] > 0
		list.sort_custom(func(x: RoadPoi, y: RoadPoi) -> bool: return x.s < y.s if fwd else x.s > y.s)
		for p: RoadPoi in list:
			out.append(p)
	return out


## Minimal binary min-heap of [cost, state] with id tie-break.
class _Heap:
	var keys: PackedFloat64Array = []
	var vals: PackedInt32Array = []

	func is_empty() -> bool:
		return vals.is_empty()

	func _less(i: int, j: int) -> bool:
		return keys[i] < keys[j] or (keys[i] == keys[j] and vals[i] < vals[j])

	func _swap(i: int, j: int) -> void:
		var k: float = keys[i]
		keys[i] = keys[j]
		keys[j] = k
		var v: int = vals[i]
		vals[i] = vals[j]
		vals[j] = v

	func push(k: float, v: int) -> void:
		keys.append(k)
		vals.append(v)
		var i: int = vals.size() - 1
		while i > 0:
			var p: int = (i - 1) >> 1
			if not _less(i, p):
				break
			_swap(i, p)
			i = p

	func pop() -> Array:
		var out: Array = [keys[0], vals[0]]
		var last: int = vals.size() - 1
		_swap(0, last)
		keys.resize(last)
		vals.resize(last)
		var i: int = 0
		while true:
			var l: int = i * 2 + 1
			var r: int = l + 1
			var m: int = i
			if l < last and _less(l, m):
				m = l
			if r < last and _less(r, m):
				m = r
			if m == i:
				break
			_swap(i, m)
			i = m
		return out
