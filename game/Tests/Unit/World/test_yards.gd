extends GutTest
## Stage 6 C: drive-in yards and freight docks (YardRules, pure geometry on
## the shipped road network) and their tile content (TileBuilder).


func _net() -> RoadNetwork:
	return RoadNetwork.shared()


func _yard_of(kind: StringName) -> Dictionary:
	for y: Dictionary in YardRules.yards(_net()):
		if y["kind"] == kind:
			return y
	return {}


## First yard of a kind whose building is the generic role building (not a
## Stage 8 D landmark).
func _generic_yard_of(kind: StringName) -> Dictionary:
	for y: Dictionary in YardRules.yards(_net()):
		if y["kind"] != kind:
			continue
		for poi: RoadPoi in _net().pois:
			if poi.id == int(y["poi"]):
				var p: Dictionary = {"id": poi.id, "kind": poi.kind, "name_key": poi.name_key, "place": poi.place_id}
				if WorldTile.building_for(p) == WorldTile.POI_BLOCKOUT[kind]:
					return y
	return {}


func test_every_service_and_freight_site_has_a_yard() -> void:
	var by_role: Dictionary = {}
	for y: Dictionary in YardRules.yards(_net()):
		by_role[y["role"]] = int(by_role.get(y["role"], 0)) + 1
	for role: StringName in [&"workshop", &"dealer", &"depot", &"dock"]:
		assert_gt(int(by_role.get(role, 0)), 0, "%s yards" % role)
	for poi: RoadPoi in _net().pois:
		if YardRules.ROLES.has(poi.kind):
			assert_false(YardRules.yard(_net(), poi).is_empty(), "POI %d (%s) has a yard" % [poi.id, poi.kind])


func test_yard_lies_off_the_road_in_front_of_the_building() -> void:
	var y: Dictionary = _yard_of(&"workshop")
	var poi: RoadPoi = null
	for p: RoadPoi in _net().pois:
		if p.id == int(y["poi"]):
			poi = p
	var s: RoadSegment = _net().segments[poi.segment]
	var road: Vector2 = s.point_at(poi.s)
	# The driveway starts at the road edge; the bay ends at the building front.
	var near: Vector2 = YardRules.from_yard(y, Vector2(0.0, YardRules.APRON_NEAR))
	assert_almost_eq(near.distance_to(road), s.half_width() + 0.1, 0.05, "apron starts at the road edge")
	var bay_back: Vector2 = YardRules.from_yard(y, Vector2(0.0, YardRules.BAY_BACK))
	assert_gt(bay_back.distance_to(road), near.distance_to(road) + 30.0, "the bay is deep in the yard")
	assert_true(YardRules.in_apron(y, YardRules.from_yard(y, Vector2(5.0, 0.0))))
	assert_false(YardRules.in_apron(y, road), "the carriageway is not the yard")
	assert_false(YardRules.in_apron(y, YardRules.from_yard(y, Vector2(0.0, YardRules.BUILDING_DEPTH))), "nor the building")
	assert_eq(YardRules.yard_at(YardRules.yards(_net()), YardRules.from_yard(y, Vector2(2.0, 4.0)))["poi"], y["poi"])
	assert_eq(YardRules.apron_corners(y).size(), 4)
	assert_eq(YardRules.bay_corners(y).size(), 4)


## Reversed square into the bay with the tail at the dock face = docked;
## nose-in, crooked, off-centre or short of the face is not.
func test_docking_needs_a_square_reverse_to_the_face() -> void:
	var y: Dictionary = _yard_of(&"freight_site")
	var out: Vector2 = y["out"]
	var half: float = 4.0
	var center_ok: Vector2 = YardRules.from_yard(y, Vector2(0.0, YardRules.BAY_BACK - 0.5 - half))
	var st: Dictionary = YardRules.stand(y, center_ok, -out, half)
	assert_true(bool(st["docked"]), "reversed in square: %s" % st)
	assert_true(bool(st["in_yard"]))
	assert_true(bool(st["in_bay"]))
	assert_false(bool(YardRules.stand(y, center_ok, out, half)["docked"]), "nose first is not docked")
	assert_false(bool(YardRules.stand(y, center_ok, (-out).rotated(deg_to_rad(15.0)), half)["docked"]), "15 degrees crooked")
	var off: Vector2 = YardRules.from_yard(y, Vector2(1.2, YardRules.BAY_BACK - 0.5 - half))
	assert_false(bool(YardRules.stand(y, off, -out, half)["docked"]), "1.2 m off the bay centreline")
	var short: Vector2 = YardRules.from_yard(y, Vector2(0.0, YardRules.BAY_BACK - 4.0 - half))
	var st2: Dictionary = YardRules.stand(y, short, -out, half)
	assert_false(bool(st2["docked"]), "4 m short of the dock face")
	assert_almost_eq(float(st2["tail_gap_m"]), 4.0, 0.05)


## Every freight industry and transport nagar loads and unloads at its own
## dock in its own town; story sites have none (town-edge steps).
func test_industries_find_their_dock() -> void:
	var list: Array[Dictionary] = YardRules.yards(_net())
	var cd: CareerData = CareerData.shared()
	var docked: int = 0
	for id: StringName in cd.industry_ids():
		var ind: Dictionary = cd.industry(id)
		var y: Dictionary = YardRules.dock_for(list, ind)
		if y.is_empty():
			continue
		docked += 1
		assert_eq(y["role"], &"dock")
		assert_eq(String(y["place"]), str(ind["place"]), "%s dock is in its town" % id)
	assert_eq(docked, cd.industry_ids().size(), "every industry has a dock")
	assert_true(YardRules.dock_for(list, {"name_key": "", "place": "pune"}).is_empty())


## The tile holding a yard builds a drivable concrete apron and painted bay
## lines that sit on (not under) the terrain mesh, and keeps trees off it.
func test_tile_builds_a_drivable_apron_on_the_ground() -> void:
	var y: Dictionary = _yard_of(&"freight_site")
	var g: Vector2 = y["origin"]
	var tile: Vector2i = Vector2i(floori(g.x / TileBuilder.TILE), floori(g.y / TileBuilder.TILE))
	var tb: TileBuilder = TileBuilder.new(_net(), MacroRelief.shared(), WorldData.shared(), tile)
	var d: Dictionary = tb.build()
	var yd: Dictionary = d["yards"]
	assert_gt(int(yd["count"]), 0)
	var verts: PackedVector3Array = yd["apron"]["verts"]
	assert_gt(verts.size(), 100)
	assert_eq((yd["collision"] as PackedVector3Array).size(), verts.size(), "the apron is a collider")
	assert_gt((yd["paint"]["verts"] as PackedVector3Array).size(), 0, "bay lines")
	var o: Vector2 = Vector2(tile.x * TileBuilder.TILE, tile.y * TileBuilder.TILE)
	var below: int = 0
	for v: Vector3 in verts:
		if v.y < tb.terrain_mesh_height(o + Vector2(v.x, v.z)) - 0.001:
			below += 1
	assert_eq(below, 0, "no apron vertex under the terrain mesh")
	var bay_c: Vector2 = YardRules.from_yard(y, Vector2(0.0, YardRules.BAY_BACK - 6.0))
	assert_false(tb._clear_of_roads(bay_c, 1.0), "the yard is kept clear of trees and buildings")


## Physically drivable: the bay is concrete under a ray, the driveway is
## flush with the carriageway, and a real truck dropped in the bay comes to
## rest on the apron.
func test_truck_rests_on_the_apron() -> void:
	WorldKit.shared().load_all()
	var y: Dictionary = _yard_of(&"freight_site")
	var g: Vector2 = y["origin"]
	var tile: Vector2i = TileBuilder.tile_of(g)
	var tb: TileBuilder = TileBuilder.new(_net(), MacroRelief.shared(), WorldData.shared(), tile)
	var wt: WorldTile = WorldTile.new()
	wt.setup(tb.build(), WorldKit.shared())
	add_child_autofree(wt)
	wt.build_all()
	await wait_physics_frames(2)
	var space: PhysicsDirectSpaceState3D = wt.get_world_3d().direct_space_state
	var bay: Vector2 = YardRules.from_yard(y, Vector2(0.0, YardRules.BAY_BACK - 6.0)) - tb.origin
	var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(bay.x, 900.0, bay.y), Vector3(bay.x, -100.0, bay.y)))
	assert_false(hit.is_empty(), "bay hit")
	if hit.is_empty():
		return
	assert_eq(SurfaceTags.surface_of(hit["collider"]), &"concrete_dry", "the bay is concrete")
	var bay_h: float = (hit["position"] as Vector3).y
	# Driveway at the road edge: level with the carriageway.
	var poi: RoadPoi = null
	for p: RoadPoi in _net().pois:
		if p.id == int(y["poi"]):
			poi = p
	var edge: Vector2 = YardRules.from_yard(y, Vector2(0.0, YardRules.APRON_NEAR + 0.5)) - tb.origin
	var hit2: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(edge.x, 900.0, edge.y), Vector3(edge.x, -100.0, edge.y)))
	assert_false(hit2.is_empty(), "driveway hit")
	if not hit2.is_empty():
		var road_h: float = _net().segments[poi.segment].height_at_s(poi.s)
		assert_almost_eq((hit2["position"] as Vector3).y, road_h, 0.15, "driveway flush with the road")
	var ft: FleetTruck = FleetTruck.new()
	ft.model = &"lp1109"
	var truck: TruckBody = TruckBody.new(ft.build_spec(TruckCatalog.shared()))
	add_child_autofree(truck)
	truck.global_position = Vector3(bay.x, bay_h + 1.5, bay.y)
	await wait_physics_frames(180)
	assert_almost_eq(truck.global_position.y, bay_h + 1.0, 1.2, "resting on the apron (y %.2f, apron %.2f)" % [truck.global_position.y, bay_h])
	assert_lt(truck.linear_velocity.length(), 0.5, "at rest")


## Stage 6 G: each yard has the building of its role (workshop, dealer,
## depot godown, freight dock shed) with its name on the fascia, and the
## building's wall stands on the bay's back line, so a truck reversed to the
## dock face touches the building.
func test_each_yard_has_its_own_building_on_the_bay_line() -> void:
	WorldKit.shared().load_all()
	var want: Dictionary = {&"workshop": &"yard_workshop", &"dealership": &"yard_dealer", &"depot_plot": &"yard_depot",
		&"freight_site": &"yard_dock", &"transport_nagar": &"yard_dock"}
	for kind: StringName in want:
		assert_eq(WorldTile.POI_BLOCKOUT[kind], want[kind], "%s building" % kind)
	for kind: StringName in [&"workshop", &"dealership", &"depot_plot", &"freight_site"]:
		# Stage 8 D: story landmarks replace the role building at a few sites
		# (test_story_buildings covers them); check a generic yard here.
		var y: Dictionary = _generic_yard_of(kind)
		var kit_id: StringName = want[kind]
		var tb: TileBuilder = TileBuilder.new(_net(), MacroRelief.shared(), WorldData.shared(), TileBuilder.tile_of(y["origin"]))
		var wt: WorldTile = WorldTile.new()
		wt.setup(tb.build(), WorldKit.shared())
		add_child_autofree(wt)
		wt.build_all()
		await wait_physics_frames(2)
		# The building instance nearest the yard, and its fascia sign.
		var centre: Vector2 = YardRules.from_yard(y, Vector2(0.0, YardRules.BUILDING_DEPTH)) - tb.origin
		var bld: Node3D = null
		for n: Node in wt.get_children():
			if n is Node3D and n.scene_file_path == String(WorldKit.PATHS[kit_id]):
				var p: Vector3 = (n as Node3D).position
				if Vector2(p.x, p.z).distance_to(centre) < 1.0:
					bld = n as Node3D
		assert_not_null(bld, "%s stands behind its yard" % kit_id)
		if bld == null:
			continue
		var sign: Label3D = bld.get_node_or_null(^"FasciaSign") as Label3D
		assert_not_null(sign, "%s has a fascia sign" % kit_id)
		if sign != null:
			assert_eq(sign.text, tr(StringName(y["name_key"])), "named after the site")
		# A ray along the bay towards the building meets its wall at BAY_BACK.
		var space: PhysicsDirectSpaceState3D = wt.get_world_3d().direct_space_state
		var a: Vector2 = YardRules.from_yard(y, Vector2(0.0, YardRules.BAY_BACK - 4.0)) - tb.origin
		var b: Vector2 = YardRules.from_yard(y, Vector2(0.0, YardRules.BUILDING_DEPTH)) - tb.origin
		var h: float = bld.position.y + 2.5
		var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(a.x, h, a.y), Vector3(b.x, h, b.y)))
		assert_false(hit.is_empty(), "%s wall hit" % kit_id)
		if not hit.is_empty():
			var at: Vector3 = hit["position"]
			var depth: float = YardRules.to_yard(y, Vector2(at.x, at.z) + tb.origin).y
			assert_almost_eq(depth, YardRules.BAY_BACK, 0.1, "%s wall on the bay's back line" % kit_id)
		wt.queue_free()
