extends GutTest
## Open-world geometry and streaming (stage-0 report section 10): tile
## content, terrain/road conformity, height-field collision, wet surface
## tags, streamer scheduling, floating-origin re-base, and the per-step
## main-thread cost that keeps streaming hitch-free.

var _net: RoadNetwork
var _rel: MacroRelief
var _data: WorldData
var _kit: WorldKit
var _home: Vector2i


func before_all() -> void:
	_net = RoadNetwork.shared()
	_rel = MacroRelief.shared()
	_data = WorldData.shared()
	_kit = WorldKit.shared()
	_kit.load_all()
	_home = TileBuilder.tile_of(_data.places[&"dharashiv"]["pos"])


func _build(t: Vector2i) -> Dictionary:
	return TileBuilder.new(_net, _rel, _data, t).build()


func test_kit_assets_all_loaded() -> void:
	assert_true(_kit.is_loaded(), "every kit GLB loaded through load_threaded_request")
	for id: StringName in WorldKit.PATHS:
		assert_not_null(_kit.scenes.get(id, null), "kit scene %s" % id)
		assert_not_null(_kit.meshes.get(id, null), "kit mesh %s" % id)


func test_tile_build_is_deterministic() -> void:
	var a: Dictionary = _build(_home)
	var b: Dictionary = _build(_home)
	assert_eq((a["roads"]["asphalt"]["verts"] as PackedVector3Array), (b["roads"]["asphalt"]["verts"] as PackedVector3Array))
	assert_eq((a["terrain"]["heights"] as PackedFloat32Array), (b["terrain"]["heights"] as PackedFloat32Array))
	assert_eq((a["vegetation"]["trees"] as Array).size(), (b["vegetation"]["trees"] as Array).size())


func test_home_tile_has_roads_town_and_pois() -> void:
	var r: Dictionary = _build(_home)
	assert_gt((r["roads"]["asphalt"]["verts"] as PackedVector3Array).size(), 1000, "Dharashiv tile has road ribbons")
	assert_gt((r["roads"]["paint_white"]["verts"] as PackedVector3Array).size(), 0, "lane markings")
	assert_gt((r["buildings"]["shops"] as Array).size() + (r["buildings"]["houses"] as Array).size(), 5, "town frontage")
	assert_gt((r["vegetation"]["trees"] as Array).size(), 10, "trees")
	assert_eq(r["region"], &"marathwada")


func test_town_tile_has_building_occluders() -> void:
	var r: Dictionary = _build(_home)
	var occ: Dictionary = r["buildings"]["occluder"]
	var n_boxes: int = (r["buildings"]["boxes"] as Array).size()
	assert_eq((occ["verts"] as PackedVector3Array).size(), n_boxes * 8)
	assert_eq((occ["indices"] as PackedInt32Array).size(), n_boxes * 36)
	var wt: WorldTile = WorldTile.new()
	wt.setup(r, _kit)
	add_child_autofree(wt)
	wt.build_all()
	var oi: OccluderInstance3D = wt.get_node_or_null("BuildingOccluders") as OccluderInstance3D
	assert_not_null(oi, "town tile has an occluder")
	if oi != null:
		assert_eq((oi.occluder as ArrayOccluder3D).vertices.size(), n_boxes * 8)
	assert_true(bool(ProjectSettings.get_setting("rendering/occlusion_culling/use_occlusion_culling")), "occlusion culling enabled")
	# Conservative: every occluder vertex lies inside its building box.
	var e: Array = (r["buildings"]["boxes"] as Array)[0]
	var local: Vector3 = (e[0] as Transform3D).affine_inverse() * (occ["verts"] as PackedVector3Array)[0]
	var half: Vector3 = (e[1] as Vector3) * 0.5
	assert_true(absf(local.x) < half.x and absf(local.y) < half.y and absf(local.z) < half.z)


## Real-scale collision (user requirement 2026-11-29): tree trunks and every
## building collider (main mass + stair/awning details) are in the tile.
func test_trees_and_buildings_collide_at_real_scale() -> void:
	var r: Dictionary = _build(_home)
	var wt: WorldTile = WorldTile.new()
	wt.setup(r, _kit)
	add_child_autofree(wt)
	wt.build_all()
	var trees: Array = r["vegetation"]["trees"]
	var trunks: StaticBody3D = wt.get_node_or_null("TreeTrunks") as StaticBody3D
	assert_not_null(trunks, "tree trunk colliders")
	if trunks != null:
		assert_eq(trunks.get_child_count(), trees.size(), "one trunk per tree")
		var cs: CollisionShape3D = trunks.get_child(0) as CollisionShape3D
		var sc: float = (trees[0] as Transform3D).basis.get_scale().y
		assert_almost_eq((cs.shape as CylinderShape3D).radius, KitDims.NEEM_TRUNK_RADIUS * sc, 0.001)
	var b: StaticBody3D = wt.get_node_or_null("Buildings") as StaticBody3D
	var n_buildings: int = (r["buildings"]["houses"] as Array).size() + (r["buildings"]["shops"] as Array).size()
	assert_not_null(b)
	if b != null:
		assert_eq(b.get_child_count(), n_buildings * 2, "main mass + detail collider per building")


func test_every_poi_kind_has_a_blockout() -> void:
	var kinds: Dictionary = {}
	for poi: RoadPoi in _net.pois:
		kinds[poi.kind] = true
	assert_gt(kinds.size(), 8)
	for k: StringName in kinds:
		assert_true(WorldTile.POI_BLOCKOUT.has(k), "POI kind %s has a Tier-A blockout" % k)
		if WorldTile.POI_BLOCKOUT.has(k):
			assert_true(WorldKit.PATHS.has(WorldTile.POI_BLOCKOUT[k]), "blockout %s is a kit asset" % WorldTile.POI_BLOCKOUT[k])


func test_terrain_never_covers_the_road() -> void:
	var tb: TileBuilder = TileBuilder.new(_net, _rel, _data, _home)
	var checked: int = 0
	for code: int in _net.pieces_in_rect(Rect2(tb.origin, Vector2(TileBuilder.TILE, TileBuilder.TILE))):
		var s: RoadSegment = _net.segments[RoadNetwork.code_segment(code)]
		if s.bridge:
			continue
		var i: int = RoadNetwork.code_piece(code)
		var p: Vector2 = (s.points[i] + s.points[i + 1]) * 0.5
		var road_h: float = (s.heights[i] + s.heights[i + 1]) * 0.5
		# Lowest road wins under overpasses, so only check where this road is the lowest nearby.
		var g: float = tb.ground_height(p)
		assert_true(g <= road_h + 0.05, "ground %.2f under road %.2f at %s" % [g, road_h, p])
		checked += 1
	assert_gt(checked, 20)


func test_height_field_collider_matches_ground() -> void:
	var r: Dictionary = _build(_home)
	var wt: WorldTile = WorldTile.new()
	wt.setup(r, _kit)
	add_child_autofree(wt)
	wt.build_all()
	await wait_physics_frames(2)
	var tb: TileBuilder = TileBuilder.new(_net, _rel, _data, _home)
	var space: PhysicsDirectSpaceState3D = wt.get_world_3d().direct_space_state
	var hits: int = 0
	for k: int in 12:
		var local: Vector2 = Vector2(83.0 + k * 71.0, 911.0 - k * 67.0)
		var g: Vector2 = tb.origin + local
		if _net.nearest(g, 40.0).size() > 0:
			continue  # roads have their own collider
		var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(Vector3(local.x, 900.0, local.y), Vector3(local.x, -100.0, local.y))
		var hit: Dictionary = space.intersect_ray(q)
		assert_false(hit.is_empty(), "terrain hit at %s" % local)
		if not hit.is_empty():
			assert_almost_eq((hit["position"] as Vector3).y, tb.ground_height(g), 0.6, "height field vs ground at %s" % local)
			assert_eq(SurfaceTags.surface_of(hit["collider"]), &"earth_dry")
			hits += 1
	assert_gt(hits, 4)


func test_road_collider_surface_goes_wet_and_dry() -> void:
	var wt: WorldTile = WorldTile.new()
	wt.setup(_build(_home), _kit)
	add_child_autofree(wt)
	wt.build_all()
	var road: StaticBody3D = null
	for b: StaticBody3D in wt.colliders:
		if String(b.name).begins_with("Road_asphalt"):
			road = b
	assert_not_null(road, "asphalt road collider")
	if road == null:
		return
	var dry: StringName = SurfaceTags.surface_of(road)
	wt.apply_wetness(true)
	assert_eq(SurfaceTags.surface_of(road), &"asphalt_wet", "wet weather -> asphalt_wet (D-16 wet braking)")
	wt.apply_wetness(false)
	assert_eq(SurfaceTags.surface_of(road), dry)


func test_build_steps_stay_inside_frame_budget() -> void:
	# Main-thread work per streaming step (headless). The hitch target is
	# < 50 ms on user hardware; each step must stay far below it.
	var worst: int = 0
	for dt: Vector2i in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(0, 1)]:
		var wt: WorldTile = WorldTile.new()
		wt.setup(_build(_home + dt), _kit)
		add_child_autofree(wt)
		while true:
			var t0: int = Time.get_ticks_usec()
			var done: bool = wt.step_build()
			worst = maxi(worst, Time.get_ticks_usec() - t0)
			if done:
				break
	gut.p("worst build step %.2f ms" % (worst / 1000.0))
	assert_lt(worst, 25000, "worst build step %.2f ms" % (worst / 1000.0))


func test_streamer_loads_area_and_rebases() -> void:
	var st: WorldStreamer = WorldStreamer.new(_net, _rel, _data, _kit)
	add_child_autofree(st)
	var spawn: Vector2 = _data.places[&"dharashiv"]["pos"]
	st.reset_origin(spawn)
	var player: Vector3 = Vector3(spawn.x, 0, spawn.y) - st.origin_offset
	for i: int in 2000:
		st.update_focus(player)
		if st.is_area_ready(1):
			break
		await wait_process_frames(1)
	assert_true(st.is_area_ready(1), "3x3 around the player built")
	for k: Vector2i in st.tiles:
		assert_eq((st.tiles[k] as WorldTile).position, WorldTile.tile_origin(k) - st.origin_offset)
	var deltas: Array[Vector3] = []
	st.rebased.connect(func(d: Vector3) -> void: deltas.append(d))
	var before: Vector3 = st.origin_offset
	player += Vector3(2600.0, 0, 0)  # drive 2.6 km east
	st.update_focus(player)
	assert_eq(deltas.size(), 1, "one re-base")
	if deltas.size() == 1:
		assert_eq(fmod(deltas[0].x, TileBuilder.TILE), 0.0, "re-base by whole tiles")
		assert_eq(st.origin_offset, before + deltas[0])
		for k2: Vector2i in st.tiles:
			assert_eq((st.tiles[k2] as WorldTile).position, WorldTile.tile_origin(k2) - st.origin_offset)


func test_far_tiles_unload() -> void:
	var st: WorldStreamer = WorldStreamer.new(_net, _rel, _data, _kit)
	add_child_autofree(st)
	var spawn: Vector2 = _data.places[&"dharashiv"]["pos"]
	st.reset_origin(spawn)
	for i: int in 600:
		st.update_focus(Vector3(spawn.x, 0, spawn.y) - st.origin_offset)
		if st.is_area_ready(1):
			break
		await wait_process_frames(1)
	var loaded: int = st.tiles.size()
	assert_gt(loaded, 0)
	var far: Vector2 = _data.places[&"solapur"]["pos"]
	st.reset_origin(far)
	st.update_focus(Vector3(far.x, 0, far.y) - st.origin_offset)
	for k: Vector2i in st.tiles:
		var d: Vector2i = (k - st.focus_tile).abs()
		assert_true(maxi(d.x, d.y) <= WorldStreamer.UNLOAD_RADIUS, "tile %s unloaded" % k)


func test_spawn_is_on_a_dharashiv_corridor_lane() -> void:
	var xf: Transform3D = OpenWorld.spawn_transform(_net, &"dharashiv")
	var p: Vector2 = Vector2(xf.origin.x, xf.origin.z)
	var near: Dictionary = _net.nearest(p, 20.0)
	assert_false(near.is_empty(), "spawn on a road")
	assert_lt(p.distance_to(_data.places[&"dharashiv"]["pos"]), 600.0)
	if not near.is_empty():
		var s: RoadSegment = _net.segments[int(near["seg"])]
		assert_false(s.is_local, "main corridor")
		assert_almost_eq(xf.origin.y, s.height_at_s(float(near["s"])) + 1.2, 0.3)
