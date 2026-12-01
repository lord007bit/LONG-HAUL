extends GutTest
## Stage 8 D: story landmarks (hero buildings of the story places) and the
## unique dhaba / fuel / toll buildings (tools/blender/story_buildings.py,
## WorldTile.building_for).


func _net() -> RoadNetwork:
	return RoadNetwork.shared()


func _dict(poi: RoadPoi) -> Dictionary:
	return {"id": poi.id, "kind": poi.kind, "name_key": poi.name_key, "place": poi.place_id, "road_class": poi.road_class}


func _all_buildings() -> Array[StringName]:
	var out: Array[StringName] = []
	for v: Variant in WorldTile.LANDMARKS.values() + WorldTile.LANDMARK_PLACES.values() + WorldTile.FUEL_KITS.values():
		out.append(v as StringName)
	for kind: StringName in WorldTile.POI_VARIANTS:
		for v: Variant in WorldTile.POI_VARIANTS[kind]:
			if not out.has(v as StringName):
				out.append(v as StringName)
	out.append_array(WorldTile.TOLL_OFFICES)
	return out


func test_every_building_is_a_kit_asset_with_a_name_board() -> void:
	for id: StringName in _all_buildings():
		assert_true(WorldKit.PATHS.has(id), "%s is a kit asset" % id)
		if WorldKit.PATHS.has(id):
			assert_true(ResourceLoader.exists(String(WorldKit.PATHS[id])), "%s GLB exists" % id)
		if id != &"dhaba":
			assert_true(WorldTile.BUILDING_SIGN.has(id), "%s has a name board position" % id)


## Each landmark stands at a real site of the network, and the two story
## places added as "landmark" sites sit where story.json puts them.
func test_every_landmark_has_its_site() -> void:
	var found: Dictionary = {}
	for poi: RoadPoi in _net().pois:
		var b: StringName = WorldTile.building_for(_dict(poi))
		if String(b).begins_with("lmk_"):
			found[b] = int(found.get(b, 0)) + 1
	for id: Variant in WorldTile.LANDMARKS.values() + WorldTile.LANDMARK_PLACES.values():
		assert_eq(int(found.get(id, 0)), 1, "%s is built exactly once" % id)
	for sid: StringName in [&"sahyadri_dhaba", &"datta_stall"]:
		var site: Dictionary = CareerData.shared().industry(sid)
		assert_false(site.is_empty(), "story site %s" % sid)
		var ok: bool = false
		for poi: RoadPoi in _net().pois:
			if poi.kind == &"landmark" and poi.name_key == StringName(str(site.get("name_key", ""))):
				ok = poi.place_id == StringName(str(site.get("place", "")))
		assert_true(ok, "%s is a landmark POI at %s" % [sid, site.get("place", "")])


func test_variants_are_deterministic_and_all_in_use() -> void:
	var seen: Dictionary = {}
	for poi: RoadPoi in _net().pois:
		var d: Dictionary = _dict(poi)
		var b: StringName = WorldTile.building_for(d)
		assert_eq(WorldTile.building_for(d.duplicate()), b, "same POI, same building")
		seen[b] = true
		if poi.kind == &"fuel":
			assert_eq(b, WorldTile.FUEL_KITS[poi.name_key], "fuel station in its brand's colours")
	for v: Variant in WorldTile.POI_VARIANTS[&"dhaba"]:
		assert_true(seen.has(v), "dhaba variant %s appears on the map" % v)
	for v: Variant in WorldTile.FUEL_KITS.values():
		assert_true(seen.has(v), "fuel brand building %s appears" % v)
	assert_eq(WorldTile.toll_office_for(&"sh2"), &"toll_office_small")
	assert_eq(WorldTile.toll_office_for(&"nh4"), &"toll_office")
	assert_eq(WorldTile.toll_office_for(&"expressway"), &"toll_office")
	for n: int in [2, 3]:
		for id: int in 50:
			var i: int = WorldTile.variant_index(id, n)
			assert_true(i >= 0 and i < n)


func _tile_for(poi: RoadPoi) -> Array:
	WorldKit.shared().load_all()
	var tb: TileBuilder = TileBuilder.new(_net(), MacroRelief.shared(), WorldData.shared(), TileBuilder.tile_of(poi.pos))
	var wt: WorldTile = WorldTile.new()
	wt.setup(tb.build(), WorldKit.shared())
	add_child_autofree(wt)
	wt.build_all()
	return [wt, tb]


func _instances(wt: WorldTile, id: StringName) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for n: Node in wt.get_children():
		if n is Node3D and n.scene_file_path == String(WorldKit.PATHS[id]):
			out.append(n as Node3D)
	return out


## The hero building stands in the tile of its site with the site's name on
## its board and a collider a truck can hit.
func test_landmark_tiles_build_the_hero_building() -> void:
	for key: StringName in [&"MAP_SITE_SAHYADRI_DHABA", &"MAP_SITE_JNPA_GATE"]:
		var poi: RoadPoi = null
		for p: RoadPoi in _net().pois:
			if p.name_key == key:
				poi = p
		assert_not_null(poi, "site %s" % key)
		if poi == null:
			continue
		var id: StringName = WorldTile.LANDMARKS[key]
		var r: Array = _tile_for(poi)
		var wt: WorldTile = r[0]
		await wait_physics_frames(2)
		var blds: Array[Node3D] = _instances(wt, id)
		assert_eq(blds.size(), 1, "%s built once in its tile" % id)
		if blds.is_empty():
			continue
		var sign: Label3D = blds[0].get_node_or_null(^"FasciaSign") as Label3D
		assert_not_null(sign, "%s has its name board" % id)
		if sign != null:
			assert_eq(sign.text, tr(key))
		assert_gt(blds[0].find_children("*", "StaticBody3D", true, false).size(), 0, "%s has collision" % id)
		wt.queue_free()


## The plaza office stands beside the outer toll island with a clear gap,
## never on the carriageway.
func test_toll_office_stands_clear_of_the_lanes() -> void:
	var poi: RoadPoi = null
	for p: RoadPoi in _net().pois:
		if p.kind == &"toll":
			poi = p
			break
	var r: Array = _tile_for(poi)
	var wt: WorldTile = r[0]
	var tb: TileBuilder = r[1]
	await wait_physics_frames(2)
	var office: StringName = WorldTile.toll_office_for(poi.road_class)
	var blds: Array[Node3D] = _instances(wt, office)
	assert_gt(blds.size(), 0, "plaza has its office")
	var s: RoadSegment = _net().segments[poi.segment]
	var road: Vector2 = s.point_at(poi.s) - tb.origin
	var outer: float = absf(WorldTile.toll_island_offsets(s.half_width(), s.median_w)[1]) + KitDims.TOLL_ISLAND_W * 0.5
	var nearest: float = INF
	for b: Node3D in blds:
		nearest = minf(nearest, Vector2(b.position.x, b.position.z).distance_to(road))
	assert_gt(nearest, outer + WorldTile.TOLL_OFFICE_GAP, "office %.1f m from the road centre, islands end at %.1f m" % [nearest, outer])
	if not blds.is_empty():
		assert_not_null(blds[0].get_node_or_null(^"FasciaSign"), "office shows the plaza name")
	wt.queue_free()
