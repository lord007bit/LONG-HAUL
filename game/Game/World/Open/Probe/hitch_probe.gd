class_name HitchProbe
extends Node
## Streaming hitch probe (stage-0 report section 10: "streaming hitch tests
## on user hardware"). Starts an OpenWorld at `start_place`, lets an
## autopilot drive the player's truck along the road route to `goal_place`
## (crossing many 1 km tiles and several floating-origin re-bases) and
## records every frame time. Prints a summary and writes
## user://hitch_probe.json. Acceptance: no frame over 50 ms after the world
## has loaded.
## Run on the target machine (rendering on):
##   godot --path game res://Game/World/Open/Probe/hitch_probe.tscn -- --duration=1200
## Headless runs measure main-thread streaming cost only.

const HITCH_MS: float = 50.0
const LOOKAHEAD: float = 22.0
const CRUISE_KMH: float = 72.0

@export var start_place: StringName = &"dharashiv"
@export var goal_place: StringName = &"solapur"
## Driven in order after `goal_place` (keeps the truck on the road for the
## whole duration: Solapur -> Pune crosses two regions' streaming).
@export var next_goals: Array[StringName] = [&"pune", &"mumbai"]
@export var duration_s: float = 420.0
@export var quit_when_done: bool = true
## Progress line every N seconds (0 = off).
@export var log_every_s: float = 10.0
## Control run: the truck stays parked (no streaming after the first ring),
## so remaining spikes belong to the machine / engine, not to streaming.
@export var park: bool = false
## Print a HITCH_SPIKE line (with streaming/traffic counters) for every
## frame over 20 ms.
@export var log_spikes: bool = true

var world: OpenWorld
var path: PackedVector3Array = []
var path_i: int = 0
var frame_ms: PackedFloat32Array = []
var rebases: int = 0
var goals_reached: int = 0
var uturns: int = 0
var recoveries: int = 0
var _stuck_s: float = 0.0
var _started: bool = false
var _worst_parts: Dictionary = {}
var _counters: PackedInt32Array = [0, 0, 0, 0, 0, 0]
var distance_m: float = 0.0
var _elapsed: float = 0.0
var _last_pos: Vector3 = Vector3.ZERO
var _last_usec: int = 0
var _done: bool = false
var _log_timer: float = 0.0
var report: Dictionary = {}
var _worst_ms: float = 0.0
var _worst_at_s: float = 0.0


func _ready() -> void:
	# Command line: godot --path game res://Game/World/Open/Probe/hitch_probe.tscn -- --duration=1200
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--duration="):
			duration_s = maxf(arg.trim_prefix("--duration=").to_float(), 10.0)
		elif arg == "--park":
			park = true
	if not SimHost.has_world():
		SimHost.new_world(20261129, Money.rupees(500000))
	SimHost.paused = false
	world = OpenWorld.new(start_place)
	add_child(world)


func _process(delta: float) -> void:
	if _done or world == null:
		return
	if world.phase != OpenWorld.Phase.PLAYING:
		return
	if not _started:
		_started = true
		_plan()
		world.truck.player_controlled = false
		world.streamer.rebased.connect(func(_d: Vector3) -> void: rebases += 1)
		_last_pos = world.player_game_position()
		_last_usec = Time.get_ticks_usec()
		return
	var now: int = Time.get_ticks_usec()
	var ms: float = float(now - _last_usec) / 1000.0
	frame_ms.append(ms)
	var counters: PackedInt32Array = [world.streamer.unloaded_total, world.streamer.added_total, world.streamer.built_total, world.streamer.jobs_total, rebases, world.traffic.physical_count()]
	if ms > 20.0 and log_spikes:
		print("HITCH_SPIKE t=%.1fs ms=%.1f unloads=%d adds=%d builds=%d jobs=%d rebases=%d phys=%d->%d parts=%s" % [_elapsed, ms,
			counters[0] - _counters[0], counters[1] - _counters[1], counters[2] - _counters[2], counters[3] - _counters[3],
			counters[4] - _counters[4], _counters[5], counters[5], str(world.frame_parts)])
	_counters = counters
	if ms > _worst_ms:
		_worst_ms = ms
		_worst_at_s = _elapsed
		# Attribution: the probe (parent) runs before OpenWorld (child), so
		# world.frame_parts still describes the frame just measured; engine
		# timers add the physics steps in between.
		_worst_parts = world.frame_parts.duplicate()
		_worst_parts["engine_process_ms"] = snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.01)
		_worst_parts["engine_physics_ms"] = snappedf(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, 0.01)
		_worst_parts["rebases_so_far"] = rebases
	_last_usec = now
	_elapsed += delta
	var gp: Vector3 = world.player_game_position()
	distance_m += Vector2(gp.x - _last_pos.x, gp.z - _last_pos.z).length()
	_last_pos = gp
	_autopilot(gp)
	# Stuck recovery (collision with roadside geometry, etc.): back on the
	# road and re-plan. Reported, so a probe that needs many is visible.
	_stuck_s = _stuck_s + delta if absf(world.truck.speed_ms()) < 0.5 and not park else 0.0
	if _stuck_s > 8.0:
		_stuck_s = 0.0
		recoveries += 1
		world.reset_to_road()
		path = PackedVector3Array()
		_plan()
		_last_pos = world.player_game_position()
	_log_timer += delta
	if log_every_s > 0.0 and _log_timer >= log_every_s:
		_log_timer = 0.0
		var t: Dictionary = world.truck.telemetry()
		print("HITCH_PROBE t=%.0fs km=%.2f kmh=%.0f gear=%d path=%d/%d tiles=%d traffic=%d stream_ms=%.2f" % [_elapsed,
			distance_m / 1000.0, float(t["speed_kmh"]), int(t["gear"]), path_i, path.size(), world.streamer.tiles.size(),
			world.traffic.agent_count(), float(world.worst_stream_usec) / 1000.0])
	if path_i >= path.size() - 2:
		if next_goals.is_empty():
			_finish()
			return
		goal_place = next_goals.pop_front()
		path = PackedVector3Array()
		_plan()
		_last_pos = world.player_game_position()
		goals_reached += 1
		if path.is_empty():
			_finish()
			return
	if _elapsed >= duration_s:
		_finish()


func _plan() -> void:
	# Time-shortest route from either end of the current segment. If the
	# best one starts behind the truck, the probe turns the truck round on
	# the spot (counted in `uturns`; a real driver would U-turn).
	var gp: Vector3 = world.player_game_position()
	var near: Dictionary = world.network.nearest(Vector2(gp.x, gp.z), 50.0)
	var goal: RoadNode = world.network.node(goal_place)
	if near.is_empty() or goal == null:
		return
	var seg: RoadSegment = world.network.segments[int(near["seg"])]
	var at: float = float(near["s"])
	var fwd: Vector3 = world.truck.global_transform.basis.z
	var heading: int = 1 if Vector2(fwd.x, fwd.z).dot(seg.tangent_at(at)) >= 0.0 else -1
	var best: RoadRoute = null
	var best_dir: int = heading
	var best_h: float = INF
	for dir: int in [heading, -heading]:
		var r: RoadRoute = world.router.find(seg.b if dir > 0 else seg.a, goal.id)
		if not r.found or (r.segments.size() > 0 and r.segments[0] == seg.id):
			continue  # would drive straight back along this segment
		var rest_m: float = seg.length - at if dir > 0 else at
		var h: float = r.hours + rest_m / 1000.0 * (seg.real_km / maxf(seg.length / 1000.0, 0.001)) / 60.0
		if dir != heading:
			h += 0.05  # mild preference for keeping the heading
		if h < best_h:
			best_h = h
			best = r
			best_dir = dir
	if best == null:
		return
	if best_dir != heading:
		world.reset_to_road(best_dir)
		uturns += 1
	_append_segment(seg, best_dir, at)
	for i: int in best.segments.size():
		_append_segment(world.network.segments[best.segments[i]], best.directions[i], -1.0)
	path_i = 0


func _append_segment(s: RoadSegment, dir: int, from_s: float) -> void:
	var n: int = s.points.size()
	for k: int in n:
		var idx: int = k if dir > 0 else n - 1 - k
		if from_s >= 0.0 and ((dir > 0 and s.cum[idx] < from_s) or (dir < 0 and s.cum[idx] > from_s)):
			continue
		path.append(s.world_at(s.cum[idx], s.lane_offset(dir, 0)))


func _autopilot(gp: Vector3) -> void:
	var c: TruckControls = world.truck.controls
	if path.is_empty() or park:
		c.throttle = 0.0
		c.brake = 1.0
		return
	while path_i < path.size() - 1 and Vector2(path[path_i].x - gp.x, path[path_i].z - gp.z).length() < LOOKAHEAD:
		path_i += 1
	var target: Vector3 = world.streamer.to_scene(path[path_i])
	var local: Vector3 = world.truck.global_transform.affine_inverse() * target
	var angle: float = atan2(-local.x, local.z)  # + = target to the right
	c.steer = clampf(angle * 2.2, -1.0, 1.0)
	var v: float = world.truck.speed_ms() * 3.6
	var want: float = CRUISE_KMH * clampf(1.0 - absf(angle) * 1.5, 0.35, 1.0)
	c.throttle = clampf((want - v) * 0.15, 0.0, 1.0)
	c.brake = clampf((v - want - 5.0) * 0.1, 0.0, 1.0)


func _finish() -> void:
	_done = true
	var sorted: PackedFloat32Array = frame_ms.duplicate()
	sorted.sort()
	var n: int = sorted.size()
	var hitches: int = 0
	for f: float in frame_ms:
		if f > HITCH_MS:
			hitches += 1
	report = {
		"frames": n, "seconds": snappedf(_elapsed, 0.1), "distance_m": roundi(distance_m), "rebases": rebases, "goals_reached": goals_reached, "uturns": uturns, "recoveries": recoveries, "worst_at_s": snappedf(_worst_at_s, 0.1), "worst_parts": _worst_parts,
		"static_mem_mb": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.1),
		"video_mem_mb": snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 0.1),
		"tiles_loaded": world.streamer.tiles.size(),
		"max_ms": snappedf(sorted[n - 1] if n > 0 else 0.0, 0.01),
		"p99_ms": snappedf(sorted[mini(n - 1, int(n * 0.99))] if n > 0 else 0.0, 0.01),
		"median_ms": snappedf(sorted[n / 2] if n > 0 else 0.0, 0.01),
		"hitches_over_50ms": hitches,
		"worst_stream_slice_ms": snappedf(float(world.worst_stream_usec) / 1000.0, 0.01),
		"traffic_agents": world.traffic.agent_count(),
		"traffic_step_ms": snappedf(float(world.traffic.last_step_usec) / 1000.0, 0.01),
		"park": park, "headless": DisplayServer.get_name() == "headless",
		"pass": hitches == 0,
	}
	print("HITCH_PROBE ", JSON.stringify(report))
	var f2: FileAccess = FileAccess.open("user://hitch_probe.json", FileAccess.WRITE)
	if f2 != null:
		f2.store_string(JSON.stringify(report, "  "))
	if quit_when_done:
		get_tree().quit(0 if hitches == 0 else 1)
