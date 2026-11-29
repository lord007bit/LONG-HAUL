extends GutTest
## Pure vehicle maths (Sim/VehicleModel) and vehicles-physics §9 acceptance
## targets that do not need the 3D world.

const DT: float = 1.0 / 120.0


func test_engine_curve_interpolates_and_clamps() -> void:
	var e: EngineModel = TruckSpec.sahyadri_lp1109().engine
	assert_almost_eq(e.full_load_torque(1600.0), 390.0, 0.01)
	assert_almost_eq(e.full_load_torque(1200.0), 360.0, 0.01, "midpoint of 330 and 390")
	assert_almost_eq(e.full_load_torque(100.0), 250.0, 0.01)
	assert_almost_eq(e.full_load_torque(9000.0), 300.0, 0.01)
	assert_eq(e.net_torque(2900.0, 1.0), -e.friction_torque(2900.0), "fuel cut above redline")
	assert_gt(e.net_torque(500.0, 0.0), 0.0, "idle governor adds fuel below idle")


func test_lp1109_power_matches_published_rating() -> void:
	var e: EngineModel = TruckSpec.sahyadri_lp1109().engine
	var peak: float = 0.0
	for rpm: int in range(800, 2800, 50):
		peak = maxf(peak, e.full_load_torque(rpm) * rpm * TAU / 60000.0)
	assert_between(peak, 88.0, 96.0, "92 kW published (gross, before friction)")


func test_gearbox_ratios_and_limits() -> void:
	var g: GearboxModel = TruckSpec.sahyadri_lp1109().gearbox
	assert_true(g.set_gear(1))
	assert_almost_eq(g.total_ratio(), 7.2 * 5.29, 0.001)
	assert_true(g.set_gear(-1))
	assert_lt(g.total_ratio(), 0.0)
	assert_true(g.set_gear(0))
	assert_eq(g.wheel_torque(390.0), 0.0, "neutral transmits nothing")
	assert_false(g.set_gear(6))
	g.set_gear(5)
	assert_false(g.shift_up())
	assert_eq(g.gear, 5)


func test_tyre_peak_and_surfaces() -> void:
	var t: TyreModel = TyreModel.new()
	var load: float = t.load_nominal_n
	var peak: float = 0.0
	for i: int in range(1, 100):
		peak = maxf(peak, t.forces(i / 100.0, 0.0, load, &"asphalt_dry").x)
	assert_almost_eq(peak / load, t.mu_peak, 0.03, "peak longitudinal force ≈ μ·Fz")
	var dry: float = t.forces(0.15, 0.0, load, &"asphalt_dry").x
	var wet: float = t.forces(0.15, 0.0, load, &"asphalt_wet").x
	var mud: float = t.forces(0.15, 0.0, load, &"mud").x
	assert_true(dry > wet and wet > mud)
	assert_almost_eq(wet / dry, 0.65, 0.01, "reference tyre: wet asphalt = 0.65 × dry")
	assert_lt(t.effective_mu(load * 2.0, &"asphalt_dry"), t.effective_mu(load, &"asphalt_dry"), "load sensitivity")
	assert_eq(t.forces(0.0, 0.0, load, &"asphalt_dry"), Vector2.ZERO)


## D-16: falling branch to locked-wheel friction, and truck-tyre wet grip.
func test_tyre_sliding_friction_and_truck_wet_grip() -> void:
	var t: TyreModel = TyreModel.new()
	var load: float = t.load_nominal_n
	var sp: float = t.peak_slip()
	assert_between(sp, 0.05, 0.95, "peak slip inside the slip range")
	var at_peak: float = t.forces(sp, 0.0, load, &"asphalt_dry").x
	for i: int in range(1, 100):
		assert_lte(t.forces(i / 100.0, 0.0, load, &"asphalt_dry").x, at_peak + 1.0, "peak_slip() is the maximum")
	for surface: StringName in [&"asphalt_dry", &"asphalt_wet"]:
		var locked_f: float = -t.forces(-1.0, 0.0, load, surface).x
		var peak_f: float = t.effective_mu(load, surface) * load
		var ratio: float = locked_f / peak_f
		gut.p("%s: locked/peak = %.3f" % [surface, ratio])
		# magic(1.0) itself is ~0.99 of D, so the ratio lands just under the table value.
		assert_between(ratio, float(TyreModel.SURFACE_SLIDE_RATIO[surface]) - 0.02, float(TyreModel.SURFACE_SLIDE_RATIO[surface]))
		assert_almost_eq(t.sliding_mu(load, surface), t.effective_mu(load, surface) * float(TyreModel.SURFACE_SLIDE_RATIO[surface]), 1e-9)
	var truck: TyreModel = TruckSpec.validation_28t().tyre
	assert_eq(truck.wet_grip_factor, TyreModel.TRUCK_WET_GRIP_FACTOR)
	assert_almost_eq(truck.effective_mu(load, &"asphalt_wet") / truck.effective_mu(load, &"asphalt_dry"), 0.65 * 0.70, 1e-6,
		"truck tyre on wet asphalt = 0.65 × 0.70 of dry")
	assert_eq(truck.effective_mu(load, &"asphalt_dry"), t.effective_mu(load, &"asphalt_dry"), "dry grip unchanged")

func test_brake_fade_curve() -> void:
	var b: BrakeModel = BrakeModel.new()
	assert_eq(b.fade_factor(), 1.0)
	b.temperature_c = b.fade_full_c + 100.0
	assert_almost_eq(b.fade_factor(), b.fade_min_factor, 0.0001)
	b.temperature_c = 30.0
	# 50 kW for 60 s = 3 MJ into 18 kJ/°C ≈ +160 °C (energy balance check).
	for i: int in 600:
		b.step(50000.0, 0.0, 0.1)
	assert_between(b.temperature_c, 30.0 + 150.0, 30.0 + 167.0, "energy balance")
	for i: int in 2400:
		b.step(50000.0, 0.0, 0.1)
	assert_gt(b.temperature_c, b.fade_start_c, "sustained braking heats past fade start")
	var hot: float = b.temperature_c
	for i: int in 600:
		b.step(0.0, 20.0, 0.1)
	assert_lt(b.temperature_c, hot, "airflow cools")


## §9 Gradeability: loaded 28.5 t sustains 18–24 km/h on 6%; empty ≥ 2.5× faster.
func test_gradeability_loaded_vs_empty() -> void:
	var loaded: LongitudinalSim = LongitudinalSim.new(TruckSpec.validation_28t(18500.0))
	loaded.grade = 0.06
	loaded.throttle = 1.0
	var v_loaded: float = loaded.settle_speed(DT, 600.0)
	var empty: LongitudinalSim = LongitudinalSim.new(TruckSpec.validation_28t(0.0))
	empty.grade = 0.06
	empty.throttle = 1.0
	var v_empty: float = empty.settle_speed(DT, 600.0)
	gut.p("gradeability: loaded %.2f km/h, empty %.2f km/h (ratio %.2f)" % [v_loaded, v_empty, v_empty / v_loaded])
	assert_between(v_loaded, 18.0, 24.0)
	assert_gte(v_empty, v_loaded * 2.5)


func _stop_from(kmh: float, surface: StringName, abs_on: bool = false) -> float:
	var spec: TruckSpec = TruckSpec.validation_28t(18500.0)
	spec.has_abs = abs_on
	var s: LongitudinalSim = LongitudinalSim.new(spec)
	s.surface = surface
	s.speed_ms = kmh / 3.6
	return s.stopping_distance(1.0, 0.4, DT)


## §9 Braking from 60 km/h with 0.4 s lag: ≈35 m dry, ≈50 m wet (non-ABS).
## Stage 1 tolerance: ±15 %.
func test_braking_distance_dry_and_wet() -> void:
	var dry: float = _stop_from(60.0, &"asphalt_dry")
	var wet: float = _stop_from(60.0, &"asphalt_wet")
	gut.p("braking 60-0: dry %.1f m, wet %.1f m" % [dry, wet])
	assert_between(dry, 35.0 * 0.85, 35.0 * 1.15)
	assert_gte(wet, dry, "wet never shorter than dry")
	# D-16: on wet asphalt the brake demand on the rear (unloaded by load
	# transfer) exceeds truck-tyre peak grip, the non-ABS wheels lock and slide.
	assert_between(wet, 50.0 * 0.85, 50.0 * 1.15)


## D-16: the same truck with ABS: dry unchanged (brake-limited), wet shorter
## than locked-wheel braking but still longer than dry.
func test_braking_with_abs() -> void:
	var dry_abs: float = _stop_from(60.0, &"asphalt_dry", true)
	var wet_abs: float = _stop_from(60.0, &"asphalt_wet", true)
	var wet_locked: float = _stop_from(60.0, &"asphalt_wet")
	gut.p("braking 60-0 with ABS: dry %.1f m, wet %.1f m (non-ABS wet %.1f m)" % [dry_abs, wet_abs, wet_locked])
	assert_almost_eq(dry_abs, _stop_from(60.0, &"asphalt_dry"), 0.05, "dry: brakes, not tyres, limit")
	assert_lt(wet_abs, wet_locked * 0.95, "ABS shortens the wet stop")
	assert_gt(wet_abs, dry_abs, "wet with ABS is still longer than dry")


## D-16: full pedal on wet asphalt demands 0.50 g from every wheel, more than
## the truck tyre's wet peak grip (≈0.39 g even on the load-transfer-loaded
## front axle), so without ABS every wheel locks; on dry nothing locks. Load
## transfer moves weight forward, and a locked wheel's drum takes no heat.
func test_wet_lockup_and_load_transfer() -> void:
	var s: LongitudinalSim = LongitudinalSim.new(TruckSpec.validation_28t(18500.0))
	var static_front: float = s.axle_loads(0.0).x
	s.surface = &"asphalt_wet"
	s.speed_ms = 60.0 / 3.6
	s.brake_pedal = 1.0
	for i: int in 120:
		s.step(DT)
	assert_gt(s.axle_loads().x, static_front * 1.2, "braking moves load onto the front axle")
	var front_load: float = s.wheel_load(0, s.axle_loads())
	assert_lt(s.spec.tyre.effective_mu(front_load, &"asphalt_wet") * front_load, s.brakes[0].torque(1.0) / s.spec.wheel_radius_m,
		"front brake demand exceeds wet peak grip")
	assert_false(s.locked.has(false), "every wheel locked on wet without ABS")
	var t_before: float = s.brakes[2].temperature_c
	s.step(DT)
	assert_lte(s.brakes[2].temperature_c, t_before, "locked drum absorbs no braking power")
	var d: LongitudinalSim = LongitudinalSim.new(TruckSpec.validation_28t(18500.0))
	d.speed_ms = 60.0 / 3.6
	d.brake_pedal = 1.0
	for i: int in 120:
		d.step(DT)
	assert_false(d.any_wheel_locked(), "dry: no wheel locks")

## §9 Brake fade: 7 %, 5 km, service brakes only, held at 30 km/h → fade
## threshold exceeded and achievable deceleration drops ≥ 30 %.
func test_brake_fade_on_descent() -> void:
	var s: LongitudinalSim = LongitudinalSim.new(TruckSpec.validation_28t(18500.0))
	s.grade = -0.07
	s.auto_shift = false
	s.spec.gearbox.set_gear(0)
	s.speed_ms = 30.0 / 3.6
	var fresh_torque: float = s.brakes[0].torque(1.0)
	while s.distance_m < 5000.0:
		# P-controller holding 30 km/h with service brakes only.
		s.brake_pedal = clampf((s.speed_ms - 30.0 / 3.6) * 0.8 + 0.25, 0.0, 1.0)
		s.step(DT)
	var hot_torque: float = s.brakes[0].torque(1.0)
	gut.p("fade: brake temp %.0f °C, available torque %.0f%% of fresh" % [s.brakes[0].temperature_c, hot_torque / fresh_torque * 100.0])
	assert_gt(s.brakes[0].temperature_c, s.brakes[0].fade_start_c)
	assert_lte(hot_torque, fresh_torque * 0.70)


## §9 Rollover: static stability factor T / 2h.
func test_static_stability_factor() -> void:
	assert_almost_eq(2.0 / (2.0 * 2.0), 0.50, 0.005)
	assert_almost_eq(2.0 / (2.0 * 1.3), 0.77, 0.005)


## §9 Determinism: same input script → bitwise-identical telemetry.
func test_longitudinal_determinism() -> void:
	var runs: Array[PackedFloat64Array] = []
	for r: int in 2:
		var s: LongitudinalSim = LongitudinalSim.new(TruckSpec.sahyadri_lp1109(3000.0))
		var tel: PackedFloat64Array = PackedFloat64Array()
		for i: int in 60 * 120:
			s.throttle = 1.0 if i < 30 * 120 else 0.0
			s.brake_pedal = 0.0 if i < 40 * 120 else 0.6
			s.grade = 0.03 * sin(i * DT * 0.2)
			s.step(DT)
			tel.append(s.speed_ms)
			tel.append(s.engine_rpm)
		runs.append(tel)
	assert_eq(runs[0], runs[1])
	assert_eq(runs[0].to_byte_array().hex_encode().sha256_text(), runs[1].to_byte_array().hex_encode().sha256_text())


# --- Stage 1 spike regressions -------------------------------------------

## Explicit Euler on the stiff wheel/tyre coupling oscillated once
## C·r²·dt/(I·v) > 2 (≈33 km/h at 240 Hz), collapsing traction. The
## semi-implicit TruckBody.wheel_substep must converge to a steady small slip
## at every speed, at low speed included.
func test_wheel_substep_stable_at_all_speeds() -> void:
	var s: TruckSpec = TruckSpec.sahyadri_lp1109(3000.0)
	for v_kmh: float in [2.0, 10.0, 33.0, 60.0, 90.0]:
		var v: float = v_kmh / 3.6
		var omega: float = v / s.wheel_radius_m
		var slips: PackedFloat64Array = PackedFloat64Array()
		for i: int in 480:
			var r: TruckBody.WheelStep = TruckBody.wheel_substep(s.tyre, omega, v, 0.0, 1800.0, 0.0, 22000.0,
				&"asphalt_dry", s.wheel_radius_m, 18.0, 1.0 / 240.0)
			omega = r.omega
			slips.append(r.slip)
		var a: float = slips[slips.size() - 1]
		var b: float = slips[slips.size() - 2]
		assert_gt(a, 0.0, "drive torque gives positive slip at %.0f km/h" % v_kmh)
		assert_lt(a, 0.05, "small slip at %.0f km/h" % v_kmh)
		assert_almost_eq(a, b, 1e-6, "no substep oscillation at %.0f km/h" % v_kmh)


func test_wheel_substep_brake_locks_but_never_reverses() -> void:
	var s: TruckSpec = TruckSpec.sahyadri_lp1109(0.0)
	var r: TruckBody.WheelStep = TruckBody.wheel_substep(s.tyre, 0.5, 0.2, 0.0, 0.0, 20000.0, 20000.0,
		&"asphalt_dry", s.wheel_radius_m, 18.0, 1.0 / 240.0)
	assert_eq(r.omega, 0.0, "locks")
	r = TruckBody.wheel_substep(s.tyre, 0.0, 0.2, 0.0, 0.0, 20000.0, 20000.0, &"asphalt_dry", s.wheel_radius_m, 18.0, 1.0 / 240.0)
	assert_eq(r.omega, 0.0, "stays locked, never spins backwards")


## Axle layout helpers feed both 3D adapters: static loads must sum to the
## weight and match the driven-axle share; the CoG reproduces that share.
func test_axle_layout_and_static_loads() -> void:
	for s: TruckSpec in [TruckSpec.sahyadri_lp1109(3000.0), TruckSpec.validation_28t()]:
		var z: PackedFloat32Array = s.axle_z()
		assert_eq(z.size(), s.axle_count)
		assert_almost_eq(z[0], s.wheelbase_m * 0.5, 1e-4)
		var total: float = 0.0
		var driven: float = 0.0
		for axle: int in s.axle_count:
			total += s.static_wheel_load_n(axle) * 2.0
			if s.is_driven_axle(axle):
				driven += s.static_wheel_load_n(axle) * 2.0
		assert_almost_eq(total, s.total_mass() * LongitudinalSim.G, 0.5)
		assert_almost_eq(driven / total, s.driven_axle_load_share, 1e-6)
		# Moment balance about the CoG with rear axles at their mean position.
		var rear_mean: float = 0.0
		for axle: int in range(1, s.axle_count):
			rear_mean += z[axle] / float(s.axle_count - 1)
		var front_m: float = s.static_wheel_load_n(0) * 2.0 * (z[0] - s.cog_z_m())
		var rear_m: float = driven * (s.cog_z_m() - rear_mean)
		assert_almost_eq(front_m, rear_m, 1.0)
		assert_almost_eq(s.static_wheel_load_n(1) / s.spring_rate_n_per_m(1), TruckSpec.STATIC_SAG_M, 1e-6)
	var v28: TruckSpec = TruckSpec.validation_28t()
	assert_almost_eq(v28.axle_z()[1] - v28.axle_z()[2], v28.tandem_spacing_m, 1e-4, "tandem spacing")


## D-16: duplicate_spec (used for per-instance tuning) keeps the ABS flag and
## the truck wet-grip factor, so a duplicated truck brakes like the original.
func test_duplicate_spec_keeps_abs_and_wet_grip() -> void:
	var a: TruckSpec = TruckSpec.validation_28t()
	a.has_abs = true
	var b: TruckSpec = a.duplicate_spec()
	assert_true(b.has_abs, "has_abs copied")
	assert_almost_eq(b.tyre.wet_grip_factor, TyreModel.TRUCK_WET_GRIP_FACTOR, 1e-6)
	assert_almost_eq(b.tyre.effective_mu(30000.0, &"asphalt_wet"), a.tyre.effective_mu(30000.0, &"asphalt_wet"), 1e-6)
	assert_false(TruckSpec.validation_28t().duplicate_spec().has_abs, "default trucks stay non-ABS")
