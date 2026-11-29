extends GutTest
## Stage 2 asset kit import tests: every Blender-built GLB imports, stays
## within its category budget (tris, <= 2 surfaces), has the collision its
## category needs, and traffic bodies expose the M_paint_body surface that
## TrafficSystem tints per instance.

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
