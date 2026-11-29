extends GutTest
## Asset pipeline probe (asset-repository-plan §5.3.2): the GLB produced by
## tools/blender/export_glb.py --probe (bpy 5.3) is imported by Godot 4.7.2,
## and each name hint yields the node types the convention relies on.

const PROBE: String = "res://Assets/Probes/milestone/prop_milestone.glb"
var _root: Node


func before_all() -> void:
	var ps: PackedScene = load(PROBE) as PackedScene
	assert_not_null(ps, "probe imported")
	if ps != null:
		_root = ps.instantiate()


func after_all() -> void:
	if _root != null:
		_root.free()


func _all(n: Node, out: Array[Node]) -> Array[Node]:
	out.append(n)
	for c: Node in n.get_children():
		_all(c, out)
	return out


func _find(name_prefix: String) -> Node:
	for n: Node in _all(_root, []):
		if String(n.name).begins_with(name_prefix):
			return n
	return null


func _shapes_under(n: Node) -> Array[Shape3D]:
	var out: Array[Shape3D] = []
	for c: Node in _all(n, []):
		if c is CollisionShape3D:
			out.append((c as CollisionShape3D).shape)
	return out


func test_tree_dump_for_reference() -> void:
	var lines: PackedStringArray = PackedStringArray()
	for n: Node in _all(_root, []):
		lines.append("%s : %s" % [_root.get_path_to(n), n.get_class()])
	gut.p("imported probe tree:\n" + "\n".join(lines))
	assert_gt(lines.size(), 1)


func test_col_gives_visual_plus_trimesh_static_body() -> void:
	var body: Node = _find("prop_milestone_body")
	assert_true(body is MeshInstance3D, "visual kept")
	var shapes: Array[Shape3D] = _shapes_under(body)
	assert_eq(shapes.size(), 1)
	assert_true(shapes[0] is ConcavePolygonShape3D, "-col → trimesh")
	assert_true(_find("prop_milestone_body").get_child(0) is StaticBody3D)


func test_convcol_gives_convex_shape() -> void:
	var cap: Node = _find("prop_milestone_cap")
	assert_true(cap is MeshInstance3D)
	var shapes: Array[Shape3D] = _shapes_under(cap)
	assert_eq(shapes.size(), 1)
	assert_true(shapes[0] is ConvexPolygonShape3D, "-convcol → convex")


func test_colonly_has_no_visual() -> void:
	var base: Node = _find("prop_milestone_base")
	assert_not_null(base)
	assert_true(base is StaticBody3D, "-colonly → StaticBody3D without mesh")
	for n: Node in _all(base, []):
		assert_false(n is MeshInstance3D)
	assert_true(_shapes_under(base)[0] is ConcavePolygonShape3D)


func test_navmesh_hint() -> void:
	var nav: Node = _find("prop_milestone_apron")
	assert_true(nav is NavigationRegion3D, "-navmesh → NavigationRegion3D")


func test_noimp_excluded() -> void:
	assert_null(_find("prop_milestone_helper"))


func test_materials_survive() -> void:
	var body: MeshInstance3D = _find("prop_milestone_body") as MeshInstance3D
	var mat: Material = body.mesh.surface_get_material(0)
	assert_not_null(mat)
	assert_eq(mat.resource_name, "M_stone_white")


# --- Stage 1 sample assets --------------------------------------------------

func _load(path: String) -> Node:
	var ps: PackedScene = load(path) as PackedScene
	assert_not_null(ps, path)
	return ps.instantiate() if ps != null else null


func _first(root: Node, prefix: String) -> Node:
	for n: Node in _all(root, []):
		if String(n.name).begins_with(prefix):
			return n
	return null


## Blender -Y front → glTF/Godot +Z front (the exporter's +Y-up conversion):
## the cab sits forward of the deck, matching TruckBody's +Z forward.
func test_truck_greybox_axes_and_hull() -> void:
	var t: Node = _load("res://Assets/Trucks/truck_lp1109/truck_lp1109.glb")
	if t == null:
		return
	var cab: Node3D = _first(t, "truck_lp1109_cab") as Node3D
	var deck: Node3D = _first(t, "truck_lp1109_deck") as Node3D
	assert_gt(cab.position.z, deck.position.z, "cab is at +Z (front)")
	assert_gt(cab.position.y, 1.0, "+Y up")
	var hull: Node = _first(t, "truck_lp1109_hull")
	assert_true(hull is StaticBody3D, "-convcolonly → StaticBody3D")
	assert_true(_shapes_under(hull)[0] is ConvexPolygonShape3D)
	var wheels: int = 0
	for n: Node in _all(t, []):
		if String(n.name).begins_with("truck_lp1109_wheel_"):
			wheels += 1
			assert_true(n is MeshInstance3D)
	assert_eq(wheels, 4)
	t.free()


## The LP1109 greybox is built at brochure scale (Tata LPT 1109, 4200 wb) and
## agrees with the catalog spec the physics uses: turning-clearance and
## collision tests depend on it (Stage 2 decision: real-world scale).
func test_truck_greybox_real_world_scale_matches_catalog() -> void:
	var t: Node = _load("res://Assets/Trucks/truck_lp1109/truck_lp1109.glb")
	if t == null:
		return
	var s: TruckSpec = TruckCatalog.shared().spec(&"lp1109", 0.0)
	var box: AABB = AABB()
	var first: bool = true
	for n: Node in _all(t, []):
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi == null:
			continue
		var b: AABB = _global_xform(mi) * mi.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	assert_almost_eq(box.size.z, s.length_m, 0.05, "overall length %.3f m" % box.size.z)
	assert_almost_eq(box.size.x, s.width_m, 0.03, "overall width %.3f m" % box.size.x)
	assert_almost_eq(box.size.y, s.cab_height_m, 0.05, "cab roof height %.3f m (body adds the rest)" % box.size.y)
	assert_almost_eq(box.position.y, 0.0, 0.01, "origin at ground level")
	assert_almost_eq(box.end.z, s.wheelbase_m * 0.5 + s.front_overhang_m, 0.03, "front overhang from mid-wheelbase")
	assert_lte(box.size.x, 2.6, "CMVR width")
	for pair: Array in [["truck_lp1109_wheel_fl", s.wheelbase_m * 0.5, s.axles[0].track_m], ["truck_lp1109_wheel_rl", -s.wheelbase_m * 0.5, s.axles[1].track_m]]:
		var w: Node3D = _first(t, String(pair[0])) as Node3D
		var p: Vector3 = _global_xform(w).origin
		assert_almost_eq(p.z, float(pair[1]), 0.02, "%s on its axle line" % pair[0])
		assert_almost_eq(p.y, s.wheel_radius_m, 0.02, "%s centre at wheel radius" % pair[0])
		assert_almost_eq(absf(p.x) * 2.0, float(pair[2]), 0.02, "%s track" % pair[0])
	t.free()


func _global_xform(n: Node) -> Transform3D:
	var x: Transform3D = Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur is Node3D:
		x = (cur as Node3D).transform * x
		cur = cur.get_parent()
	return x


## Blender custom properties arrive as node metadata "extras"
## (gltf_document.cpp merge_meta_from). Record which node receives it when
## the -col hint splits the node, because TruckBody reads the surface from the
## collider it hits.
func test_road_kit_collision_and_extras() -> void:
	var r: Node = _load("res://Assets/Roads/road_nh2lane_straight20/road_nh2lane_straight20.glb")
	if r == null:
		return
	var deck: Node = _first(r, "road_nh2lane_straight20_deck")
	assert_true(deck is MeshInstance3D)
	var body: StaticBody3D = deck.get_child(0) as StaticBody3D
	assert_not_null(body, "-col adds a StaticBody3D child")
	assert_true(_shapes_under(body)[0] is ConcavePolygonShape3D)
	assert_true(deck.has_meta(&"extras"), "extras on the visual node")
	assert_eq(String((deck.get_meta(&"extras") as Dictionary).get("surface", "")), "asphalt_dry")
	gut.p("extras on StaticBody3D collider: %s" % body.has_meta(&"extras"))
	assert_eq(SurfaceTags.surface_of(body), &"asphalt_dry", "SurfaceTags resolves the surface from the collider")
	r.free()
