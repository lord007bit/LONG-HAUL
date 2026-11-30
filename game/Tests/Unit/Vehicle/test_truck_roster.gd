extends GutTest
## Roster data (vehicles-physics §2, Data/Vehicles/*.json): CMVR limits,
## catalog validation, per-truck derived specs and published references.

const ROSTER: Array[StringName] = [&"chhota_sathi", &"narmada_pro35", &"lp1109", &"lp1613", &"ecostar_1918",
	&"pro_2819", &"hauler_2825", &"signa_3523", &"captain_4423", &"vh4038", &"ultra_5530"]


func _cat() -> TruckCatalog:
	return TruckCatalog.shared()


func test_catalog_loads_without_errors_and_validates() -> void:
	assert_eq(_cat().errors.size(), 0, "load errors: %s" % [_cat().errors])
	var problems: PackedStringArray = _cat().validate()
	assert_eq(problems.size(), 0, "validate(): %s" % [problems])


func test_roster_is_the_eleven_trucks_of_section_2() -> void:
	assert_eq(_cat().ids(), ROSTER)


func test_every_truck_spec_is_physically_sane() -> void:
	for id: StringName in ROSTER:
		var s: TruckSpec = _cat().spec(id, 0.0)
		assert_not_null(s, String(id))
		assert_gt(s.kerb_mass_kg, 500.0, String(id))
		assert_gt(s.max_payload_kg(), 500.0, "%s payload" % id)
		assert_gt(s.axles.size(), 1, String(id))
		assert_lte(s.width_m, TruckCatalog.CMVR_MAX_WIDTH_M + 1e-6, "%s width" % id)
		assert_lte(s.height_m, TruckCatalog.CMVR_MAX_HEIGHT_M + 1e-6, "%s height" % id)
		if not s.is_tractor():
			assert_lte(s.length_m, TruckCatalog.CMVR_MAX_RIGID_LENGTH_M + 1e-6, "%s length" % id)
		var driven: int = 0
		var steered: int = 0
		for i: int in s.axles.size():
			driven += 1 if s.is_driven_axle(i) else 0
			steered += 1 if s.is_steered_axle(i) else 0
		assert_gt(driven, 0, "%s has a driven axle" % id)
		assert_gt(steered, 0, "%s has a steered axle" % id)
		assert_gt(s.turning_circle_m, 6.0, "%s turning circle" % id)
		assert_lt(s.turning_circle_m, 27.0, "%s turning circle" % id)
		# Power-to-weight at GVW/GCW: every truck can climb 6 % loaded.
		var p_kw: float = 0.0
		for k: int in s.engine.rpm_points.size():
			p_kw = maxf(p_kw, s.engine.torque_points[k] * s.engine.rpm_points[k] * TAU / 60000.0)
		var gross: float = s.gcw_kg if s.is_tractor() and s.gcw_kg > 0.0 else s.gvw_kg
		assert_gt(p_kw / (gross / 1000.0), 3.0, "%s kW/t at gross" % id)


func test_full_load_axle_loads_within_cmvr() -> void:
	for id: StringName in ROSTER:
		var s: TruckSpec = _cat().spec(id, 0.0)
		s.payload_kg = s.max_payload_kg()
		var axles: Array = []
		var z: PackedFloat32Array = s.axle_z()
		for i: int in s.axles.size():
			axles.append({"offset": -z[i] + z[0], "steer": s.is_steered_axle(i), "dual": s.axles[i].dual,
				"gvw_kg": s.axle_load_kg(i)})
		var problems: PackedStringArray = TruckCatalog.axle_limit_problems(String(id), axles)
		# 1 % tolerance on the derived (moment-balanced) loads.
		var bad: PackedStringArray = PackedStringArray()
		for p: String in problems:
			var m: RegExMatch = RegEx.create_from_string("carries (\\d+) kg > (\\d+)").search(p)
			if m == null or float(m.get_string(1)) / float(m.get_string(2)) - 1.0 >= 0.01:
				bad.append(p)
		assert_eq(bad.size(), 0, "%s: %s" % [id, bad])


func test_published_reference_lp1109() -> void:
	# Tata LPT 1109 (4200 mm wb) brochure: L 7575, W 2270, H 2527 mm,
	# kerb 3990 kg, 16.6 m turning circle, 125 PS / 400 N·m class.
	var s: TruckSpec = _cat().spec(&"lp1109", 0.0, &"none")
	assert_almost_eq(s.length_m, 7.575, 0.001)
	assert_almost_eq(s.width_m, 2.27, 0.001)
	assert_almost_eq(s.wheelbase_m, 4.2, 0.001)
	assert_almost_eq(s.kerb_mass_kg, 3990.0, 0.5)
	assert_almost_eq(s.turning_circle_m, 16.6, 0.01)
	assert_almost_eq(s.wheel_radius_m, 0.49, 0.005, "8.25-20 tyre")


func test_tractors_carry_a_design_kingpin_load() -> void:
	for id: StringName in [&"vh4038", &"ultra_5530"]:
		var s: TruckSpec = _cat().spec(id, 0.0)
		assert_true(s.is_tractor(), String(id))
		assert_gt(s.design_kingpin_kg(), 8000.0)
		assert_gt(s.fifth_wheel_height_m, 1.0)
		s.payload_kg = s.design_kingpin_kg()
		for i: int in s.axles.size():
			var lim: float = TruckCatalog.CMVR_SINGLE_DUAL_TYRE_KG if s.axles[i].dual else TruckCatalog.CMVR_SINGLE_SINGLE_TYRE_KG
			assert_lte(s.axle_load_kg(i), lim * 1.01, "%s axle %d at design kingpin load" % [id, i])


func test_special_axles_and_features() -> void:
	var pro: TruckSpec = _cat().spec(&"pro_2819", 0.0)
	var lift: int = 0
	for a: TruckSpec.AxleSpec in pro.axles:
		lift += 1 if a.liftable else 0
	assert_eq(lift, 1, "pro_2819 6x2 has a lift tag axle")
	var signa: TruckSpec = _cat().spec(&"signa_3523", 0.0)
	var st: int = 0
	for i: int in signa.axles.size():
		st += 1 if signa.is_steered_axle(i) else 0
	assert_eq(st, 2, "signa 8x2 is twin steer")
	var hauler: TruckSpec = _cat().spec(&"hauler_2825", 0.0)
	assert_true(hauler.has_diff_lock, "tipper has a diff lock")
	var vh: TruckSpec = _cat().spec(&"vh4038", 0.0)
	assert_eq(vh.gearbox_type, &"amt")
	assert_ne(vh.retarder_type, &"none")
	assert_eq(_cat().spec(&"chhota_sathi", 0.0).brake_system, &"hydraulic")
	assert_eq(_cat().spec(&"lp1109", 0.0).brake_system, &"air")


func test_bodies_trailers_cargo_tables() -> void:
	assert_eq(_cat().body_ids().size(), 9)
	assert_eq(_cat().trailer_ids().size(), 9)
	assert_eq(_cat().cargo_ids().size(), 42, "38 + 4 story cargos (stage 6 B)")
	assert_false(_cat().cargo_classes().has(&"livestock"), "no livestock (stage-0 scope)")
	for id: StringName in ROSTER:
		var d: Dictionary = _cat().truck_data(id)
		for b: Variant in d.get("bodies", []):
			assert_false(_cat().body(StringName(b)).is_empty(), "%s body %s" % [id, b])


func test_economy_tables_match_the_brief() -> void:
	var f: Dictionary = _cat().finance()
	var st: Dictionary = f["starter"]
	assert_eq(StringName(st["model"]), &"lp1109")
	assert_eq(int(st["price_inr"]), 380000, "used truck at ₹3.8 lakh")
	assert_eq(int(st["cash_inr"]), 40000)
	assert_eq(int(st["loan_inr"]), 250000)
	for t: int in [1, 2, 3]:
		assert_false(_cat().workshop_tier(t).is_empty(), "workshop tier %d" % t)
	assert_gt(float(_cat().workshop_tier(1)["misdiagnosis"]), float(_cat().workshop_tier(3)["misdiagnosis"]),
		"low tiers misdiagnose more")
	assert_eq(_cat().upgrade_ids().size(), 22)
	assert_eq(_cat().components().size(), VehicleCondition.COMPONENTS.size())


func test_every_name_key_is_localized() -> void:
	var keys: Array[String] = []
	for id: StringName in ROSTER:
		var d: Dictionary = _cat().truck_data(id)
		keys.append_array([String(d["name_key"]), String(d["oem_key"]), String(d["role_key"])])
	for b: StringName in _cat().body_ids():
		keys.append(String(_cat().body(b)["name_key"]))
	for t: StringName in _cat().trailer_ids():
		keys.append(String(_cat().trailer(t)["name_key"]))
	for c: StringName in _cat().cargo_ids():
		keys.append(String(_cat().cargo(c)["name_key"]))
	for u: StringName in _cat().upgrade_ids():
		keys.append(String(_cat().upgrade(u)["name_key"]))
	for k: String in keys:
		assert_ne(tr(k), k, "%s has English text" % k)
