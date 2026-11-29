extends GutTest
## Stage 3 pure vehicle models: air brakes, retarders, powertrain, cargo,
## condition/wear, trailer balance, steering, suspension and the wheel rig's
## driveline coupling. No scene tree, no physics server: every test is a
## deterministic function of its inputs (testing-strategy §2).

const DT: float = 1.0 / 120.0


func _cat() -> TruckCatalog:
	return TruckCatalog.shared()


# --- AirBrakeSystem ----------------------------------------------------------

func _time_to_fraction(a: AirBrakeSystem, target: float) -> float:
	var t: float = 0.0
	while a.service_fraction() < target and t < 5.0:
		a.step(1.0, 0.5, DT)
		t += DT
	return t


func test_air_brake_equivalent_lag_is_0_4_s() -> void:
	var a: AirBrakeSystem = AirBrakeSystem.new()
	assert_almost_eq(a.equivalent_lag_s(), 0.4, 1e-6)
	# Dead time: nothing for 0.25 s, then a first-order rise (63 % one tau later).
	var t63: float = _time_to_fraction(a, 0.632)
	assert_almost_eq(t63, 0.4, 0.03, "63 %% of full service pressure at the equivalent lag (%.3f s)" % t63)


func test_hydraulic_brake_lag_is_0_2_s() -> void:
	var a: AirBrakeSystem = AirBrakeSystem.new()
	a.system = &"hydraulic"
	assert_almost_eq(a.equivalent_lag_s(), 0.2, 1e-6)
	assert_almost_eq(_time_to_fraction(a, 0.632), 0.2, 0.03)
	assert_eq(a.spring_fraction(), 0.0, "hydraulic trucks have no spring brakes")


func test_air_drains_with_pumping_and_recharges_from_compressor() -> void:
	var a: AirBrakeSystem = AirBrakeSystem.new()
	var start: float = a.reservoir_bar
	# Ten full applications with the engine off.
	for _n: int in 10:
		for _i: int in 120:
			a.step(1.0, 0.0, DT)
		for _i: int in 120:
			a.step(0.0, 0.0, DT)
	var drained: float = a.reservoir_bar
	assert_lt(drained, start - 1.5, "pumping the pedal uses air (%.2f bar left)" % drained)
	assert_lt(drained, AirBrakeSystem.CUT_IN_BAR)
	# Engine at speed: the governor recharges to cut-out.
	for _i: int in 120 * 30:
		a.step(0.0, 0.8, DT)
	assert_almost_eq(a.reservoir_bar, AirBrakeSystem.CUT_OUT_BAR, 0.1)


func test_spring_brakes_apply_below_3_5_bar() -> void:
	var a: AirBrakeSystem = AirBrakeSystem.new()
	assert_eq(a.spring_fraction(), 0.0)
	a.reservoir_bar = 4.25
	assert_almost_eq(a.spring_fraction(), 0.5, 1e-4, "half applied between release and apply")
	a.reservoir_bar = 3.4
	assert_eq(a.spring_fraction(), 1.0, "fully applied below SPRING_APPLY_BAR")
	assert_true(a.low_pressure_warning())
	a.reservoir_bar = 8.0
	a.parking_applied = true
	assert_eq(a.spring_fraction(), 1.0, "parking valve")


func test_air_leak_drains_reservoir() -> void:
	var a: AirBrakeSystem = AirBrakeSystem.new()
	a.leak_bar_per_s = 0.05
	for _i: int in 120 * 120:
		a.step(0.0, 0.0, DT)
	assert_lt(a.reservoir_bar, AirBrakeSystem.SPRING_APPLY_BAR, "a leaking parked truck ends up on its spring brakes")
	assert_eq(a.spring_fraction(), 1.0)


# --- RetarderModel -----------------------------------------------------------

func _retarder() -> RetarderModel:
	return RetarderModel.for_spec(_cat().spec(&"vh4038", 10000.0))


func test_retarder_stages_and_rpm_dependence() -> void:
	var r: RetarderModel = _retarder()
	assert_gt(r.retarder_stages, 0, "vh4038 has a hydraulic retarder")
	assert_gt(r.exhaust_brake_nm, 0.0)
	assert_eq(r.max_stage(), r.retarder_stages + 1, "stage 1 = exhaust brake")
	r.set_stage(1)
	assert_true(r.exhaust_active())
	assert_eq(r.retarder_torque(1400.0, 0.0), 0.0, "stage 1 is exhaust only")
	var lo: float = r.exhaust_torque(800.0, 600.0, 2300.0, 0.0)
	var hi: float = r.exhaust_torque(2000.0, 600.0, 2300.0, 0.0)
	assert_gt(hi, lo * 2.0, "exhaust brake grows with engine speed (low gear on descents)")
	assert_eq(r.exhaust_torque(2000.0, 600.0, 2300.0, 0.5), 0.0, "throttle cancels the exhaust brake")
	r.set_stage(r.max_stage())
	var t400: float = r.retarder_torque(400.0, 0.0)
	var t1400: float = r.retarder_torque(1400.0, 0.0)
	assert_gt(t1400, t400, "retarder torque rises with shaft speed")
	assert_almost_eq(t1400, r.retarder_max_nm, 1.0, "full torque at RETARDER_FULL_RPM")
	r.set_stage(99)
	assert_eq(r.stage, r.max_stage(), "stage clamps")


func test_retarder_oil_derate() -> void:
	var r: RetarderModel = _retarder()
	r.set_stage(r.max_stage())
	var cold: float = r.retarder_torque(1400.0, 0.0)
	# Absorb 250 kW until the oil passes the derate band.
	for _i: int in 120 * 600:
		r.step(250000.0, DT)
	assert_gt(r.oil_c, RetarderModel.OIL_DERATE_START_C)
	var hot: float = r.retarder_torque(1400.0, 0.0)
	assert_lt(hot, cold * 0.9, "hot oil derates the retarder (%.0f -> %.0f N·m)" % [cold, hot])
	assert_gte(hot, cold * RetarderModel.OIL_DERATE_MIN - 1.0)
	for _i: int in 120 * 1200:
		r.step(0.0, DT)
	assert_almost_eq(r.retarder_torque(1400.0, 0.0), cold, 1.0, "recovers once cooled")


# --- Powertrain --------------------------------------------------------------

## 1-D vehicle harness: integrates speed from the powertrain's wheel torque.
class Harness:
	var spec: TruckSpec
	var pt: Powertrain
	var ret: RetarderModel
	var v: float = 0.0
	var dist: float = 0.0
	var grade: float = 0.0

	func _init(s: TruckSpec) -> void:
		spec = s
		pt = Powertrain.new(s)
		ret = RetarderModel.for_spec(s)

	func step(throttle: float, clutch: float = 0.0, brake: float = 0.0) -> void:
		var dt: float = 1.0 / 120.0
		var omega: float = v / spec.wheel_radius_m
		var t: float = pt.step(dt, throttle, clutch, brake, omega, ret)
		var m: float = spec.total_mass()
		var res: float = m * 9.81 * (spec.tyre.rolling_resistance + grade) * (1.0 if v > 0.01 else 0.0)
		res += 0.5 * 1.2 * spec.drag_cda_m2 * v * v
		if v <= 0.01 and grade > 0.0:
			res += m * 9.81 * grade
		var f: float = t / spec.wheel_radius_m - res - brake * m * 6.0 * signf(v)
		v = maxf(v + f / m * dt, 0.0)
		dist += v * dt


func test_launch_from_rest_auto_clutch_reaches_40_kmh() -> void:
	var h: Harness = Harness.new(_cat().spec(&"lp1109", 6000.0))
	h.pt.auto_shift = true
	var t: float = 0.0
	while h.v < 40.0 / 3.6 and t < 60.0:
		h.step(1.0)
		t += DT
	assert_lt(t, 40.0, "loaded lp1109 reaches 40 km/h (%.1f s)" % t)
	assert_gt(h.pt.gear(), 1, "upshifted on the way")
	assert_true(h.pt.engine_running)
	assert_true(h.pt.consume_events().is_empty(), "no stall or grind")


func test_manual_clutch_dump_at_rest_stalls() -> void:
	var h: Harness = Harness.new(_cat().spec(&"lp1109", 6000.0))
	h.pt.clutch_auto = false
	for _i: int in 60:
		h.step(0.0, 0.0)
	assert_false(h.pt.engine_running, "releasing the clutch in gear at rest stalls the engine")
	assert_has(h.pt.consume_events(), &"stall")
	h.pt.toggle_engine()
	for _i: int in 120:
		h.step(0.0, 1.0)
	assert_true(h.pt.engine_running, "restarts with the clutch down")


func test_manual_shift_without_clutch_grinds_and_is_refused() -> void:
	var h: Harness = Harness.new(_cat().spec(&"lp1109", 3000.0))
	h.pt.clutch_auto = false
	# Slip the clutch to get moving in first.
	for i: int in 120 * 6:
		h.step(0.6, clampf(1.0 - float(i) / 240.0, 0.0, 1.0))
	assert_gt(h.v, 2.0)
	assert_false(h.pt.request_shift(2, 0.0), "skipping to third without the clutch is refused")
	assert_has(h.pt.consume_events(), &"grind")
	assert_eq(h.pt.target_gear, 1)
	assert_true(h.pt.request_shift(1, 1.0), "with the clutch down the shift goes in")
	assert_eq(h.pt.target_gear, 2)


func test_power_map_shift_holds_engine_near_peak_power() -> void:
	var h: Harness = Harness.new(_cat().spec(&"lp1109", 6000.0))
	h.pt.auto_shift = true
	h.pt.amt_mode = &"power"
	var rpms: PackedFloat32Array = PackedFloat32Array()
	var t: float = 0.0
	while h.v < 55.0 / 3.6 and t < 90.0:
		h.step(1.0)
		t += DT
		if h.pt.clutch_locked and not h.pt.is_shifting() and h.pt.gear() >= 2:
			rpms.append(h.pt.engine_rpm)
	assert_gt(rpms.size(), 100)
	var lo: float = 1e9
	for r: float in rpms:
		lo = minf(lo, r)
	assert_gt(lo, 1100.0, "never lugs below the torque plateau in power mode (min %.0f rpm)" % lo)


func test_fuel_consumption_matches_published_mileage() -> void:
	# Tata LPT 1109 class: about 6-7 km/L loaded (trucksbuses.com, 2026);
	# MAV (25-28 t) about 3-4.5 km/L (research-log §105, cal).
	var cases: Array = [[&"lp1109", 1.0, 4.8, 8.5], [&"pro_2819", 1.0, 2.6, 5.0], [&"lp1109", 0.0, 6.5, 12.0]]
	for c: Array in cases:
		var s: TruckSpec = _cat().spec(c[0], 0.0)
		s.payload_kg = s.max_payload_kg() * float(c[1])
		var h: Harness = Harness.new(s)
		h.pt.auto_shift = true
		var target: float = 55.0 / 3.6
		for _i: int in 120 * 120:
			h.step(clampf((target - h.v) * 0.6 + 0.35, 0.0, 1.0))
		var d0: float = h.dist
		var f0: float = h.pt.fuel_used_l
		for _i: int in 120 * 240:
			h.step(clampf((target - h.v) * 0.6 + 0.35, 0.0, 1.0))
		var kmpl: float = (h.dist - d0) / 1000.0 / maxf(h.pt.fuel_used_l - f0, 1e-6)
		gut.p("fuel %s @%d%%: %.2f km/L at %.0f km/h" % [c[0], int(float(c[1]) * 100.0), kmpl, h.v * 3.6])
		assert_between(kmpl, float(c[2]), float(c[3]), "%s %d%% load: %.2f km/L" % [c[0], int(float(c[1]) * 100.0), kmpl])


func test_out_of_fuel_stops_engine() -> void:
	var h: Harness = Harness.new(_cat().spec(&"lp1109", 0.0))
	h.pt.fuel_l = 0.002
	for _i: int in 120 * 5:
		h.step(1.0)
	assert_false(h.pt.engine_running)
	assert_has(h.pt.consume_events(), &"out_of_fuel")


# --- CargoLoad ---------------------------------------------------------------

func _liquid(fill_mass: float, baffles: bool = false) -> CargoLoad:
	return CargoLoad.from_data(_cat().cargo(&"water"), fill_mass, 6.0, 2.3, {"compartments": 1, "baffles": baffles})


func test_slosh_mass_half_fill_vs_95_percent() -> void:
	var tank: float = 6.0 * CargoLoad.TANK_WIDTH_M * CargoLoad.TANK_HEIGHT_M * 0.78 * 1000.0
	var half: CargoLoad = _liquid(tank * 0.5)
	var full: CargoLoad = _liquid(tank * 0.95)
	assert_almost_eq(half.fill, 0.5, 0.01)
	assert_between(half.slosh_mass_fraction(), 0.35, 0.55, "about half the liquid sloshes at 50 %")
	assert_lt(full.slosh_mass_fraction(), 0.12, "a 95 % tank barely sloshes")
	# Lateral step of 0.3 g for 2 s: peak wall force far higher at 50 %.
	var peak: Array[float] = [0.0, 0.0]
	var loads: Array[CargoLoad] = [half, full]
	for k: int in 2:
		for i: int in 240:
			var f: Vector2 = loads[k].step(Vector3(0.3 * 9.81 if i < 120 else 0.0, 0, 0), DT)
			peak[k] = maxf(peak[k], absf(f.x))
	assert_gt(peak[0], peak[1] * 3.0, "50 %% fill peak slosh force %.0f N vs 95 %% %.0f N" % [peak[0], peak[1]])


func test_baffles_damp_longitudinal_slosh() -> void:
	var tank: float = 6.0 * CargoLoad.TANK_WIDTH_M * CargoLoad.TANK_HEIGHT_M * 0.78 * 1000.0
	var plain: CargoLoad = _liquid(tank * 0.5)
	var baffled: CargoLoad = _liquid(tank * 0.5, true)
	for c: CargoLoad in [plain, baffled]:
		for i: int in 120:
			c.step(Vector3(0, 0, -4.0), DT)       # hard braking
		for i: int in 120 * 4:
			c.step(Vector3.ZERO, DT)
	assert_lt(absf(baffled.slosh_z.x) + absf(baffled.slosh_z.y), absf(plain.slosh_z.x) + absf(plain.slosh_z.y),
		"baffles settle the surge sooner")


func test_secured_load_shifts_only_beyond_securing_g() -> void:
	var c: CargoLoad = CargoLoad.from_data(_cat().cargo(&"machinery"), 5000.0, 5.0, 2.3)
	for _i: int in 240:
		c.step(Vector3(0.4 * 9.81, 0, 0), DT)
	assert_eq(c.shift, Vector2.ZERO, "0.4 g < securing 0.5 g: no shift")
	for _i: int in 240:
		c.step(Vector3(0.7 * 9.81, 0, 0), DT)
	assert_lt(c.shift.x, -0.05, "shifts opposite to the lateral acceleration")
	assert_gt(c.damage, 0.0)
	assert_gte(c.shift.x, -CargoLoad.SHIFT_MAX_LAT_M)


func test_fragile_cargo_damaged_by_vertical_shocks() -> void:
	var c: CargoLoad = CargoLoad.from_data(_cat().cargo(&"glass"), 3000.0, 5.0, 2.3)
	for _i: int in 120:
		c.step(Vector3(0, 0.2 * 9.81, 0), DT)
	assert_eq(c.damage, 0.0, "below the fragility threshold")
	for _i: int in 12:
		c.step(Vector3(0, 0.8 * 9.81, 0), DT)    # pothole hit
	assert_gt(c.damage, 0.0)


func test_reefer_holds_temperature_and_spoils_when_off() -> void:
	var c: CargoLoad = CargoLoad.from_data(_cat().cargo(&"dairy"), 3000.0, 5.0, 2.3)
	assert_almost_eq(c.temp_c, 4.0, 0.01)
	for _i: int in 3600:
		c.step(Vector3.ZERO, 1.0, 38.0)
	assert_false(c.spoiled, "unit on: holds 2-6 °C for an hour at 38 °C")
	assert_gt(c.reefer_fuel_used_l, 1.5)
	c.reefer_on = false
	for _i: int in 3600 * 3:
		c.step(Vector3.ZERO, 1.0, 38.0)
	assert_true(c.spoiled, "unit off for 3 h at 38 °C: spoiled (%.1f °C)" % c.temp_c)


func test_bulk_heap_raises_cog() -> void:
	var sand: CargoLoad = CargoLoad.from_data(_cat().cargo(&"sand"), 8000.0, 5.0, 2.3)
	var cement: CargoLoad = CargoLoad.from_data(_cat().cargo(&"cement"), 8000.0 * 1400.0 / 1600.0, 5.0, 2.3)
	assert_almost_eq(sand.cog_above_deck(), sand.height_m * 0.5 + sand.heap_m / 3.0, 1e-5)
	assert_gt(sand.heap_m, 0.0)
	assert_true(sand.cover_required)
	assert_almost_eq(cement.heap_m, 0.0, 1e-6)


func test_odc_dims_from_data() -> void:
	var c: CargoLoad = CargoLoad.from_data(_cat().cargo(&"transformer"), 48000.0, 13.0, 3.0)
	assert_eq(c.cls, &"odc")
	assert_almost_eq(c.odc_dims.x, 3.0, 1e-5)
	assert_almost_eq(c.height_m, 3.6, 1e-5)


# --- VehicleCondition --------------------------------------------------------

func _wear_run(seed_value: int) -> VehicleCondition:
	var v: VehicleCondition = VehicleCondition.new(0.62)
	var rng: SimRng = SimRng.new(&"wear", seed_value)
	for _i: int in 200:
		var w: VehicleCondition.WearInput = VehicleCondition.WearInput.new()
		w.km = 50.0
		w.engine_load_hours = 0.8
		w.overload_ratio = 1.1
		w.impacts_g = 0.5
		w.road_roughness = 1.4
		v.apply(w, rng, {&"engine": 20000.0, &"brakes": 15000.0})
	return v


func test_condition_wear_is_seeded_and_deterministic() -> void:
	var a: VehicleCondition = _wear_run(42)
	var b: VehicleCondition = _wear_run(42)
	assert_eq(JSON.stringify(a.serialize()), JSON.stringify(b.serialize()), "same seed, same history")
	assert_lt(a.get_c(&"tyres"), 0.62, "10 000 km wears tyres")
	assert_lt(a.get_c(&"chassis"), 0.62, "overload fatigues the chassis")
	assert_almost_eq(a.odometer_km, 10000.0, 0.01)


func test_condition_serialize_roundtrip() -> void:
	var a: VehicleCondition = _wear_run(7)
	a.restore(&"engine", 1.0, 1.0, a.odometer_km, "replace")
	var b: VehicleCondition = VehicleCondition.deserialize(JSON.parse_string(JSON.stringify(a.serialize())))
	assert_eq(JSON.stringify(b.serialize()), JSON.stringify(a.serialize()))
	assert_almost_eq(b.get_c(&"engine"), 1.0, 1e-6)


func test_hazard_rises_with_wear_and_overdue_service() -> void:
	var v: VehicleCondition = VehicleCondition.new(1.0)
	var fresh: float = v.hazard_per_km(&"engine", {&"engine": 20000.0}, 1.0)
	v.condition[&"engine"] = 0.3
	var worn: float = v.hazard_per_km(&"engine", {&"engine": 20000.0}, 1.0)
	assert_almost_eq(worn / fresh, 1.0 + 40.0 * pow(0.7, 3.0), 1e-3)
	v.km_since_service[&"engine"] = 40000.0
	assert_almost_eq(v.hazard_per_km(&"engine", {&"engine": 20000.0}, 1.0) / worn, 3.0, 1e-3, "one interval overdue triples the hazard")


func test_coolant_overheats_with_failed_radiator_and_derates() -> void:
	var v: VehicleCondition = VehicleCondition.new(1.0)
	var f: float = 1.0
	for _i: int in 1800:
		f = v.step_coolant(90000.0, 92000.0, 40.0, 5.0, 1.0)
	assert_eq(f, 1.0, "healthy cooling at full power on a hot climb: no derate (%.0f °C)" % v.coolant_c)
	v.condition[&"cooling"] = 0.1
	v.failures[&"cooling"] = &"overheat"
	for _i: int in 1800:
		f = v.step_coolant(90000.0, 92000.0, 40.0, 5.0, 1.0)
	assert_gt(v.coolant_c, VehicleCondition.COOLANT_DERATE_C)
	assert_lt(f, 1.0, "overheating derates the engine")
	assert_gte(f, 0.4)


func test_condition_effects_on_parameters() -> void:
	var v: VehicleCondition = VehicleCondition.new(1.0)
	assert_eq(v.engine_power_factor(), 1.0)
	assert_eq(v.brake_torque_factor(), 1.0)
	v.condition[&"clutch"] = 0.05
	assert_lt(v.clutch_capacity_factor(), 0.7, "a worn clutch slips")
	v.failures[&"brakes"] = &"air_leak"
	assert_gt(v.air_leak_bar_per_s(), 0.0)


# --- TrailerSpec -------------------------------------------------------------

func test_trailer_load_balance_moment() -> void:
	var t: TrailerSpec = TrailerSpec.from_dict(_cat().trailer(&"flatbed_40ft"), 20000.0)
	var kp: float = t.kingpin_load_kg()
	var grp: float = t.axle_group_load_kg()
	assert_almost_eq(kp + grp, t.total_mass(), 0.5, "kingpin + axle group = total")
	# Moment about the kingpin.
	var m_cog: float = t.total_mass() * (t.cog_x() - t.kingpin_from_front_m)
	var m_axle: float = grp * (t.axle_group_x() - t.kingpin_from_front_m)
	assert_almost_eq(m_cog, m_axle, 1.0)
	t.payload_cog_from_front_m = 3.0
	assert_gt(t.kingpin_load_kg(), kp, "load forward puts more on the fifth wheel")


func test_trailer_legal_payload_respects_axle_and_kingpin_limits() -> void:
	var d: Dictionary = _cat().trailer(&"flatbed_40ft")
	var t: TrailerSpec = TrailerSpec.from_dict(d, 0.0)
	var vh: TruckSpec = _cat().spec(&"vh4038", 0.0)
	var kp_lim: float = vh.design_kingpin_kg()
	var p: float = t.legal_payload_kg(kp_lim)
	assert_gt(p, 10000.0)
	assert_lte(p, t.max_payload_kg + 0.5)
	var lim: float = TruckCatalog.CMVR_TRIDEM_KG if t.axles.size() == 3 else TruckCatalog.CMVR_TANDEM_KG
	assert_lte(t.axle_group_load_kg(p), lim + 1.0)
	assert_lte(t.kingpin_load_kg(p), kp_lim + 1.0)


func test_trailer_brakes_sized_for_design_decel() -> void:
	var t: TrailerSpec = TrailerSpec.from_dict(_cat().trailer(&"skeletal_40ft"), 0.0)
	var total_t: float = t.brake_torque_per_wheel_nm * float(t.axles.size() * 2)
	assert_almost_eq(total_t / t.wheel_radius_m, TrailerSpec.DESIGN_DECEL * t.axle_group_load_kg(t.max_payload_kg), 1.0)


# --- Steering / suspension --------------------------------------------------

func test_ackermann_and_turning_circle_roundtrip() -> void:
	var s: TruckSpec = _cat().spec(&"lp1109", 0.0)
	var delta: float = SteeringModel.bicycle_angle_for_circle(s.turning_circle_m * 0.5, s.wheelbase_m, s.track_m)
	assert_almost_eq(SteeringModel.turning_circle_for_angle(delta, s.wheelbase_m, s.track_m), s.turning_circle_m, 0.05)
	# Positive delta turns right; +X is left, so the right wheel is inner.
	var inner: float = SteeringModel.wheel_angle(delta, s.wheelbase_m, s.wheelbase_m, -s.track_m * 0.5)
	var outer: float = SteeringModel.wheel_angle(delta, s.wheelbase_m, s.wheelbase_m, s.track_m * 0.5)
	assert_gt(absf(inner), absf(outer), "inner wheel steers more (Ackermann)")
	assert_gt(inner, 0.0, "positive = right")
	assert_lt(SteeringModel.speed_limited_target(1.0, 0.6, 25.0), SteeringModel.speed_limited_target(1.0, 0.6, 2.0),
		"less lock available at speed")


func test_leaf_helper_and_air_spring_behaviour() -> void:
	var leaf: SuspensionModel = SuspensionModel.sized(&"leaf", 20000.0, 35000.0, 0.22)
	var comp: float = leaf.static_compression(20000.0)
	assert_almost_eq(leaf.spring_force(comp), 20000.0, 50.0, "static compression balances the static load")
	var e: float = SuspensionModel.LEAF_HELPER_ENGAGE_M
	assert_gt(leaf.spring_force(e + 0.03) - leaf.spring_force(e + 0.01),
		(leaf.spring_force(e - 0.01) - leaf.spring_force(e - 0.03)) * 2.0, "progressive: the helper leaf engages")
	var bump: float = leaf.force(comp, 0.3) - leaf.spring_force(comp)
	var rebound: float = leaf.spring_force(comp) - leaf.force(comp, -0.3)
	assert_gt(rebound, bump, "rebound damping is stiffer than bump")
	var air: SuspensionModel = SuspensionModel.sized(&"air", 20000.0, 35000.0, 0.22)
	var c_light: float = air.static_compression(15000.0)
	for _i: int in 120 * 20:
		air.step_levelling(air.static_compression(30000.0), DT)
	assert_almost_eq(air.static_compression(30000.0), air.air_target_m, 0.02, "air levelling returns to ride height when loaded")
	assert_gt(c_light, -1.0)


# --- WheelRig driveline coupling (no physics: wheels marked in contact) -----

func _rig(id: StringName) -> WheelRig:
	var s: TruckSpec = _cat().spec(id, 0.0)
	s.payload_kg = s.max_payload_kg()
	var r: WheelRig = WheelRig.new()
	var st: PackedFloat32Array = PackedFloat32Array()
	var bt: PackedFloat32Array = PackedFloat32Array()
	for i: int in s.axles.size():
		st.append(s.static_wheel_load_n(i))
		bt.append(s.brake_torque_for_axle(i))
	r.build(s.axles, s.axle_z(), -s.wheelbase_m * 0.5, s.tyre, s.wheel_radius_m, st, st, bt)
	for w: WheelRig.Wheel in r.wheels:
		w.contact = true
		w.load = st[w.axle]
		w.surface = &"asphalt_dry"
	return r


func test_locked_cross_axle_diff_spins_both_wheels_together() -> void:
	var r: WheelRig = _rig(&"lp1109")
	var a: int = 2    # drive axle, left; 3 = right
	r.wheels[a].surface = &"mud"
	r.wheels[a].load *= 0.3                      # one wheel on a soft verge
	for w: WheelRig.Wheel in r.wheels:
		w.drive_t = 6000.0 if w.driven else 0.0
	for _i: int in 120:
		r.substep(DT)
	assert_gt(r.wheels[a].omega, r.wheels[a + 1].omega * 3.0, "open diff: the light wheel spins up")
	var r2: WheelRig = _rig(&"lp1109")
	r2.wheels[a].surface = &"mud"
	r2.wheels[a].load *= 0.3
	for w: WheelRig.Wheel in r2.wheels:
		w.drive_t = 6000.0 if w.driven else 0.0
	for _i: int in 120:
		r2.substep(DT, [[a, a + 1]])
	assert_almost_eq(r2.wheels[a].omega, r2.wheels[a + 1].omega, 1e-3, "diff lock: equal spin")
	assert_lt(r2.wheels[a].omega, r.wheels[a].omega, "and much less wheelspin")


func test_inter_axle_coupling_conserves_momentum() -> void:
	var r: WheelRig = _rig(&"hauler_2825")
	var driven: Array[int] = []
	for i: int in r.wheels.size():
		if r.wheels[i].driven:
			driven.append(r.wheels[i].axle)
	var axles: Array = []
	for ai: int in driven:
		if not axles.has(ai):
			axles.append(ai)
	assert_eq(axles.size(), 2, "6x4: two driven axles")
	r.wheels[axles[0] * 2].omega = 20.0
	r.wheels[axles[0] * 2 + 1].omega = 20.0
	var l0: float = 0.0
	for w: WheelRig.Wheel in r.wheels:
		w.contact = false                         # isolate the coupling step
		l0 += w.inertia * w.omega
	r.substep(DT, [], [axles])
	var l1: float = 0.0
	for w: WheelRig.Wheel in r.wheels:
		l1 += w.inertia * w.omega
	assert_almost_eq(l1, l0 * 0.995, 1e-3, "coupling conserves angular momentum (after airborne decay)")
	var m0: float = (r.wheels[axles[0] * 2].omega + r.wheels[axles[0] * 2 + 1].omega) * 0.5
	var m1: float = (r.wheels[axles[1] * 2].omega + r.wheels[axles[1] * 2 + 1].omega) * 0.5
	assert_almost_eq(m0, m1, 1e-4, "equal mean axle speeds")


func test_abs_caps_brake_torque_below_peak_grip() -> void:
	var r: WheelRig = _rig(&"pro_2819")
	r.set_brakes(1.0, 0.0, false, 1.0)
	var unlimited: float = r.wheels[0].brake_t
	r.has_abs = true
	for w: WheelRig.Wheel in r.wheels:
		w.surface = &"asphalt_wet"
	r.set_brakes(1.0, 0.0, false, 1.0)
	var w0: WheelRig.Wheel = r.wheels[0]
	var peak: float = r.tyre.effective_mu(w0.load, &"asphalt_wet") * w0.load * r.radius
	assert_lte(w0.brake_t, peak * TruckSpec.ABS_EFFICIENCY + 1.0)
	assert_lt(w0.brake_t, unlimited)


func test_spring_brakes_act_on_non_steered_axles_only() -> void:
	var r: WheelRig = _rig(&"lp1109")
	r.set_brakes(0.0, 1.0, false, 1.0)
	assert_eq(r.wheels[0].brake_t, 0.0, "steer axle has no spring chamber")
	assert_gt(r.wheels[2].brake_t, 0.0)


func test_abs_modulator_releases_a_locking_wheel_and_reapplies() -> void:
	var r: WheelRig = _rig(&"pro_2819")
	r.has_abs = true
	var w: WheelRig.Wheel = r.wheels[2]
	w.v_long = 10.0
	w.slip_ratio = 0.0
	r.set_brakes(1.0, 0.0, false, 1.0)
	var full: float = w.brake_t
	w.slip_ratio = -1.0                          # wheel locked
	for _i: int in 4:
		r.set_brakes(1.0, 0.0, false, 1.0)
	assert_lt(w.brake_t, full * 0.1, "pressure dumped while locked (%.0f of %.0f N·m)" % [w.brake_t, full])
	w.slip_ratio = -0.05                         # spun back up
	for _i: int in 30:
		r.set_brakes(1.0, 0.0, false, 1.0)
	assert_almost_eq(w.brake_t, full, 1.0, "pressure rebuilt once the wheel rolls")
	w.v_long = 0.5                               # below ABS_MIN_SPEED the wheel may stop
	w.slip_ratio = -1.0
	r.set_brakes(1.0, 0.0, false, 1.0)
	assert_almost_eq(w.brake_t, full, 1.0)


# --- Combined slip, scrub steering, powertrain fixes -------------------------

func test_combined_slip_locked_wheel_loses_cornering_force() -> void:
	var t: TyreModel = TyreModel.preset(&"radial_highway")
	var load: float = 30000.0
	var pure_lat: float = absf(t.forces(0.0, 0.05, load, &"asphalt_dry").y)
	var pure_long: float = absf(t.forces(-0.1, 0.0, load, &"asphalt_dry").x)
	assert_gt(pure_lat, 0.0)
	assert_almost_eq(absf(t.forces(0.0, 0.05, load, &"asphalt_dry").y), pure_lat, 1e-3, "pure slip unchanged")
	var locked_lat: float = absf(t.forces(-1.0, 0.05, load, &"asphalt_dry").y)
	assert_lt(locked_lat, pure_lat * 0.15, "a locked wheel keeps < 15 %% of its cornering force (%.0f vs %.0f N)" % [locked_lat, pure_lat])
	var braking_in_turn: float = absf(t.forces(-0.1, 0.1, load, &"asphalt_dry").x)
	assert_lt(braking_in_turn, pure_long, "slip angle erodes braking force")


func test_scrub_turn_geometry_single_axle_is_the_bicycle_model() -> void:
	var g: Vector2 = SteeringModel.scrub_turn_geometry(PackedFloat32Array([0.0, 4.2]), PackedFloat32Array([1.0, 2.0]),
		PackedFloat32Array([1.0, 0.0]))
	assert_almost_eq(g.x, 4.2, 1e-4, "turn centre on the rear axle line")
	assert_almost_eq(g.y, 4.2, 1e-4, "equivalent wheelbase = wheelbase")
	var s: TruckSpec = _cat().spec(&"lp1109", 0.0)
	assert_almost_eq(s.max_steer_rad(), SteeringModel.bicycle_angle_for_circle(s.turning_circle_m * 0.5, s.wheelbase_m, s.track_m), 1e-3)


func test_scrub_turn_geometry_tandem_needs_more_lock() -> void:
	# 6x4: front at 0, tandem at 3.825 / 5.175 m (hauler_2825).
	var x: PackedFloat32Array = PackedFloat32Array([0.0, 3.825, 5.175])
	var g: Vector2 = SteeringModel.scrub_turn_geometry(x, PackedFloat32Array([7.5, 10.5, 10.5]), PackedFloat32Array([1.0, 0.0, 0.0]))
	var centroid: float = (3.825 + 5.175) * 0.5
	assert_gt(g.x, centroid, "turn centre behind the bogie centroid")
	assert_gt(g.y, g.x, "scrub: equivalent wheelbase longer than the centre distance")
	var s: TruckSpec = _cat().spec(&"hauler_2825", 0.0)
	assert_gt(s.max_steer_rad(), SteeringModel.bicycle_angle_for_circle(s.turning_circle_m * 0.5, s.wheelbase_m, s.track_m),
		"more lock than the bicycle model for the published circle")
	assert_lt(s.max_steer_rad(), deg_to_rad(50.0), "and still a buildable lock angle")
	# A lifted axle (c = 0) drops out of the balance.
	var lifted: Vector2 = SteeringModel.scrub_turn_geometry(x, PackedFloat32Array([7.5, 10.5, 0.0]), PackedFloat32Array([1.0, 0.0, 0.0]))
	assert_almost_eq(lifted.y, 3.825, 1e-4)


func test_clutch_locks_when_slip_reverses_on_the_wheel_side() -> void:
	# A 40 t tractor in first: the heavy wheel side drags the input shaft past
	# engine speed; the clutch must lock rather than hunt forever.
	var s: TruckSpec = _cat().spec(&"vh4038", 0.0)
	s.payload_kg = s.max_payload_kg()
	var h: Harness = Harness.new(s)
	h.pt.auto_shift = true
	var t: float = 0.0
	while not h.pt.clutch_locked and t < 10.0:
		h.step(1.0)
		t += DT
	assert_true(h.pt.clutch_locked, "launch clutch locks (%.2f s)" % t)
	assert_gt(h.pt.reflected_inertia(), 0.0, "engine inertia reflected to the wheels while locked in gear")


func test_power_map_dwell_stops_shift_hunting_on_a_grade() -> void:
	var s: TruckSpec = _cat().spec(&"lp1109", 0.0)
	s.payload_kg = s.max_payload_kg()
	var h: Harness = Harness.new(s)
	h.grade = 0.06
	h.pt.auto_shift = true
	var shifts: int = 0
	var last: int = h.pt.target_gear
	for _i: int in 120 * 60:
		h.step(1.0)
		if h.pt.target_gear != last:
			shifts += 1
			last = h.pt.target_gear
	assert_gt(h.v * 3.6, 8.0, "climbs the 6 %% grade (%.1f km/h)" % (h.v * 3.6))
	assert_lt(shifts, 12, "no gear hunting in 60 s (%d shifts)" % shifts)
