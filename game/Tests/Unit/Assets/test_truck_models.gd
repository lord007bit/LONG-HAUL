extends GutTest
## Stage 6 D1: every catalog truck has a production model (built by
## tools/blender/truck_models.py from trucks.json) that agrees with the spec
## the physics uses, carries glazing and a cab interior, and leaves the
## driver's view out of the windscreen clear.


func _all(n: Node, out: Array[Node]) -> Array[Node]:
	out.append(n)
	for c: Node in n.get_children():
		_all(c, out)
	return out


func _xform(n: Node) -> Transform3D:
	var x: Transform3D = Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur is Node3D:
		x = (cur as Node3D).transform * x
		cur = cur.get_parent()
	return x


func _mesh(root: Node, suffix: String) -> MeshInstance3D:
	for n: Node in _all(root, []):
		if n is MeshInstance3D and String(n.name).ends_with(suffix):
			return n
	return null


func _box(mi: MeshInstance3D) -> AABB:
	return _xform(mi) * mi.mesh.get_aabb()


func _model(id: StringName) -> Node:
	var path: String = TruckVisual.glb_path(id)
	assert_true(ResourceLoader.exists(path), "%s has a model" % id)
	if not ResourceLoader.exists(path):
		return null
	return (load(path) as PackedScene).instantiate()


func test_every_truck_matches_its_catalog_spec() -> void:
	var cat: TruckCatalog = TruckCatalog.shared()
	var ids: Array[StringName] = cat.ids()
	assert_eq(ids.size(), 11, "the whole roster")
	for id: StringName in ids:
		var t: Node = _model(id)
		if t == null:
			continue
		var s: TruckSpec = cat.spec(id, 0.0)
		var all: AABB = AABB()
		var first: bool = true
		for n: Node in _all(t, []):
			if n is MeshInstance3D:
				var b: AABB = _box(n)
				all = b if first else all.merge(b)
				first = false
		var front_z: float = s.wheelbase_m * 0.5 + s.front_overhang_m
		assert_almost_eq(all.size.z, s.length_m, 0.05, "%s overall length" % id)
		assert_almost_eq(all.end.z, front_z, 0.03, "%s front overhang from mid-wheelbase" % id)
		assert_almost_eq(all.position.y, 0.0, 0.01, "%s origin at ground level" % id)
		assert_almost_eq(all.size.y, s.cab_height_m, 0.05, "%s cab roof height" % id)
		var cab: AABB = _box(_mesh(t, "_cab"))
		assert_almost_eq(cab.size.x, s.width_m, 0.03, "%s cab width" % id)
		assert_lte(cab.size.x, 2.6, "%s CMVR width" % id)
		assert_lt(all.size.x, s.width_m + 0.75, "%s mirrors stay close" % id)
		# Wheels: on the axle lines, at the tyre radius, on the catalog track.
		var wheels: AABB = _box(_mesh(t, "_wheel_set"))
		var az: PackedFloat32Array = s.axle_z()
		assert_almost_eq(wheels.end.z, az[0] + s.wheel_radius_m, 0.02, "%s front axle line" % id)
		assert_almost_eq(wheels.position.z, az[az.size() - 1] - s.wheel_radius_m, 0.02, "%s rear axle line" % id)
		assert_almost_eq(wheels.size.y, s.wheel_radius_m * 2.0, 0.02, "%s tyre radius" % id)
		var track: float = 0.0
		for a: TruckSpec.AxleSpec in s.axles:
			track = maxf(track, a.track_m + (s.tyre_width_m * 2.0 + 0.04 if a.dual else s.tyre_width_m))
		assert_almost_eq(wheels.size.x, track, 0.12, "%s track and hubs" % id)
		for part: String in ["_glass", "_trim", "_interior"]:
			assert_not_null(_mesh(t, part), "%s has %s" % [id, part])
		assert_eq(_mesh(t, "_deck") != null, not s.is_tractor(), "%s deck only on rigids" % id)
		t.free()


## TruckVisual uses the model: paint on the cab, see-through glass, the model
## interior instead of the greybox seat/dashboard, and a cab eye inside the cab
## with a clear view over the dashboard and under the roof header.
func test_visual_uses_the_model_and_the_cab_view_is_clear() -> void:
	var cat: TruckCatalog = TruckCatalog.shared()
	for id: StringName in cat.ids():
		var s: TruckSpec = cat.spec(id, 0.0)
		var v: TruckVisual = TruckVisual.build(s, Color("2a6f97"))
		add_child(v)
		assert_true(v.has_model_interior, "%s uses the model interior" % id)
		assert_null(v.get_node_or_null(^"Dashboard"), "%s has no greybox dashboard" % id)
		assert_null(v.get_node_or_null(^"FuelTank"), "%s takes the model's fuel tank" % id)
		var cab: MeshInstance3D = _mesh(v, "_cab")
		var glass: MeshInstance3D = _mesh(v, "_glass")
		assert_eq((cab.material_override as StandardMaterial3D).albedo_color, Color("2a6f97"), "%s paint" % id)
		assert_eq((glass.material_override as StandardMaterial3D).transparency, BaseMaterial3D.TRANSPARENCY_ALPHA, "%s glass" % id)
		var to_v: Transform3D = _xform(v).affine_inverse()
		var cab_box: AABB = to_v * _box(cab)
		assert_true(cab_box.grow(-0.05).has_point(v.cab_eye), "%s eye inside the cab" % id)
		# Interior geometry ahead of the eye stays well below the sight line
		# (the column hub behind the steering wheel is the wheel's own height).
		var inner: MeshInstance3D = _mesh(v, "_interior")
		var xf: Transform3D = to_v * _xform(inner)
		var hub: Vector3 = v.steering_wheel.position
		var highest: float = -INF
		for p: Vector3 in inner.mesh.get_faces():
			var q: Vector3 = xf * p
			if q.distance_to(hub) < 0.3:
				continue
			if q.z > v.cab_eye.z + 0.25 and absf(q.x - v.cab_eye.x) < 0.6 and q.y < v.cab_eye.y + 0.2:
				highest = maxf(highest, q.y)
		assert_lt(highest, v.cab_eye.y - 0.25, "%s dashboard below the sight line" % id)
		# The steering wheel sits behind the cab's front face.
		assert_lt(v.steering_wheel.position.z, cab_box.end.z - 0.1, "%s steering wheel inside the cab" % id)
		v.free()
