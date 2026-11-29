extends GutTest
## Stage 2 asset kit import tests: every Blender-built GLB imports, stays
## within its category budget (tris, <= 2 surfaces), has the collision its
## category needs, and traffic bodies expose the M_paint_body surface that
## TrafficSystem tints per instance.
## Stage 3 carry-over (user, 2026-11-29): every placeholder asset is at
## accurate real-world scale (KitDims), and the colliders and clearances that
## truck turning and collision tests rely on match it.

const KIT: Dictionary = {
	"res://Assets/Buildings/bld_house_flat/bld_house_flat.glb": {"tris": 8000, "collision": true},
	"res://Assets/Buildings/bld_shop_row/bld_shop_row.glb": {"tris": 8000, "collision": true},
	"res://Assets/Buildings/bld_dhaba/bld_dhaba.glb": {"tris": 8000, "collision": true},
	"res://Assets/Props/prop_crash_barrier/prop_crash_barrier.glb": {"tris": 5000, "collision": true},
	"res://Assets/Props/prop_toll_booth/prop_toll_booth.glb": {"tris": 5000, "collision": true},
	"res://Assets/Props/prop_fuel_canopy/prop_fuel_canopy.glb": {"tris": 5000, "collision": true},
	"res://Assets/Props/prop_sign_board/prop_sign_board.glb": {"tris": 5000, "collision": true},
	"res://Assets/Props/prop_sign_warning/prop_sign_warning.glb": {"tris": 5000, "collision": false},
	"res://Assets/Vegetation/veg_neem_tree/veg_neem_tree.glb": {"tris": 15000, "collision": true},
	"res://Assets/Vegetation/veg_babul_shrub/veg_babul_shrub.glb": {"tris": 15000, "collision": false},
	"res://Assets/Traffic/traffic_car_hatch/traffic_car_hatch.glb": {"tris": 25000, "collision": false, "paint": true},
	"res://Assets/Traffic/traffic_auto_rickshaw/traffic_auto_rickshaw.glb": {"tris": 25000, "collision": false, "paint": true},
	"res://Assets/Traffic/traffic_two_wheeler/traffic_two_wheeler.glb": {"tris": 25000, "collision": false, "paint": true},
	"res://Assets/Traffic/traffic_bus_state/traffic_bus_state.glb": {"tris": 25000, "collision": false, "paint": true},
	"res://Assets/Traffic/traffic_tractor_trolley/traffic_tractor_trolley.glb": {"tris": 25000, "collision": false, "paint": true},
	"res://Assets/Traffic/traffic_truck_tenwheel/traffic_truck_tenwheel.glb": {"tris": 25000, "collision": false, "paint": true},
	"res://Assets/Traffic/traffic_bicycle/traffic_bicycle.glb": {"tris": 25000, "collision": false, "paint": true},
}


func _tris(m: Mesh) -> int:
	var n: int = 0
	for i: int in m.get_surface_count():
		var arr: Array = m.surface_get_arrays(i)
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		n += idx.size() / 3 if idx.size() > 0 else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return n


func test_every_kit_asset_imports_within_budget() -> void:
	for path: String in KIT:
		var spec: Dictionary = KIT[path]
		var ps: PackedScene = load(path) as PackedScene
		assert_not_null(ps, "%s imported" % path)
		if ps == null:
			continue
		var root: Node = ps.instantiate()
		var meshes: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
		assert_gt(meshes.size(), 0, "%s has a visual mesh" % path)
		var tris: int = 0
		var paint: bool = false
		for n: Node in meshes:
			var m: Mesh = (n as MeshInstance3D).mesh
			tris += _tris(m)
			assert_true(m.get_surface_count() <= 2, "%s: <= 2 surfaces (draw calls)" % path)
			for i: int in m.get_surface_count():
				var mat: Material = m.surface_get_material(i)
				if mat != null and String(mat.resource_name).contains("paint_body"):
					paint = true
		assert_lt(tris, int(spec["tris"]), "%s tris %d" % [path, tris])
		var shapes: int = root.find_children("*", "CollisionShape3D", true, false).size()
		if bool(spec["collision"]):
			assert_gt(shapes, 0, "%s has collision" % path)
		if spec.get("paint", false):
			assert_true(paint, "%s exposes M_paint_body for tinting" % path)
		root.free()


func test_traffic_meshes_are_tinted_per_instance() -> void:
	var root: Node = (load("res://Assets/Traffic/traffic_car_hatch/traffic_car_hatch.glb") as PackedScene).instantiate()
	var src: Mesh = (root.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	root.free()
	var m: Mesh = TrafficSystem._tinted_mesh(src)
	var tinted: int = 0
	for i: int in m.get_surface_count():
		var mat: StandardMaterial3D = m.surface_get_material(i) as StandardMaterial3D
		if mat != null and mat.vertex_color_use_as_albedo:
			tinted += 1
	assert_eq(tinted, 1, "exactly the body paint surface takes the instance colour")


# ------------------------------------------------------------ real-world scale

static func _xf_to(n: Node, root: Node) -> Transform3D:
	var xf: Transform3D = Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != root:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


static func visual_aabb(path: String) -> AABB:
	var root: Node = (load(path) as PackedScene).instantiate()
	var out: AABB = AABB()
	var first: bool = true
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = _xf_to(n, root) * (n as MeshInstance3D).mesh.get_aabb()
		out = b if first else out.merge(b)
		first = false
	root.free()
	return out


## Box colliders of a GLB as [AABB] in the scene root frame.
static func collider_boxes(path: String) -> Array[AABB]:
	var root: Node = (load(path) as PackedScene).instantiate()
	var out: Array[AABB] = []
	for n: Node in root.find_children("*", "CollisionShape3D", true, false):
		var cs: CollisionShape3D = n as CollisionShape3D
		var xf: Transform3D = _xf_to(cs, root)
		if cs.shape is BoxShape3D:
			var sz: Vector3 = (cs.shape as BoxShape3D).size
			out.append(xf * AABB(-sz * 0.5, sz))
		elif cs.shape is ConvexPolygonShape3D:
			var pts: PackedVector3Array = (cs.shape as ConvexPolygonShape3D).points
			var a: AABB = AABB(xf * pts[0], Vector3.ZERO)
			for q: Vector3 in pts:
				a = a.expand(xf * q)
			out.append(a)
	root.free()
	return out


func test_every_kit_asset_is_at_real_world_scale() -> void:
	for id: StringName in KitDims.GLB:
		var size: Vector3 = visual_aabb(KitDims.GLB[id]).size
		assert_true(KitDims.matches(id, size), "%s visual size %s vs real %s (±%d %%; %s)" % [
			id, size, KitDims.dims(id), int(KitDims.TOLERANCE * 100.0), KitDims.ASSETS[id]["src"]])
		assert_gt(visual_aabb(KitDims.GLB[id]).position.y, -0.05, "%s sits on the ground (y >= 0)" % id)


func test_every_traffic_class_uses_real_dimensions() -> void:
	for cls: int in TrafficMacro.CLASSES.size():
		var a: TrafficAgent = TrafficAgent.new()
		a.cls = cls
		var real: Vector3 = KitDims.traffic_dims(cls)
		assert_eq(a.length(), real.z, "class %d agent length" % cls)
		assert_eq(a.width(), real.x, "class %d agent width" % cls)
		var box: Vector3 = TrafficSystem.body_box_size(cls)
		assert_almost_eq(box.x, real.x, 0.001, "class %d physics box width" % cls)
		assert_almost_eq(box.z, real.z, 0.001, "class %d physics box length" % cls)
		assert_almost_eq(box.y + 0.1, real.y, 0.001, "class %d physics box height" % cls)
		var mesh_id: StringName = TrafficSystem.CLASS_MESH[cls]
		assert_eq(mesh_id, KitDims.TRAFFIC_CLASS[cls], "class %d draws its own real-scale mesh" % cls)
		assert_true(KitDims.matches(mesh_id, visual_aabb(KitDims.GLB[mesh_id]).size), "class %d mesh matches" % cls)
	# Legal envelope (CMVR rule 93) holds for every motor vehicle class.
	for cls: int in TrafficMacro.CLASSES.size():
		assert_true(KitDims.traffic_dims(cls).x <= KitDims.LEGAL_WIDTH_M, "class %d within 2.6 m" % cls)
		assert_true(KitDims.traffic_dims(cls).y <= KitDims.LEGAL_HEIGHT_M, "class %d within 3.8 m" % cls)


func test_building_colliders_match_the_visual_mesh() -> void:
	for id: StringName in KitDims.BUILDING_COLLIDERS:
		var vis: AABB = visual_aabb(KitDims.GLB[id])
		var cols: Array = KitDims.BUILDING_COLLIDERS[id]
		var main: Array = cols[0]
		var u: AABB = AABB((main[0] as Vector3) - (main[1] as Vector3) * 0.5, main[1])
		for e: Array in cols:
			u = u.merge(AABB((e[0] as Vector3) - (e[1] as Vector3) * 0.5, e[1]))
		# Collision footprint covers the visible footprint (no ghost walls a
		# truck could drive through) and never pokes out of it by > 10 cm.
		assert_almost_eq(u.size.x, vis.size.x, 0.1, "%s collider width" % id)
		assert_almost_eq(u.size.z, vis.size.z, 0.1, "%s collider depth" % id)
		assert_almost_eq(u.position.x, vis.position.x, 0.1, "%s collider x" % id)
		assert_almost_eq(u.position.z, vis.position.z, 0.1, "%s collider z" % id)
		# Main mass reaches the parapet (the water tank on the roof may stand higher).
		assert_gt((main[0] as Vector3).y + (main[1] as Vector3).y * 0.5, vis.size.y - 0.5, "%s main collider height" % id)


func test_fuel_forecourt_clearances() -> void:
	var boxes: Array[AABB] = collider_boxes(KitDims.GLB[&"fuel_canopy"])
	assert_gt(boxes.size(), 4, "columns, islands and canopy slab collide")
	var slab_bottom: float = INF
	var inner_gap: float = INF
	for b: AABB in boxes:
		if b.size.x > 10.0:
			slab_bottom = minf(slab_bottom, b.position.y)
		elif b.position.x > 0.0:
			inner_gap = minf(inner_gap, b.position.x * 2.0)  # symmetric about x = 0
	assert_gt(slab_bottom, KitDims.LEGAL_HEIGHT_M + 1.0, "canopy clears a 3.8 m truck by > 1 m (%.2f m)" % slab_bottom)
	assert_gt(inner_gap, KitDims.LEGAL_WIDTH_M + 2.0, "forecourt lane between islands fits a 2.6 m truck (%.2f m)" % inner_gap)


func test_toll_islands_never_block_a_lane() -> void:
	var f: FileAccess = FileAccess.open("res://Data/World/road_classes.json", FileAccess.READ)
	var classes: Dictionary = (JSON.parse_string(f.get_as_text()) as Dictionary)["classes"]
	var half_island: float = KitDims.TOLL_ISLAND_W * 0.5
	var half_truck: float = KitDims.LEGAL_WIDTH_M * 0.5 + 0.25  # legal truck + 0.25 m each side
	for cls: String in classes:
		var rc: Dictionary = classes[cls]
		var lanes: int = int(rc["lanes_per_dir"])
		var lane_w: float = float(rc["lane_w"])
		var median: float = float(rc["median_w"])
		var half_width: float = median * 0.5 + lanes * lane_w + float(rc["shoulder_w"])
		var islands: PackedFloat32Array = WorldTile.toll_island_offsets(half_width, median)
		for sgn: float in [-1.0, 1.0]:
			for lane: int in lanes:
				var c: float = sgn * (median * 0.5 + (float(lane) + 0.5) * lane_w)
				for o: float in islands:
					var gap: float = absf(c - o) - half_island - half_truck
					assert_true(gap >= 0.0, "%s lane %d (centre %.2f m): island at %.2f m leaves %.2f m" % [cls, lane, c, o, gap])
		# Each side keeps at least one IRC toll lane of clear width (village
		# roads carry no toll plazas).
		if cls == "village":
			continue
		var clear: float = islands[1] - half_island - (half_island if median >= KitDims.TOLL_ISLAND_W else 0.0)
		assert_gt(clear, KitDims.TOLL_LANE_MIN_CLEAR_M, "%s clear toll width %.2f m" % [cls, clear])
