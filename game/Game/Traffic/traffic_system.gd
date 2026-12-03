class_name TrafficSystem
extends Node3D
## Draws and collides the TrafficSim agents in the open world.
##  * The simulation runs at a fixed STEP_HZ; transforms are interpolated
##    between the last two steps for rendering.
##  * One MultiMesh per vehicle class (traffic kit GLBs); the body paint
##    surface takes the per-instance colour (M_paint_body tint).
##  * Promoted company trucks are drawn as their real model and body in the
##    company livery with the driver's name on the doors (FleetLivery).
##  * The nearest MAX_PHYSICAL agents get kinematic AnimatableBody3D boxes
##    so the player's truck can hit them (performance budget: <= 200
##    kinematic agents, <= 24 physical).
## Positions are converted to scene space with the streamer's floating
## origin, so traffic needs no special handling on re-base.

const STEP_HZ: float = 20.0
const MAX_PHYSICAL: int = 24
const PHYSICAL_RADIUS: float = 140.0
## A free physics body is only bound to an agent at least this far from the
## player, and a bound body that would move further than TELEPORT_DIST in
## one frame is re-inserted instead of swept.
const NEW_BODY_MIN_DIST: float = 14.0
const TELEPORT_DIST: float = 6.0
const VIS_RANGE: float = 1100.0
## Stage 8 E2 (owner's E1 benchmark: 10 ms "Traffic max" spikes): at most
## this many sim steps per frame (a slow frame no longer runs a backlog of
## steps, which made the next frame slower still), and at most one
## company-truck model built per frame (an instantiated truck is the most
## expensive thing traffic does; the agent is drawn from the MultiMesh
## until its turn).
const MAX_STEPS_PER_FRAME: int = 2
const FLEET_BUILDS_PER_FRAME: int = 1
## Kit mesh per class; every mesh is built at real-world scale (KitDims), so
## instances are drawn unscaled and physics boxes use the same dimensions.
const CLASS_MESH: Array[StringName] = [&"two_wheeler", &"car", &"auto", &"bus", &"truck", &"tractor", &"bicycle"]

var sim: TrafficSim
var streamer: WorldStreamer
var kit: WorldKit
var last_step_usec: int = 0
var _acc: float = 0.0
var _prev: Dictionary = {}  # agent id -> Transform3D (game space)
var _curr: Dictionary = {}
var _mmis: Array[MultiMeshInstance3D] = []
var _bodies: Array[AnimatableBody3D] = []
var _body_agent: PackedInt32Array = []
var _body_cls: PackedInt32Array = []
## Promoted company trucks: agent id -> FleetLivery visual (real model).
var _fleet_visuals: Dictionary = {}
var _fleet_builds_left: int = FLEET_BUILDS_PER_FRAME


func setup(p_sim: TrafficSim, p_streamer: WorldStreamer, p_kit: WorldKit) -> void:
	sim = p_sim
	streamer = p_streamer
	kit = p_kit
	name = "Traffic"
	if sim != null:
		sim.density_scale = GraphicsProfile.traffic_density()
	for c: int in TrafficMacro.CLASSES.size():
		var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
		mmi.name = "Traffic_" + String(TrafficMacro.CLASSES[c])
		var mm: MultiMesh = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _tinted_mesh(kit.meshes.get(CLASS_MESH[c], null))
		mm.instance_count = TrafficSim.MAX_AGENTS
		mm.visible_instance_count = 0
		mmi.multimesh = mm
		mmi.visibility_range_end = vis_range()
		add_child(mmi)
		_mmis.append(mmi)
	for i: int in MAX_PHYSICAL:
		var b: AnimatableBody3D = AnimatableBody3D.new()
		b.name = "TrafficBody%d" % i
		b.sync_to_physics = false
		var cs: CollisionShape3D = CollisionShape3D.new()
		cs.shape = BoxShape3D.new()
		b.add_child(cs)
		b.process_mode = Node.PROCESS_MODE_DISABLED
		b.visible = false
		add_child(b)
		_bodies.append(b)
		_body_agent.append(-1)
		_body_cls.append(-1)


## The kit meshes' body paint takes the MultiMesh instance colour.
static func _tinted_mesh(src: Mesh) -> Mesh:
	if src == null:
		return BoxMesh.new()
	var m: Mesh = src.duplicate() as Mesh
	for i: int in m.get_surface_count():
		var mat: Material = m.surface_get_material(i)
		if mat is StandardMaterial3D and String(mat.resource_name).contains("paint_body"):
			var t: StandardMaterial3D = (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			t.vertex_color_use_as_albedo = true
			t.albedo_color = Color.WHITE
			(m as ArrayMesh).surface_set_material(i, t)
	return m


## Draw distance of the traffic MultiMeshes for the current graphics tier.
static func vis_range() -> float:
	return VIS_RANGE * GraphicsProfile.draw_scale()


func rescale() -> void:
	if sim != null:
		sim.density_scale = GraphicsProfile.traffic_density()
	for mmi: MultiMeshInstance3D in _mmis:
		mmi.visibility_range_end = vis_range()


func advance(delta: float, player_game_pos: Vector3, player_forward: Vector3, player_speed: float) -> void:
	var h: float = 1.0 / STEP_HZ
	_acc = minf(_acc + delta, h * MAX_STEPS_PER_FRAME)
	if _acc >= h:
		var t0: int = Time.get_ticks_usec()
		sim.focus = Vector2(player_game_pos.x, player_game_pos.z)
		sim.set_player(player_game_pos, player_forward, player_speed)
		while _acc >= h:
			_acc -= h
			sim.step(h)
		_prev = _curr
		_curr = {}
		for a: TrafficAgent in sim.agents:
			_curr[a.id] = a.game_transform(sim.network.segments[a.seg])
		last_step_usec = Time.get_ticks_usec() - t0
	_draw(_acc / h, player_game_pos)


func _draw(alpha: float, player_game_pos: Vector3) -> void:
	_fleet_builds_left = FLEET_BUILDS_PER_FRAME
	var counts: PackedInt32Array = []
	counts.resize(_mmis.size())
	var near: Array = []  # [dist, agent id, cls, Transform3D]
	var off: Vector3 = streamer.origin_offset
	var seen: Dictionary = {}
	for a: TrafficAgent in sim.agents:
		if not _curr.has(a.id):
			continue
		var cur: Transform3D = _curr[a.id]
		var xf: Transform3D = cur
		if _prev.has(a.id):
			var pv: Transform3D = _prev[a.id]
			if pv.origin.distance_to(cur.origin) < 15.0:
				xf = pv.interpolate_with(cur, clampf(alpha, 0.0, 1.0))
		xf.origin -= off
		var fv: Node3D = _fleet_visual(a) if a.fleet_truck != &"" else null
		if fv != null:
			fv.transform = xf * FleetLivery.agent_offset(fv)
			seen[a.id] = true
		var mm: MultiMesh = _mmis[a.cls].multimesh
		var i: int = counts[a.cls]
		if fv == null and i < mm.instance_count:
			mm.set_instance_transform(i, xf)
			mm.set_instance_color(i, a.color)
			counts[a.cls] = i + 1
		var d: float = (xf.origin + off).distance_to(player_game_pos)
		if d < PHYSICAL_RADIUS:
			near.append([d, a, xf])
	for c: int in _mmis.size():
		_mmis[c].multimesh.visible_instance_count = counts[c]
	for id: Variant in _fleet_visuals.keys():
		if not seen.has(id):
			(_fleet_visuals[id] as Node3D).queue_free()
			_fleet_visuals.erase(id)
	near.sort_custom(func(m: Array, n: Array) -> bool: return float(m[0]) < float(n[0]))
	var by_id: Dictionary = {}
	var cands: Array = []
	for e: Array in near:
		var ag: TrafficAgent = e[1]
		by_id[ag.id] = e
		cands.append([ag.id, float(e[0])])
	_body_agent = plan_assignment(_body_agent, cands, NEW_BODY_MIN_DIST, GraphicsProfile.traffic_physical())
	for i: int in _bodies.size():
		var b: AnimatableBody3D = _bodies[i]
		var id: int = _body_agent[i]
		if id < 0:
			b.process_mode = Node.PROCESS_MODE_DISABLED
			continue
		var e2: Array = by_id[id]
		var a2: TrafficAgent = e2[1]
		var xf2: Transform3D = e2[2]
		var enabled: bool = b.process_mode != Node.PROCESS_MODE_DISABLED
		if enabled and b.global_position.distance_to(xf2.origin) < TELEPORT_DIST and _body_cls[i] == a2.cls:
			b.global_transform = xf2  # same agent: a short kinematic move
			continue
		# New binding (or a jump): move it while it is out of the physics
		# space, so Jolt never sees a kinematic body cross the map in one
		# step (that launched the player's truck at 888 km/h in the probe).
		b.process_mode = Node.PROCESS_MODE_DISABLED
		var box: BoxShape3D = (b.get_child(0) as CollisionShape3D).shape as BoxShape3D
		box.size = body_box_size(a2.cls)
		(b.get_child(0) as CollisionShape3D).position = Vector3(0, box.size.y * 0.5 + 0.1, 0)
		b.global_transform = xf2
		_body_cls[i] = a2.cls
		b.process_mode = Node.PROCESS_MODE_INHERIT


## The real-model visual of a promoted company truck (built on first sight).
func _fleet_visual(a: TrafficAgent) -> Node3D:
	if _fleet_visuals.has(a.id):
		return _fleet_visuals[a.id]
	if a.fleet_model == &"" or _fleet_builds_left <= 0:
		return null
	_fleet_builds_left -= 1
	var v: Node3D = FleetLivery.build(a.fleet_model, a.fleet_body, a.color, a.driver_name)
	if v == null:
		return null
	add_child(v)
	_fleet_visuals[a.id] = v
	return v


func fleet_visual_count() -> int:
	return _fleet_visuals.size()


## Physics box of a traffic class: the real vehicle envelope (KitDims), with
## the bottom 0.1 m left open for ground clearance.
static func body_box_size(cls: int) -> Vector3:
	var d: Vector3 = KitDims.traffic_dims(cls)
	return Vector3(d.x, d.y - 0.1, d.z)


## Stable agent -> physics-body binding. `prev` holds the agent id per body
## (-1 = free); `cands` is [[agent id, distance to player]] sorted by
## distance. A body keeps its agent while that agent is still a candidate;
## free bodies take the nearest unbound candidates, but never one closer than
## `min_new_dist` to the player (a box must not appear inside the truck).
static func plan_assignment(prev: PackedInt32Array, cands: Array, min_new_dist: float, max_active: int = -1) -> PackedInt32Array:
	var out: PackedInt32Array = prev.duplicate()
	var cap: int = out.size() if max_active < 0 else clampi(max_active, 0, out.size())
	var live: Dictionary = {}
	for c: Array in cands:
		live[int(c[0])] = true
	var bound: Dictionary = {}
	for i: int in out.size():
		if i < cap and out[i] >= 0 and live.has(out[i]):
			bound[out[i]] = true
		else:
			out[i] = -1
	var slot: int = 0
	for c2: Array in cands:
		var id: int = int(c2[0])
		if bound.has(id) or float(c2[1]) < min_new_dist:
			continue
		while slot < cap and out[slot] >= 0:
			slot += 1
		if slot >= cap:
			break
		out[slot] = id
		bound[id] = true
	return out


func agent_count() -> int:
	return sim.agents.size()


func physical_count() -> int:
	var n: int = 0
	for b: AnimatableBody3D in _bodies:
		if b.process_mode != Node.PROCESS_MODE_DISABLED:
			n += 1
	return n
