extends GutTest
## Stage 6 D1 / Stage 8 C: every catalog truck has a production model (built
## by tools/blender/truck_models.py from trucks.json) that agrees with the spec
## the physics uses, carries glazing and a cab interior (its own file), and
## leaves the driver's view out of the windscreen clear; TruckVisual shows the
## look (decal set, accessories, AC), builds the wheels from the model's tyre
## templates and assembles the load bodies from their modules.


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


## Some surface of `mi` is painted `c` (TruckMaterials.paint).
func _painted(mi: MeshInstance3D, c: Color) -> bool:
	for i: int in mi.mesh.get_surface_count():
		var m: StandardMaterial3D = mi.get_active_material(i) as StandardMaterial3D
		if m != null and m.albedo_color == c:
			return true
	return false


func _see_through(mi: MeshInstance3D) -> bool:
	for i: int in mi.mesh.get_surface_count():
		var m: BaseMaterial3D = mi.get_active_material(i) as BaseMaterial3D
		if m != null and m.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
			return true
	return false


## Optional parts (decal sets, accessories) and the tyre templates at the
## origin are not part of the stock silhouette.
func _optional(n: Node) -> bool:
	var nm: String = String(n.name)
	return nm.contains("_decal_") or nm.contains("_acc_") or nm.ends_with("_tyre_single") or nm.ends_with("_tyre_dual")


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
			if n is MeshInstance3D and not _optional(n):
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
		for part: String in ["_glass", "_trim", "_bumper", "_decal_base", "_tyre_single", "_acc_chrome_bumper"]:
			assert_not_null(_mesh(t, part), "%s has %s" % [id, part])
		# Every decal set on a tractor; rigid trucks paint the rear slogans on
		# the body's tailgate, so their cabs carry the art sets.
		for item: Dictionary in cat.cosmetics().get("decals", []):
			var did: String = String(item["id"])
			if did != "none" and (s.is_tractor() or did.begins_with("art_")):
				assert_not_null(_mesh(t, "_decal_" + did), "%s has the %s decal set" % [id, did])
		var ipath: String = TruckVisual.interior_glb_path(id)
		assert_true(ResourceLoader.exists(ipath), "%s has an interior model" % id)
		var inner: Node = (load(ipath) as PackedScene).instantiate()
		for part: String in ["_interior", "_interior_paint", "_steering", "_dash_fan", "_ac_unit", "_acc_tassels"]:
			assert_not_null(_mesh(inner, part), "%s interior has %s" % [id, part])
		inner.free()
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
		assert_true(v.has_model and v.has_model_interior, "%s uses the model and its interior" % id)
		assert_null(v.get_node_or_null(^"Dashboard"), "%s has no greybox dashboard" % id)
		assert_null(v.get_node_or_null(^"FuelTank"), "%s takes the model's fuel tank" % id)
		var cab: MeshInstance3D = _mesh(v, "_cab")
		var glass: MeshInstance3D = _mesh(v, "_glass")
		assert_true(_painted(cab, Color("2a6f97")), "%s paint" % id)
		assert_true(_see_through(glass), "%s glass" % id)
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
			# (The A-pillar grab handle and door trim within 0.2 m of the side walls are
			# beside the windscreen, not in it.)
			if q.z > v.cab_eye.z + 0.25 and absf(q.x - v.cab_eye.x) < 0.6 and absf(q.x) < s.width_m * 0.5 - 0.2 and q.y < v.cab_eye.y + 0.2:
				highest = maxf(highest, q.y)
		assert_lt(highest, v.cab_eye.y - 0.25, "%s dashboard below the sight line" % id)
		# The steering wheel sits behind the cab's front face.
		assert_lt(v.steering_wheel.position.z, cab_box.end.z - 0.1, "%s steering wheel inside the cab" % id)
		v.free()


## The look picks the parts: one decal set (plus the base markings), the
## owned accessories (the chrome bumper replaces the stock one) and the AC
## unit or the dash fan inside.
func test_look_shows_its_decal_accessories_and_ac() -> void:
	var s: TruckSpec = TruckCatalog.shared().spec(&"lp1109", 0.0)
	var look: TruckLook = TruckLook.new()
	look.decal = &"art_maharashtrian"
	look.accessories = [&"chrome_bumper", &"tassels"]
	look.ac = true
	var v: TruckVisual = TruckVisual.build(s, Color("2a6f97"), look)
	add_child(v)
	assert_not_null(_mesh(v, "_decal_base"), "base markings")
	assert_not_null(_mesh(v, "_decal_art_maharashtrian"), "the chosen set")
	assert_null(_mesh(v, "_decal_peacock"), "no other set")
	assert_not_null(_mesh(v, "_acc_chrome_bumper"), "owned accessory")
	assert_null(_mesh(v, "_acc_roof_lights"), "accessory not owned")
	assert_null(_mesh(v, "lp1109_bumper"), "chrome bumper replaces the stock one")
	assert_not_null(_mesh(v, "_ac_unit"), "AC cab")
	assert_null(_mesh(v, "_dash_fan"), "no dash fan with AC")
	assert_not_null(_mesh(v, "_acc_tassels"), "tassels inside")
	var body: Node = v.get_node_or_null(^"Body")
	assert_not_null(body, "the fitted body is the model")
	assert_not_null(_mesh(body, "_decal_art_maharashtrian"), "the body carries the set too")
	v.free()
	var stock: TruckVisual = TruckVisual.build(s, Color("2a6f97"))
	add_child(stock)
	assert_null(_mesh(stock, "_decal_art_maharashtrian"), "stock look: no art")
	assert_not_null(_mesh(stock, "lp1109_bumper"), "stock bumper")
	assert_not_null(_mesh(stock, "_dash_fan"), "no AC: dash fan")
	assert_null(_mesh(stock, "_ac_unit"), "no AC unit")
	stock.free()


## AC follows the model year (CMVR: from ac_from_year).
func test_look_ac_follows_the_model_year() -> void:
	var cat: TruckCatalog = TruckCatalog.shared()
	var ft: FleetTruck = FleetTruck.new()
	ft.model = &"lp1109"
	var s: TruckSpec = ft.build_spec(cat)
	ft.model_year = s.ac_from_year - 1
	assert_false(TruckLook.from_fleet(ft, s).ac, "older than the AC rule")
	ft.model_year = s.ac_from_year
	ft.decal = &"peacock"
	var look: TruckLook = TruckLook.from_fleet(ft, s)
	assert_true(look.ac, "from the AC year")
	assert_eq(look.decal, &"peacock", "decal from the fleet truck")


## Wheels come from the model's tyre templates, one node per wheel at the
## tyre radius; traffic liveries leave the interior out.
func test_wheels_use_the_tyre_templates() -> void:
	for id: StringName in [&"chhota_sathi", &"signa_3523", &"vh4038"]:
		var s: TruckSpec = TruckCatalog.shared().spec(id, 0.0)
		var v: TruckVisual = TruckVisual.build(s, Color("2a6f97"), null, false)
		add_child(v)
		assert_false(v.has_model_interior, "%s: no interior when not asked" % id)
		assert_null(_mesh(v, "_wheel_set"), "%s: static wheel set dropped" % id)
		assert_eq(v.wheel_nodes.size(), s.axles.size() * 2, "%s: a node per wheel" % id)
		for p: Node3D in v.wheel_nodes:
			var tyre: MeshInstance3D = p.get_node(^"Tyre") as MeshInstance3D
			assert_not_null(tyre, "%s: tyre from the template" % id)
			var b: AABB = tyre.transform * tyre.mesh.get_aabb()
			assert_almost_eq(b.size.y * 0.5, s.wheel_radius_m, 0.01, "%s: tyre radius" % id)
			assert_almost_eq(b.get_center().y, 0.0, 0.01, "%s: hub on the pivot" % id)
		v.free()


## Bodies are assembled from their modules to the spec's body length, on the
## deck, as wide as the truck; trailers get the frame, legs and their body.
func test_bodies_assemble_to_the_spec() -> void:
	var cat: TruckCatalog = TruckCatalog.shared()
	for id: StringName in cat.ids():
		var s: TruckSpec = cat.spec(id, 0.0)
		if s.is_tractor():
			continue
		for body_id: StringName in s.bodies:
			var ft: FleetTruck = FleetTruck.new()
			ft.model = id
			ft.body_id = body_id
			var bs: TruckSpec = ft.build_spec(cat)
			var v: TruckVisual = TruckVisual.build(bs, Color("2a6f97"), null, false)
			add_child(v)
			var body: Node3D = v.get_node_or_null(^"Body") as Node3D
			assert_not_null(body, "%s/%s body model" % [id, body_id])
			if body == null:
				v.free()
				continue
			var all: AABB = AABB()
			var first: bool = true
			var to_v: Transform3D = _xform(v).affine_inverse()
			for n: Node in _all(body, []):
				if n is MeshInstance3D and not String(n.name).contains("_decal_"):
					var b: AABB = to_v * _box(n)
					all = b if first else all.merge(b)
					first = false
			var front_z: float = bs.wheelbase_m * 0.5 + bs.front_overhang_m - bs.cab_length_m - 0.1
			assert_almost_eq(all.position.z, front_z - bs.body_length_m, 0.3, "%s/%s body rear end" % [id, body_id])
			assert_lt(all.size.x, bs.width_m + 0.25, "%s/%s body width" % [id, body_id])
			# Anything reaching forward over the cab (reefer unit, tipper cab
			# protector) clears the roof.
			var roof: float = -WheelRig.ORIGIN_HEIGHT + bs.cab_height_m
			var lowest_over_cab: float = INF
			for n: Node in _all(body, []):
				if n is MeshInstance3D and not String(n.name).contains("_decal_"):
					var xf: Transform3D = to_v * _xform(n)
					for p: Vector3 in (n as MeshInstance3D).mesh.get_faces():
						var q: Vector3 = xf * p
						if q.z > front_z + 0.15:
							lowest_over_cab = minf(lowest_over_cab, q.y)
			if lowest_over_cab < INF:
				assert_gt(lowest_over_cab, roof - 0.05, "%s/%s parts over the cab clear the roof" % [id, body_id])
			v.free()
	for tid: StringName in cat.trailer_ids():
		var t: TrailerSpec = TrailerSpec.from_dict(cat.trailer(tid), 0.0)
		var tv: TruckVisual = TruckVisual.build_trailer(t)
		add_child(tv)
		assert_not_null(tv.get_node_or_null(^"Frame"), "%s frame" % tid)
		assert_not_null(tv.get_node_or_null(^"Legs"), "%s landing legs" % tid)
		if TruckVisual.trailer_body_id(t) != &"":
			assert_not_null(tv.get_node_or_null(^"Body"), "%s body model" % tid)
		for p: Node3D in tv.wheel_nodes:
			assert_not_null(p.get_node_or_null(^"Tyre"), "%s tyres from the template" % tid)
		tv.free()


## The shared sheets are bound by material name (no images in the GLBs).
func test_shared_sheets_are_bound() -> void:
	var atlas: ORMMaterial3D = TruckMaterials.sheet(&"M_truck_atlas") as ORMMaterial3D
	assert_not_null(atlas.albedo_texture, "atlas albedo")
	assert_not_null(atlas.normal_texture, "atlas normal map")
	assert_not_null(atlas.orm_texture, "atlas ORM")
	var decals: BaseMaterial3D = TruckMaterials.sheet(&"M_truck_decals")
	assert_eq(decals.transparency, BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR, "decals cut out")
	assert_not_null(TruckMaterials.sheet(&"M_truck_cabin").albedo_texture, "cabin albedo")
	assert_null(TruckMaterials.sheet(&"M_other"), "unknown names untouched")
