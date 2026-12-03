class_name WorldStreamer
extends Node3D
## 1 km tile streaming with a floating origin (stage-0 report section 10).
##  * Tile content is generated off the main thread (WorkerThreadPool) from
##    the read-only Sim world data; the kit GLBs it instances are loaded with
##    ResourceLoader.load_threaded_request (WorldKit).
##  * Finished tiles are turned into nodes on the main thread in small steps
##    (one mesh, collider, sign or POI each; Stage 8 E2) under a per-frame
##    time budget, so streaming never stalls a frame. Unloading is budgeted
##    the same way: a far tile is hidden and leaves the physics space at
##    once, then its nodes are freed a few per frame.
##  * Floating origin: the scene origin follows the player in whole tiles
##    once they are REBASE_DISTANCE from it; everything world-placed shifts
##    by the same delta (signal `rebased`), physics state included.
## Streaming knows nothing about business logic.

signal rebased(delta: Vector3)
signal tile_ready(tile: Vector2i)

const LOAD_RADIUS: int = 2
const UNLOAD_RADIUS: int = 3
const REBASE_DISTANCE: float = 2000.0
const MAX_JOBS: int = 2
## Lifetime counters (hitch attribution in the probe / perf HUD).
var unloaded_total: int = 0
var added_total: int = 0
var built_total: int = 0
var jobs_total: int = 0
## Concurrent tile jobs: leave one core to the main thread (on a 2-core
## machine two jobs starved it and produced ~38 ms frames in the probe).
var max_jobs: int = clampi(OS.get_processor_count() - 1, 1, MAX_JOBS)
## Main-thread budget per frame for node construction.
const FRAME_BUDGET_USEC: int = 4000
## Children of an unloading tile freed per unload step.
const UNLOAD_NODES_PER_STEP: int = 12
## Slowest single build / unload step so far, by step name (hitch probe,
## F3): {name: usec}. `worst_step` is the slowest of all.
var step_max_usec: Dictionary = {}
var worst_step: StringName = &""
var worst_step_usec: int = 0

var network: RoadNetwork
var relief: MacroRelief
var world_data: WorldData
var kit: WorldKit
## Game-space position of this node's origin (multiples of TILE in x/z).
var origin_offset: Vector3 = Vector3.ZERO
var tiles: Dictionary = {}  # Vector2i -> WorldTile (built or building)
var focus_tile: Vector2i = Vector2i(1 << 20, 0)
var wet: bool = false
var last_frame_build_usec: int = 0
var max_frame_build_usec: int = 0

var _jobs: Dictionary = {}  # Vector2i -> WorkerThreadPool task id
## Worker results live in a separate RefCounted box so a running task never
## holds a call on this node (the node can be freed while tiles build).
var _box: JobBox = JobBox.new()
var _building: Array[WorldTile] = []
var _unloading: Array[WorldTile] = []
var _relevant_cache: Dictionary = {}


func _init(p_network: RoadNetwork = null, p_relief: MacroRelief = null, p_data: WorldData = null, p_kit: WorldKit = null) -> void:
	network = p_network if p_network != null else RoadNetwork.shared()
	relief = p_relief if p_relief != null else MacroRelief.shared()
	world_data = p_data if p_data != null else WorldData.shared()
	kit = p_kit if p_kit != null else WorldKit.shared()
	name = "WorldStreamer"


class JobBox:
	extends RefCounted
	var mutex: Mutex = Mutex.new()
	var results: Dictionary = {}


static func _run_job(box: JobBox, net: RoadNetwork, rel: MacroRelief, data: WorldData, t: Vector2i) -> void:
	var r: Dictionary = TileBuilder.new(net, rel, data, t).build()
	box.mutex.lock()
	box.results[t] = r
	box.mutex.unlock()


func _exit_tree() -> void:
	wait_for_jobs()


## Blocks until every running tile job has finished (shutdown, tests).
func wait_for_jobs() -> void:
	for t: Vector2i in _jobs.keys():
		WorkerThreadPool.wait_for_task_completion(int(_jobs[t]))
	_jobs.clear()


## Game-space (x, z) of a scene-space position.
func to_game(local: Vector3) -> Vector2:
	return Vector2(local.x + origin_offset.x, local.z + origin_offset.z)


func to_scene(game: Vector3) -> Vector3:
	return game - origin_offset


## Moves the origin so that `game_pos` is near the scene origin (used at
## spawn; no `rebased` signal - callers place things afterwards).
func reset_origin(game_pos: Vector2) -> void:
	var t: Vector2i = TileBuilder.tile_of(game_pos)
	origin_offset = WorldTile.tile_origin(t)
	for k: Vector2i in tiles:
		(tiles[k] as WorldTile).position = WorldTile.tile_origin(k) - origin_offset


## Call every frame with the player's scene-space position.
func update_focus(player_scene_pos: Vector3) -> void:
	if Vector2(player_scene_pos.x, player_scene_pos.z).length() > REBASE_DISTANCE:
		_rebase(player_scene_pos)
		player_scene_pos -= _last_delta
	var ft: Vector2i = TileBuilder.tile_of(to_game(player_scene_pos))
	if ft != focus_tile:
		focus_tile = ft
		_refresh_wanted()
	_collect_results()
	_build_some()


var _last_delta: Vector3 = Vector3.ZERO


func _rebase(player_scene_pos: Vector3) -> void:
	var t: Vector2i = TileBuilder.tile_of(Vector2(player_scene_pos.x, player_scene_pos.z))
	var delta: Vector3 = WorldTile.tile_origin(t)
	_last_delta = delta
	origin_offset += delta
	for k: Vector2i in tiles:
		(tiles[k] as WorldTile).position -= delta
	for wt: WorldTile in _unloading:
		if is_instance_valid(wt):
			wt.position -= delta
	rebased.emit(delta)


func wanted_tiles(center: Vector2i, radius: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for dz: int in range(-radius, radius + 1):
		for dx: int in range(-radius, radius + 1):
			var t: Vector2i = center + Vector2i(dx, dz)
			if _is_relevant(t):
				out.append(t)
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (a - center).length_squared() < (b - center).length_squared())
	return out


func _is_relevant(t: Vector2i) -> bool:
	if not _relevant_cache.has(t):
		_relevant_cache[t] = TileBuilder.is_relevant(network, relief, t)
	return bool(_relevant_cache[t])


func _refresh_wanted() -> void:
	# Unload far tiles.
	for k: Vector2i in tiles.keys():
		var d: Vector2i = (k - focus_tile).abs()
		if maxi(d.x, d.y) > UNLOAD_RADIUS:
			var wt: WorldTile = tiles[k]
			_building.erase(wt)
			wt.begin_unload()
			_unloading.append(wt)
			tiles.erase(k)
			unloaded_total += 1
	_box.mutex.lock()
	for k: Vector2i in _box.results.keys():
		var d2: Vector2i = (k - focus_tile).abs()
		if maxi(d2.x, d2.y) > UNLOAD_RADIUS:
			_box.results.erase(k)
	_box.mutex.unlock()
	_schedule()


func _schedule() -> void:
	for t: Vector2i in wanted_tiles(focus_tile, LOAD_RADIUS):
		if _jobs.size() >= max_jobs:
			return
		if tiles.has(t) or _jobs.has(t):
			continue
		_box.mutex.lock()
		var done: bool = _box.results.has(t)
		_box.mutex.unlock()
		if done:
			continue
		jobs_total += 1
		_jobs[t] = WorkerThreadPool.add_task(_run_job.bind(_box, network, relief, world_data, t), false, "world tile")


## Stage 8 E2: a graphics-tier change rescales the draw distances of the
## tiles already built (new tiles read the tier when they build).
func rescale_tiles() -> void:
	for t: Vector2i in tiles:
		(tiles[t] as WorldTile).rescale()


func _collect_results() -> void:
	for t: Vector2i in _jobs.keys():
		var id: int = int(_jobs[t])
		if WorkerThreadPool.is_task_completed(id):
			WorkerThreadPool.wait_for_task_completion(id)
			_jobs.erase(t)
	_box.mutex.lock()
	var ready: Array = _box.results.keys()
	_box.mutex.unlock()
	if not kit.is_loaded():
		_schedule()
		return
	for t: Vector2i in ready:
		_box.mutex.lock()
		var r: Dictionary = _box.results[t]
		_box.results.erase(t)
		_box.mutex.unlock()
		var d: Vector2i = (t - focus_tile).abs()
		if maxi(d.x, d.y) > UNLOAD_RADIUS or tiles.has(t):
			continue
		var wt: WorldTile = WorldTile.new()
		wt.setup(r, kit)
		wt.position = WorldTile.tile_origin(t) - origin_offset
		add_child(wt)
		tiles[t] = wt
		_building.append(wt)
		added_total += 1
	_schedule()


func _build_some() -> void:
	var start: int = Time.get_ticks_usec()
	_building.sort_custom(func(a: WorldTile, b: WorldTile) -> bool:
		return (a.tile - focus_tile).length_squared() < (b.tile - focus_tile).length_squared())
	# Unloading first (it frees memory and physics bodies), then building;
	# both share the budget and always make some progress.
	while not _unloading.is_empty() and Time.get_ticks_usec() - start < FRAME_BUDGET_USEC / 2:
		var u: WorldTile = _unloading[0]
		var t0: int = Time.get_ticks_usec()
		if not is_instance_valid(u) or u.step_unload(UNLOAD_NODES_PER_STEP):
			_unloading.pop_front()
		_note_step(&"unload", Time.get_ticks_usec() - t0)
	while not _building.is_empty() and Time.get_ticks_usec() - start < FRAME_BUDGET_USEC:
		var wt: WorldTile = _building[0]
		var t1: int = Time.get_ticks_usec()
		var done: bool = wt.step_build()
		_note_step(wt.last_step_name, Time.get_ticks_usec() - t1)
		if done:
			_building.pop_front()
			built_total += 1
			wt.apply_wetness(wet)
			tile_ready.emit(wt.tile)
	last_frame_build_usec = Time.get_ticks_usec() - start
	max_frame_build_usec = maxi(max_frame_build_usec, last_frame_build_usec)


func _note_step(step: StringName, usec: int) -> void:
	if usec > int(step_max_usec.get(step, 0)):
		step_max_usec[step] = usec
	if usec > worst_step_usec:
		worst_step_usec = usec
		worst_step = step


func unloading_count() -> int:
	return _unloading.size()


func set_wet(p_wet: bool) -> void:
	if p_wet == wet:
		return
	wet = p_wet
	for k: Vector2i in tiles:
		(tiles[k] as WorldTile).apply_wetness(wet)


func is_tile_built(t: Vector2i) -> bool:
	return tiles.has(t) and (tiles[t] as WorldTile).is_built()


## True when every relevant tile within `radius` of the focus is built.
func is_area_ready(radius: int = 1) -> bool:
	for t: Vector2i in wanted_tiles(focus_tile, radius):
		if not is_tile_built(t):
			return false
	return true


func pending_count() -> int:
	return _jobs.size() + _building.size() + _unloading.size()
