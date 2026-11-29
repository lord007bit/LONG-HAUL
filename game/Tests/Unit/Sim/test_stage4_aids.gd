extends GutTest
## Focused checks of Stage 4 helpers the skill-effect probe only touches
## indirectly: DriveAids thresholds and eco band, the maintenance planner's
## next-service pick and the khalasi mentor discount on full services.

var _cat: TruckCatalog = TruckCatalog.shared()


func _world(background: StringName = &"commerce") -> SimWorld:
	var w: SimWorld = SimWorld.new(77, 6 * SimClock.SECONDS_PER_HOUR)
	assert_true(w.execute(FleetCommands.SetupStarterCareer.new()).ok, "starter career")
	RpgCommands.apply_background(w.profile, background)
	return w


func test_eco_band_sits_around_the_bsfc_sweet_spot() -> void:
	var b: Vector2 = DriveAids.eco_band(700.0, 2700.0)
	assert_almost_eq(b.x, 700.0 + 2000.0 * 0.32, 0.01, "band low edge")
	assert_almost_eq(b.y, 700.0 + 2000.0 * 0.58, 0.01, "band high edge")
	assert_lt(b.x, 700.0 + 2000.0 * 0.45, "sweet spot inside the band")
	assert_gt(b.y, 700.0 + 2000.0 * 0.45, "sweet spot inside the band")


func test_eco_readout_low_in_high_and_neutral() -> void:
	var p: RpgProfile = _world().profile
	var ctx: Dictionary = {"eco_rpm": Vector2(1300.0, 1800.0)}
	assert_eq(DriveAids.readout(p, "aid_eco_band", {"rpm": 1000.0, "gear": 3}, ctx)["key"], &"HUD_AID_ECO_LOW")
	assert_eq(DriveAids.readout(p, "aid_eco_band", {"rpm": 1500.0, "gear": 3}, ctx)["key"], &"HUD_AID_ECO_IN")
	assert_false(bool(DriveAids.readout(p, "aid_eco_band", {"rpm": 1500.0, "gear": 3}, ctx)["warn"]), "in band: no warning")
	assert_eq(DriveAids.readout(p, "aid_eco_band", {"rpm": 2200.0, "gear": 3}, ctx)["key"], &"HUD_AID_ECO_HIGH")
	assert_true(DriveAids.readout(p, "aid_eco_band", {"rpm": 1500.0, "gear": 0}, ctx).is_empty(), "hidden in neutral")


func test_rollover_and_slosh_warn_at_seventy_percent() -> void:
	var p: RpgProfile = _world().profile
	var r1: Dictionary = DriveAids.readout(p, "aid_rollover", {"lateral_g": DriveAids.ROLLOVER_G * 0.6}, {})
	var r2: Dictionary = DriveAids.readout(p, "aid_rollover", {"lateral_g": -DriveAids.ROLLOVER_G * 0.75}, {})
	assert_false(bool(r1["warn"]), "60 % no warning")
	assert_true(bool(r2["warn"]), "75 % warns (either side)")
	assert_true(DriveAids.readout(p, "aid_slosh", {"long_g": 0.3}, {"cargo_class": &"bulk"}).is_empty(), "slosh only for liquids")
	assert_true(bool(DriveAids.readout(p, "aid_slosh", {"long_g": DriveAids.SLOSH_G}, {"cargo_class": &"liquid"})["warn"]), "full slosh warns")


func test_readouts_list_only_owned_aids() -> void:
	var w: SimWorld = _world()
	assert_eq(DriveAids.readouts(w.profile, {"rpm": 1500.0, "gear": 3}, {}).size(), 0, "no aids learned, no readouts")
	w.profile.skills[&"eco_driving"] = 1
	var ids: Array[String] = DriveAids.owned(w.profile)
	assert_true(ids.has("aid_eco_band"), "Eco Driving grants the eco band")


func test_next_service_is_the_nearest_interval() -> void:
	var w: SimWorld = _world()
	var t: FleetTruck = w.fleet.active()
	for c: StringName in VehicleCondition.COMPONENTS:
		t.condition.km_since_service[c] = 0.0
	var victim: StringName = &""
	for comp: Dictionary in _cat.components():
		if float(comp.get("service_km", 0.0)) > 0.0:
			victim = StringName(comp["id"])
			t.condition.km_since_service[victim] = float(comp["service_km"]) - 100.0
			break
	var n: Dictionary = FleetViews.next_service(_cat, t)
	assert_eq(StringName(n["component"]), victim, "the part 100 km from its service")
	assert_eq(int(n["km_left"]), 100)


func test_planner_rows_need_the_aids() -> void:
	var w: SimWorld = _world()
	assert_eq(FleetViews.planner_rows(w, _cat, w.fleet.active()).size(), 0, "no planning skills, no planner")
	w.profile.skills[&"maintenance_planning"] = 1
	assert_gt(FleetViews.planner_rows(w, _cat, w.fleet.active()).size(), 0, "service calendar rows")


func test_khalasi_mentor_discounts_full_service() -> void:
	var plain: int = FleetCommands.full_service_cost(_world(&"commerce"), _cat, 2)
	var mentor: int = FleetCommands.full_service_cost(_world(&"khalasi"), _cat, 2)
	assert_gt(plain, 0)
	assert_almost_eq(float(mentor), float(plain) * FleetCommands.MENTOR_SERVICE_MUL, 100.0, "10 % off via Anwar (rounded to rupees)")
