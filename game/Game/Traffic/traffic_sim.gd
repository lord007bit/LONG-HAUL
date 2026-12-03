class_name TrafficSim
extends RefCounted
## Traffic AI v1 (stage-0 report section 10): kinematic agents on the road
## graph around a focus point.
##  * Longitudinal: IDM (Treiber) with per-class parameters.
##  * Lane choice on multi-lane carriageways: MOBIL (politeness, safe decel).
##  * Undivided roads: overtaking through the opposing lane when the
##    oncoming gap is long enough (and abort when it closes).
##  * Two-wheelers and cycles use a sub-lane lateral position (kerb side and
##    shoulder) and filter past wider vehicles when there is room.
##  * Spawning keeps the per-segment density from TrafficMacro and uses its
##    deficit-weighted class pick, so the presence mix converges to the
##    context's share table (verified by the headless mix probe test).
## No rendering and no physics here; TrafficSystem draws and collides.

const SPAWN_RADIUS: float = 900.0
const DESPAWN_RADIUS: float = 1150.0
## New agents appear outside this distance once the area is populated.
const SPAWN_MIN_DIST: float = 450.0
const AHEAD_MIN_DIST: float = 280.0
const BEHIND_DESPAWN: float = 340.0
const INITIAL_MIN_DIST: float = 40.0
## In towns and villages vehicles also join and leave the road at junctions
## closer to the player (side lanes), which keeps the local mix right.
const JUNCTION_MIN_DIST: float = 150.0
const LOCAL_CONTEXTS: Array[StringName] = [&"town", &"village", &"sh_rural"]
const MAX_AGENTS: int = 200
const LOOKAHEAD: float = 160.0
const LATERAL_SPEED: float = 1.2
const MOBIL_THRESHOLD: float = 0.2
const MOBIL_B_SAFE: float = 4.0
const OVERTAKE_SLOWER: float = 0.75
const OVERTAKE_SAFE_TIME: float = 9.0
const SPAWN_PER_STEP: int = 6
const TINTS: Array[Color] = [Color("f2f2f0"), Color("c7c9cc"), Color("2c2f36"), Color("9a1d1d"), Color("1e4f9a"),
	Color("6b6f73"), Color("d8c9a0"), Color("2f6b3a"), Color("d6a21d"), Color("7a3e8c")]

var network: RoadNetwork
var macro: TrafficMacro
var relief: MacroRelief
var agents: Array[TrafficAgent] = []
var focus: Vector2 = Vector2.ZERO
var hour: int = 12
var cane_season: bool = false
var rain_by_region: Dictionary = {}
var player: TrafficAgent = null
var density_scale: float = 1.0
var _player_fwd: Vector2 = Vector2.ZERO
var stats_spawned: PackedInt32Array = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _next_id: int = 1
var _lanes: Dictionary = {}  # Vector2i(seg, dir) -> Array[TrafficAgent] sorted by p
var _seg_region: Dictionary = {}
var _populated: bool = false
var _lengths: Dictionary = {}
var _lengths_focus: Vector2 = Vector2(INF, INF)
## Stage 8 E2: once the area is populated, the road lengths near a moved
## focus are summed a few index cells per step (the full 1.8 km scan every
## 50 m was the periodic 10 ms "Traffic max" in the owner's E1 benchmark).
## {"focus", "cells": Array[Vector2i], "i", "seen", "out"} or empty.
var _len_job: Dictionary = {}
const LENGTH_CELLS_PER_STEP: int = 12
var _spawn_timer: float = 0.0
var _decide_timer: float = 0.0
var _step_index: int = 0
## Agents removed on entering a road context where their class is already
## over-represented (a trip ending), counted for diagnostics.
var stats_trip_ends: int = 0


func _init(p_network: RoadNetwork = null, p_macro: TrafficMacro = null, p_relief: MacroRelief = null, seed_value: int = 1) -> void:
	network = p_network if p_network != null else RoadNetwork.shared()
	macro = p_macro if p_macro != null else TrafficMacro.new()
	relief = p_relief if p_relief != null else MacroRelief.shared()
	_rng.seed = seed_value
	stats_spawned.resize(TrafficMacro.CLASSES.size())


func set_conditions(p_hour: int, p_rain_by_region: Dictionary, p_cane: bool) -> void:
	hour = p_hour
	rain_by_region = p_rain_by_region
	cane_season = p_cane


func region_of(seg_id: int) -> StringName:
	if not _seg_region.has(seg_id):
		var s: RoadSegment = network.segments[seg_id]
		_seg_region[seg_id] = relief.region_at(s.point_at(s.length * 0.5))
	return _seg_region[seg_id]


## Places the player's truck (game-space position and forward vector) as an
## external obstacle that traffic follows and avoids.
func set_player(game_pos: Vector3, forward: Vector3, speed: float) -> void:
	var near: Dictionary = network.nearest(Vector2(game_pos.x, game_pos.z), 25.0)
	if near.is_empty():
		player = null
		_player_fwd = Vector2.ZERO
		return
	if player == null:
		player = TrafficAgent.new()
		player.external = true
		player.cls = TrafficMacro.Kind.TRUCK
		player.id = 0
	var s: RoadSegment = network.segments[int(near["seg"])]
	var t: Vector2 = s.tangent_at(float(near["s"]))
	var fwd2: Vector2 = Vector2(forward.x, forward.z)
	_player_fwd = fwd2.normalized() if fwd2.length_squared() > 1e-4 else t
	player.seg = s.id
	player.dir = 1 if fwd2.dot(t) >= 0.0 else -1
	player.p = float(near["s"]) if player.dir > 0 else s.length - float(near["s"])
	var left: Vector2 = Vector2(t.y, -t.x) * float(player.dir)
	player.x = (Vector2(game_pos.x, game_pos.z) - (near["point"] as Vector2)).dot(left)
	player.v = speed


# --------------------------------------------------------------------- step

func step(dt: float) -> void:
	_step_index += 1
	_index()
	for a: TrafficAgent in agents:
		_longitudinal(a)
	# Lane decisions are re-evaluated ~3 times a second (staggered by id);
	# lateral motion runs every step.
	_decide_timer += dt
	var decide: bool = _decide_timer >= 0.1
	if decide:
		_decide_timer = 0.0
	for a: TrafficAgent in agents:
		_lateral(a, dt, decide and (a.id + _step_index) % 3 == 0)
	var ended: Array[TrafficAgent] = []
	for a: TrafficAgent in agents:
		a.v = maxf(a.v + a.acc * dt, 0.0)
		a.p += a.v * dt
		if _advance_segment(a):
			ended.append(a)
	for e: TrafficAgent in ended:
		agents.erase(e)
	_despawn()
	_update_lengths()
	_spawn_timer += dt
	if _spawn_timer >= 0.5 or not _populated:
		_spawn_timer = 0.0
		if _populated:
			_turnover()
		_spawn()


func _index() -> void:
	_lanes.clear()
	for a: TrafficAgent in agents:
		_push_lane(a)
	if player != null:
		_push_lane(player)
	for k: Vector2i in _lanes:
		var arr: Array = _lanes[k]
		arr.sort_custom(func(m: TrafficAgent, n: TrafficAgent) -> bool: return m.p < n.p)


func _push_lane(a: TrafficAgent) -> void:
	var k: Vector2i = Vector2i(a.seg, a.dir)
	if not _lanes.has(k):
		_lanes[k] = []
	(_lanes[k] as Array).append(a)


static func overlaps(x1: float, w1: float, x2: float, w2: float) -> bool:
	return absf(x1 - x2) < (w1 + w2) * 0.5 + 0.3


## Nearest vehicle ahead overlapping lateral band [x, w]: {gap, v} (gap is
## bumper to bumper) or {} when the road ahead is free within LOOKAHEAD.
func leader(a: TrafficAgent, x: float, w: float) -> Dictionary:
	var best_gap: float = LOOKAHEAD
	var best_v: float = -1.0
	var list: Array = _lanes.get(Vector2i(a.seg, a.dir), [])
	for o: TrafficAgent in list:
		if o == a or o.p <= a.p:
			continue
		if overlaps(x, w, o.x, o.width()):
			var gap: float = o.p - a.p - (o.length() + a.length()) * 0.5
			if gap < best_gap:
				best_gap = gap
				best_v = o.v
			break  # sorted by progress: the first overlap is the nearest
	# Oncoming traffic in the lane we are using (overtaking): treat as a wall
	# closing at the sum of speeds.
	if x < 0.0:
		var s: RoadSegment = network.segments[a.seg]
		for o2: TrafficAgent in _lanes.get(Vector2i(a.seg, -a.dir), []):
			var op: float = s.length - o2.p
			if op > a.p and overlaps(x, w, -o2.x, o2.width()):
				var gap2: float = op - a.p - (o2.length() + a.length()) * 0.5
				if gap2 < best_gap:
					best_gap = gap2
					best_v = -o2.v
	if best_v < -0.5 or best_gap < LOOKAHEAD:
		return {"gap": best_gap, "v": best_v}
	# Look into the next segment.
	if a.next_seg >= 0:
		var cur: RoadSegment = network.segments[a.seg]
		var rest: float = cur.length - a.p
		for o3: TrafficAgent in _lanes.get(Vector2i(a.next_seg, a.next_dir), []):
			if overlaps(x, w, o3.x, o3.width()):
				var gap3: float = rest + o3.p - (o3.length() + a.length()) * 0.5
				if gap3 < best_gap:
					return {"gap": gap3, "v": o3.v}
				break
	return {}


static func idm(v: float, v0: float, gap: float, dv: float, prm: TrafficAgent) -> float:
	var a_max: float = prm.param("a")
	var b: float = prm.param("b")
	var s_star: float = prm.param("s0") + maxf(0.0, v * prm.param("T") + v * dv / (2.0 * sqrt(a_max * b)))
	var free: float = 1.0 - pow(v / maxf(v0, 0.1), 4.0)
	var inter: float = 0.0
	if gap < INF:
		inter = pow(s_star / maxf(gap, 0.1), 2.0)
	return clampf(a_max * (free - inter), -9.0, a_max)


func _accel_with(a: TrafficAgent, x: float) -> float:
	var l: Dictionary = leader(a, x, a.width())
	if l.is_empty():
		return idm(a.v, a.v0, INF, 0.0, a)
	return idm(a.v, a.v0, float(l["gap"]), a.v - float(l["v"]), a)


func _desired_speed(a: TrafficAgent) -> float:
	var s: RoadSegment = network.segments[a.seg]
	var limit: float = s.speed_limit_kmh(a.cls == TrafficMacro.Kind.TRUCK or a.cls == TrafficMacro.Kind.BUS) / 3.6
	var v: float = minf(a.param("kmh") / 3.6, limit * 1.05) * a.driver_factor
	if s.ghat != &"" and (a.cls == TrafficMacro.Kind.TRUCK or a.cls == TrafficMacro.Kind.TRACTOR):
		# Loaded trucks crawl up ghats (~20 km/h on 6 %), descend in low gear.
		var at: float = a.s_on(s)
		var g: float = (s.height_at_s(at + 10.0 * a.dir) - s.height_at_s(at - 10.0 * a.dir)) / 20.0
		v = minf(v, 22.0 / 3.6 if g > 0.03 else 30.0 / 3.6)
	return v


func _longitudinal(a: TrafficAgent) -> void:
	a.v0 = _desired_speed(a)
	var acc: float = _accel_with(a, a.x)
	# Slow down for the end of a dead-end segment (U-turn).
	if a.next_seg == a.seg:
		var rest: float = network.segments[a.seg].length - a.p
		acc = minf(acc, idm(a.v, a.v0, maxf(rest - 4.0, 0.1), a.v, a))
	a.acc = acc


func lane_x(s: RoadSegment, lane: int) -> float:
	return s.median_w * 0.5 + (float(s.lanes_per_dir) - float(lane) - 0.5) * s.lane_w


func _is_two_wheel(a: TrafficAgent) -> bool:
	return a.cls == TrafficMacro.Kind.TWO_WHEELER or a.cls == TrafficMacro.Kind.CYCLE


func _lateral(a: TrafficAgent, dt: float, decide: bool) -> void:
	var s: RoadSegment = network.segments[a.seg]
	a.lane_change_cooldown = maxf(a.lane_change_cooldown - dt, 0.0)
	a.lane = clampi(a.lane, 0, s.lanes_per_dir - 1)
	if not decide and not a.overtaking:
		pass
	elif _is_two_wheel(a):
		_sub_lane(a, s)
	elif s.lanes_per_dir > 1:
		_mobil(a, s)
	elif s.median_w <= 0.0 and not s.is_local:
		_overtake(a, s)
	else:
		a.x_target = lane_x(s, 0)
	var step: float = LATERAL_SPEED * dt
	a.x = move_toward(a.x, a.x_target, step)


func _sub_lane(a: TrafficAgent, s: RoadSegment) -> void:
	var edge: float = s.median_w * 0.5 + float(s.lanes_per_dir) * s.lane_w
	var kerb: float = edge + s.shoulder_w * 0.5 - a.width() * 0.5
	var options: Array[float] = [kerb, lane_x(s, 0), edge - s.lane_w + a.width()]
	if a.lane_change_cooldown > 0.0:
		return
	# Keep the current line unless blocked; then pick the freest line.
	var best_x: float = a.x_target if a.x_target != 0.0 else kerb
	var best_acc: float = _accel_with(a, best_x)
	if best_acc > 0.2:
		return
	for ox: float in options:
		var acc: float = _accel_with(a, ox)
		if acc > best_acc + 0.3 and _safe_behind(a, ox):
			best_acc = acc
			best_x = ox
	if best_x != a.x_target:
		a.x_target = best_x
		a.lane_change_cooldown = 1.5


func _safe_behind(a: TrafficAgent, x: float) -> bool:
	for o: TrafficAgent in _lanes.get(Vector2i(a.seg, a.dir), []):
		if o == a or o.p >= a.p or not overlaps(x, a.width(), o.x, o.width()):
			continue
		var gap: float = a.p - o.p - (o.length() + a.length()) * 0.5
		if gap < 3.0:
			return false
		var new_acc: float = idm(o.v, maxf(o.v0, 1.0), gap, o.v - a.v, o)
		if new_acc < -MOBIL_B_SAFE:
			return false
	return true


## Bumper gap to the nearest vehicle behind in lateral band x (INF if none).
func _room_behind(a: TrafficAgent, x: float) -> float:
	var best: float = INF
	for o: TrafficAgent in _lanes.get(Vector2i(a.seg, a.dir), []):
		if o == a or o.p > a.p or not overlaps(x, a.width(), o.x, o.width()):
			continue
		best = minf(best, a.p - o.p - (o.length() + a.length()) * 0.5)
	return best


func _follower_acc_change(a: TrafficAgent, x: float) -> float:
	# Acceleration change of the follower in the target lane (MOBIL's
	# politeness term, simplified to the new follower).
	var best: TrafficAgent = null
	var best_gap: float = INF
	for o: TrafficAgent in _lanes.get(Vector2i(a.seg, a.dir), []):
		if o == a or o.p >= a.p or not overlaps(x, a.width(), o.x, o.width()):
			continue
		var gap: float = a.p - o.p - (o.length() + a.length()) * 0.5
		if gap < best_gap:
			best_gap = gap
			best = o
	if best == null or best.external:
		return 0.0
	var before: float = best.acc
	var after: float = idm(best.v, maxf(best.v0, 1.0), best_gap, best.v - a.v, best)
	return after - before


func _mobil(a: TrafficAgent, s: RoadSegment) -> void:
	a.x_target = lane_x(s, a.lane)
	if a.lane_change_cooldown > 0.0 or absf(a.x - a.x_target) > 0.2:
		return
	var here: float = a.acc
	var best_lane: int = a.lane
	var best_gain: float = MOBIL_THRESHOLD
	for d: int in [1, -1]:
		var l: int = a.lane + d
		if l < 0 or l >= s.lanes_per_dir:
			continue
		var x: float = lane_x(s, l)
		if not _safe_behind(a, x):
			continue
		var gain: float = _accel_with(a, x) - here + a.param("p") * _follower_acc_change(a, x)
		# Keep-left bias (left-hand traffic): return to slower lanes.
		gain += 0.25 if d < 0 else -0.1
		if gain > best_gain:
			best_gain = gain
			best_lane = l
	if best_lane != a.lane:
		a.lane = best_lane
		a.x_target = lane_x(s, a.lane)
		a.lane_change_cooldown = 4.0


func _overtake(a: TrafficAgent, s: RoadSegment) -> void:
	var home: float = lane_x(s, 0)
	var away: float = -lane_x(s, 0)
	if a.overtaking:
		var l_home: Dictionary = leader(a, home, a.width())
		var room_ahead: float = INF if l_home.is_empty() else float(l_home["gap"])
		var clear: bool = room_ahead > 25.0 and _safe_behind(a, home)
		# Aborting (oncoming traffic): tuck in as soon as there is physical
		# room; until then the oncoming "wall" in leader() makes us brake and
		# the overtaken vehicle draws ahead.
		var abort: bool = _oncoming_gap(a, s) < (a.v + 15.0) * 3.0 and room_ahead > 2.0 and _room_behind(a, home) > 2.0
		if clear or abort:
			a.overtaking = false
			a.x_target = home
			a.lane_change_cooldown = 3.0
		return
	a.x_target = home
	if a.lane_change_cooldown > 0.0 or a.cls == TrafficMacro.Kind.TRACTOR or s.ghat != &"":
		return
	var l: Dictionary = leader(a, home, a.width())
	if l.is_empty() or float(l["gap"]) > 40.0 or float(l["v"]) > a.v0 * OVERTAKE_SLOWER:
		return
	var need: float = (a.v0 + 20.0) * OVERTAKE_SAFE_TIME + 40.0
	if _oncoming_gap(a, s) > need and _accel_with(a, away) > a.acc + 0.3 and _safe_behind(a, away):
		a.overtaking = true
		a.x_target = away
		a.lane_change_cooldown = 2.0


## Distance to the nearest oncoming vehicle ahead on this segment.
func _oncoming_gap(a: TrafficAgent, s: RoadSegment) -> float:
	var best: float = s.length - a.p + 200.0  # beyond the segment end: unknown, assume short sight
	for o: TrafficAgent in _lanes.get(Vector2i(a.seg, -a.dir), []):
		var op: float = s.length - o.p
		if op > a.p:
			best = minf(best, op - a.p)
	return best


# ------------------------------------------------------------- segment flow

## `cls` (vehicle class, -1 = unknown) biases turns by class affinity:
## a truck leaving the NH for a village road is as (un)likely as trucks are
## rare there relative to here (target mix ratio), so classes stay where
## the Indian traffic mix says they belong.
func _choose_next(seg_id: int, dir: int, cls: int = -1) -> Vector2i:
	var s: RoadSegment = network.segments[seg_id]
	var here: PackedFloat32Array = _shares_on(s) if cls >= 0 else PackedFloat32Array()
	var node_id: int = s.b if dir > 0 else s.a
	var n: RoadNode = network.nodes[node_id]
	var arrive: Vector2 = s.tangent_at(s.length if dir > 0 else 0.0) * float(dir)
	var options: Array[Vector2i] = []
	var weights: PackedFloat32Array = []
	for sid: int in n.segments:
		if sid == seg_id:
			continue
		var o: RoadSegment = network.segments[sid]
		var odir: int = 1 if o.a == node_id else -1
		var leave: Vector2 = o.tangent_at(0.0 if odir > 0 else o.length) * float(odir)
		var straight: float = arrive.dot(leave)
		if n.no_turn and straight < 0.7:
			continue
		var w: float = 0.2 + maxf(straight, 0.0) * 2.0
		if o.corridor == s.corridor:
			w += 2.0
		if o.is_local and not s.is_local:
			w *= 0.35
		var far_node: RoadNode = network.nodes[o.b if odir > 0 else o.a]
		if far_node.segments.size() <= 1:
			w *= 0.15  # dead-end spur
		if cls >= 0 and o.traffic_context != s.traffic_context:
			var there: PackedFloat32Array = _shares_on(o)
			# Squared: turn choice alone is a weak lever, because through
			# traffic keeps arriving from the busier road.
			var ratio: float = there[cls] / maxf(here[cls], 0.005)
			w *= clampf(ratio * ratio, 0.02, 4.0)
		options.append(Vector2i(sid, odir))
		weights.append(w)
	if options.is_empty():
		return Vector2i(seg_id, -dir)  # dead end: U-turn
	return options[_rng.rand_weighted(weights)]


func _shares_on(s: RoadSegment) -> PackedFloat32Array:
	var region: StringName = region_of(s.id)
	return macro.shares(s.traffic_context, hour, float(rain_by_region.get(region, 0.0)), cane_season, region)


## Moves an agent onto its next segment when it runs off the current one.
## Returns true when the agent should leave the simulation (trip end).
func _advance_segment(a: TrafficAgent) -> bool:
	if a.fleet_truck != &"":
		return _advance_fleet(a)
	var s: RoadSegment = network.segments[a.seg]
	if a.next_seg == a.seg and s.length - a.p < 9.0:
		# Dead end: turn round on the spot (kinematic U-turn).
		a.dir = -a.dir
		a.p = s.length - a.p
		a.v = 0.0
		a.x = lane_x(s, 0)
		a.x_target = a.x
		var back: Vector2i = _choose_next(a.seg, a.dir, a.cls)
		a.next_seg = back.x
		a.next_dir = back.y
		return false
	if a.p < s.length:
		return false
	var extra: float = a.p - s.length
	if a.next_seg < 0:
		var nx: Vector2i = _choose_next(a.seg, a.dir, a.cls)
		a.next_seg = nx.x
		a.next_dir = nx.y
	var was_seg: int = a.seg
	a.seg = a.next_seg
	a.dir = a.next_dir
	if a.seg == was_seg:
		extra = 0.0
		a.v = 0.0
	a.p = extra
	var ns: RoadSegment = network.segments[a.seg]
	a.lane = clampi(a.lane, 0, ns.lanes_per_dir - 1)
	a.overtaking = false
	a.x_target = lane_x(ns, a.lane) if not _is_two_wheel(a) else a.x_target
	a.x = a.x if a.x > 0.0 else lane_x(ns, a.lane)
	var old_ctx: StringName = a.context
	a.context = ns.traffic_context
	var nx2: Vector2i = _choose_next(a.seg, a.dir, a.cls)
	a.next_seg = nx2.x
	a.next_dir = nx2.y
	# Trip end: on entering a new road context, or at any junction of a local
	# road (farm lanes, side streets), an agent whose class is already over
	# its share leaves, out of the player's immediate view. Without the
	# local-junction rule slow classes (cycles at 14 km/h) piled up on state
	# highways because they never reached a context boundary.
	if (old_ctx != a.context or LOCAL_CONTEXTS.has(a.context)) and _over_represented(a) \
			and game_pos(a).distance_to(focus) > JUNCTION_MIN_DIST:
		stats_trip_ends += 1
		return true
	return false


## True if the agent's class already exceeds its share in its new context.
func _over_represented(a: TrafficAgent) -> bool:
	var region: StringName = region_of(a.seg)
	var shares: PackedFloat32Array = macro.shares(a.context, hour, float(rain_by_region.get(region, 0.0)), cane_season, region)
	return _class_over_share(a.cls, a.context, shares)


func _class_over_share(cls: int, ctx: StringName, shares: PackedFloat32Array) -> bool:
	var n: int = 0
	var mine: int = 0
	for o: TrafficAgent in agents:
		if o.context == ctx:
			n += 1
			if o.cls == cls:
				mine += 1
	return n > 0 and float(mine) / float(n) > shares[cls] + 0.02


# --------------------------------------------------------- spawn / despawn

func game_pos(a: TrafficAgent) -> Vector2:
	var s: RoadSegment = network.segments[a.seg]
	return s.point_at(a.s_on(s))


func _despawn() -> void:
	var keep: Array[TrafficAgent] = []
	var wake_cull: bool = player != null and player.v > 2.0 and _player_fwd.length_squared() > 0.5
	for a: TrafficAgent in agents:
		if a.fleet_truck != &"":
			keep.append(a)
			continue
		var gp: Vector2 = game_pos(a)
		if gp.distance_to(focus) > DESPAWN_RADIUS:
			continue
		if wake_cull and (gp - focus).dot(_player_fwd) < -BEHIND_DESPAWN:
			continue  # Stage 8 E3 V5: recycle town wake so slots respawn on the road ahead
		keep.append(a)
	agents = keep


## Mix turnover: in each road context, at most one agent of the most
## over-represented class (above its share by > 2 pp) ends its trip, but only
## beyond SPAWN_MIN_DIST and heading away from the focus, the same band where
## new agents appear, so the player never sees it. The freed slot goes to the
## deficit-weighted spawn. Without this, fast classes (cars) left the area
## while slow ones (cycles, tractors) lingered and the presence mix drifted.
func _turnover() -> void:
	var present: Dictionary = present_by_context()
	for ctx: StringName in present:
		var have: PackedInt32Array = present[ctx]
		var n: int = 0
		for c: int in have:
			n += c
		if n < 4:
			continue
		var worst: int = -1
		var worst_excess: float = 0.02
		var victim: TrafficAgent = null
		for a: TrafficAgent in agents:
			if a.context != ctx or a.fleet_truck != &"":
				continue
			var shares: PackedFloat32Array = _shares_on(network.segments[a.seg])
			var excess: float = float(have[a.cls]) / float(n) - shares[a.cls]
			if excess <= worst_excess and a.cls != worst:
				continue
			var gp: Vector2 = game_pos(a)
			if gp.distance_to(focus) < SPAWN_MIN_DIST:
				continue
			var s: RoadSegment = network.segments[a.seg]
			var heading: Vector2 = s.tangent_at(a.s_on(s)) * float(a.dir)
			if heading.dot(gp - focus) <= 0.0:
				continue
			if excess > worst_excess:
				worst_excess = excess
				worst = a.cls
				victim = a
		if victim != null:
			agents.erase(victim)
			stats_trip_ends += 1


## Road length (m) per segment within SPAWN_RADIUS of the focus.
func nearby_lengths() -> Dictionary:
	var out: Dictionary = {}
	for code: int in network.pieces_near(focus, SPAWN_RADIUS):
		_add_piece_length(out, code, focus)
	return out


func target_count(lengths: Dictionary) -> float:
	var n: float = 0.0
	for sid: Variant in lengths:
		var s: RoadSegment = network.segments[int(sid)]
		n += macro.density_per_km(s, hour, float(rain_by_region.get(region_of(s.id), 0.0)), region_of(s.id)) * float(lengths[sid]) / 1000.0
	return minf(n * density_scale, float(MAX_AGENTS))


func present_by_context() -> Dictionary:
	var out: Dictionary = {}
	for a: TrafficAgent in agents:
		if not out.has(a.context):
			var z: PackedInt32Array = []
			z.resize(TrafficMacro.CLASSES.size())
			out[a.context] = z
		var arr: PackedInt32Array = out[a.context]
		arr[a.cls] += 1
		out[a.context] = arr
	return out


## Keeps _lengths current: synchronous until populated (and on a jump far
## from the last sums), time-sliced while driving.
func _update_lengths() -> void:
	var moved: float = _lengths_focus.distance_to(focus)
	if not _populated or _lengths.is_empty() or moved > SPAWN_RADIUS * 0.5:
		if moved > 50.0:
			_lengths = nearby_lengths()
			_lengths_focus = focus
			_len_job = {}
		return
	if _len_job.is_empty():
		if moved <= 50.0:
			return
		_len_job = {"focus": focus, "cells": network.cells_near(focus, SPAWN_RADIUS), "i": 0, "seen": {}, "out": {}}
	var cells: Array[Vector2i] = _len_job["cells"]
	var i: int = int(_len_job["i"])
	var stop: int = mini(i + LENGTH_CELLS_PER_STEP, cells.size())
	var at: Vector2 = _len_job["focus"]
	var seen: Dictionary = _len_job["seen"]
	var out: Dictionary = _len_job["out"]
	while i < stop:
		for code: int in network.cell_pieces(cells[i]):
			if seen.has(code):
				continue
			seen[code] = true
			_add_piece_length(out, code, at)
		i += 1
	_len_job["i"] = i
	if i >= cells.size():
		_lengths = out
		_lengths_focus = at
		_len_job = {}


func _add_piece_length(out: Dictionary, code: int, at: Vector2) -> void:
	var sid: int = RoadNetwork.code_segment(code)
	var k: int = RoadNetwork.code_piece(code)
	var s: RoadSegment = network.segments[sid]
	var mid: Vector2 = (s.points[k] + s.points[k + 1]) * 0.5
	if mid.distance_to(at) > SPAWN_RADIUS:
		return
	out[sid] = float(out.get(sid, 0.0)) + s.cum[k + 1] - s.cum[k]


func _spawn() -> void:
	var lengths: Dictionary = _lengths
	if lengths.is_empty():
		return
	var target: int = int(roundf(target_count(lengths)))
	var missing: int = target - agents.size()
	if missing <= 0:
		_populated = true
		return
	var keys: Array = lengths.keys()
	var weights: PackedFloat32Array = []
	var ahead_node: int = -1
	if player != null:
		var ps: RoadSegment = network.segments[player.seg]
		ahead_node = ps.b if player.dir > 0 else ps.a
	for k: Variant in keys:
		var s: RoadSegment = network.segments[int(k)]
		var w: float = float(lengths[k]) * s.density_per_km
		if player != null and (s.id == player.seg or s.a == ahead_node or s.b == ahead_node):
			w *= 3.0  # Stage 8 E3 V5: keep the player's corridor populated past hub branches
		weights.append(w)
	var present: Dictionary = present_by_context()
	var budget: int = missing if not _populated else mini(missing, SPAWN_PER_STEP)
	var base_min_d: float = SPAWN_MIN_DIST if _populated else INITIAL_MIN_DIST
	var min_d: float = base_min_d
	var moving: bool = player != null and player.v > 2.0 and _player_fwd.length_squared() > 0.5
	var tries: int = 0
	while budget > 0 and tries < budget * 8:
		tries += 1
		var sid: int = int(keys[_rng.rand_weighted(weights)])
		var s: RoadSegment = network.segments[sid]
		var at: float = _rng.randf() * s.length
		var dir: int = 1 if _rng.randf() < 0.5 else -1
		var pos: Vector2 = s.point_at(at)
		var d: float = pos.distance_to(focus)
		if _populated and moving:
			var along: float = (pos - focus).dot(_player_fwd)
			if along < -60.0:
				continue
			if along > AHEAD_MIN_DIST:
				min_d = AHEAD_MIN_DIST
				var tang: Vector2 = s.tangent_at(at)
				var same_dir: int = 1 if tang.dot(_player_fwd) >= 0.0 else -1
				dir = -same_dir if _rng.randf() < 0.6 else same_dir
		if _populated and d < min_d and LOCAL_CONTEXTS.has(s.traffic_context):
			# Join from the junction at the start of this segment instead.
			at = 0.0 if dir > 0 else s.length
			pos = s.point_at(at)
			d = pos.distance_to(focus)
			if d >= JUNCTION_MIN_DIST and d <= SPAWN_RADIUS:
				min_d = 0.0
		if d > SPAWN_RADIUS or d < min_d:
			min_d = base_min_d
			continue
		min_d = base_min_d
		var p: float = at if dir > 0 else s.length - at
		if not _spot_free(sid, dir, p, 18.0):
			continue
		var ctx: StringName = s.traffic_context
		var region: StringName = region_of(sid)
		var shares: PackedFloat32Array = macro.shares(ctx, hour, float(rain_by_region.get(region, 0.0)), cane_season, region)
		var have: PackedInt32Array = present.get(ctx, PackedInt32Array([0, 0, 0, 0, 0, 0, 0]))
		var cls: int = TrafficMacro.pick_class(shares, have, _rng.randf())
		have[cls] += 1
		present[ctx] = have
		_add_agent(cls, sid, dir, p)
		budget -= 1
	if budget == 0 and not _populated and agents.size() >= target:
		_populated = true


func _spot_free(sid: int, dir: int, p: float, clearance: float) -> bool:
	for a: TrafficAgent in agents:
		if a.seg == sid and a.dir == dir and absf(a.p - p) < clearance:
			return false
	if player != null and player.seg == sid and absf(player.p - p) < clearance * 3.0:
		return false
	return true


func _add_agent(cls: int, sid: int, dir: int, p: float) -> TrafficAgent:
	var a: TrafficAgent = TrafficAgent.new()
	a.id = _next_id
	_next_id += 1
	a.cls = cls
	a.seg = sid
	a.dir = dir
	a.p = p
	var s: RoadSegment = network.segments[sid]
	a.context = s.traffic_context
	a.lane = 0 if s.lanes_per_dir == 1 or _rng.randf() < 0.6 else _rng.randi_range(0, s.lanes_per_dir - 1)
	a.driver_factor = _rng.randf_range(0.85, 1.1)
	a.x = lane_x(s, a.lane)
	if _is_two_wheel(a):
		a.x = s.median_w * 0.5 + float(s.lanes_per_dir) * s.lane_w + s.shoulder_w * 0.5 - a.width() * 0.5
	a.x_target = a.x
	a.v0 = _desired_speed(a)
	a.v = a.v0 * 0.8
	a.color = TINTS[_rng.randi_range(0, TINTS.size() - 1)]
	if cls == TrafficMacro.Kind.BUS:
		a.color = Color("b8262b")  # MSRTC "Lal Pari" red
	elif cls == TrafficMacro.Kind.AUTO:
		a.color = Color("1f6b3a") if _rng.randf() < 0.5 else Color("1a1a1a")
	var nx: Vector2i = _choose_next(sid, dir, cls)
	a.next_seg = nx.x
	a.next_dir = nx.y
	agents.append(a)
	stats_spawned[cls] += 1
	return a


# ------------------------------------------------------ physical promotion

## Company trucks currently promoted into traffic, by truck id.
func fleet_agents() -> Dictionary:
	var out: Dictionary = {}
	for a: TrafficAgent in agents:
		if a.fleet_truck != &"":
			out[a.fleet_truck] = a
	return out


## Physical promotion (stage-0 §10): makes the promoted company trucks match
## `candidates` (FleetSim.promotion_candidates). New ones join as truck
## agents at their simulated spot (if the lane there is free), ones no
## longer listed leave; agents already on the road keep driving and are not
## snapped back to the abstract position. Returns the number added.
func sync_fleet(candidates: Array) -> int:
	var have: Dictionary = fleet_agents()
	var wanted: Dictionary = {}
	for c: Variant in candidates:
		wanted[StringName((c as Dictionary)["truck"])] = c
	var keep: Array[TrafficAgent] = []
	for a: TrafficAgent in agents:
		if a.fleet_truck == &"" or wanted.has(a.fleet_truck):
			keep.append(a)
	agents = keep
	var added: int = 0
	for id: StringName in wanted:
		if have.has(id):
			continue
		var c2: Dictionary = wanted[id]
		var sid: int = int(c2["segment"])
		if sid < 0 or sid >= network.segments.size():
			continue
		var seg: RoadSegment = network.segments[sid]
		var dir: int = int(c2["dir"])
		var p: float = float(c2["s"]) if dir > 0 else seg.length - float(c2["s"])
		if agents.size() >= MAX_AGENTS or not _spot_free(sid, dir, p, 18.0):
			continue
		var a2: TrafficAgent = _add_agent(TrafficMacro.Kind.TRUCK, sid, dir, p)
		a2.fleet_truck = id
		a2.path = (c2.get("path", []) as Array).duplicate()
		var livery: String = String(c2.get("livery", ""))
		a2.color = Color(livery if livery != "" else String(c2.get("paint", "c4623a")))
		a2.fleet_model = StringName(c2.get("model", &""))
		a2.fleet_body = StringName(c2.get("body", &""))
		a2.driver_name = String(c2.get("driver", ""))
		_route_next(a2)
		added += 1
	return added


func _route_next(a: TrafficAgent) -> void:
	if a.path.is_empty():
		a.next_seg = a.seg
		a.next_dir = a.dir
		return
	var n: Array = a.path[0]
	a.next_seg = int(n[0])
	a.next_dir = int(n[1])


## A promoted truck advances along its route; at the end of the leg (the
## destination) it leaves traffic, the trip carries on in FleetSim.
func _advance_fleet(a: TrafficAgent) -> bool:
	var s: RoadSegment = network.segments[a.seg]
	if a.p < s.length:
		return false
	if a.path.is_empty():
		stats_trip_ends += 1
		return true
	var extra: float = a.p - s.length
	a.path.pop_front()
	a.seg = a.next_seg
	a.dir = a.next_dir
	a.p = extra
	var ns: RoadSegment = network.segments[a.seg]
	a.lane = clampi(a.lane, 0, ns.lanes_per_dir - 1)
	a.overtaking = false
	a.x_target = lane_x(ns, a.lane)
	a.x = a.x if a.x > 0.0 else a.x_target
	a.context = ns.traffic_context
	_route_next(a)
	return false
