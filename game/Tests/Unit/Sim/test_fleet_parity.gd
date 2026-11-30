extends GutTest
## Macro ↔ physical parity (testing-strategy §3, Stage 5 acceptance): the
## RouteModel leg the fleet simulation uses must match a time-stepped
## physical autopilot drive (PhysicalTrip: engine torque curve, gearbox,
## rolling resistance, aero, grade, BSFC fuel) within time ±10 % and diesel
## ±8 %, empty and at full legal payload, rigid ICV and HCV, on a plains
## route and a ghat route.

const TIME_TOL: float = 0.10
const FUEL_TOL: float = 0.08
const ROUTES: Array = [[&"dharashiv", &"solapur"], [&"pune", &"bhiwandi"]]
const MODELS: Array[StringName] = [&"lp1109", &"signa_3523"]


func test_macro_matches_physical_autopilot() -> void:
	var cat: TruckCatalog = TruckCatalog.shared()
	var worst_t: float = 0.0
	var worst_f: float = 0.0
	for pair: Array in ROUTES:
		var r: RoadRoute = ContractRoutes.route(pair[0], pair[1])
		assert_true(r != null and r.found, "route %s-%s" % pair)
		for model: StringName in MODELS:
			var t: FleetTruck = FleetTruck.new()
			t.model = model
			var bodies: Array = cat.truck_data(model).get("bodies", [])
			t.body_id = &"open_highside" if bodies.has("open_highside") else StringName(bodies[0])
			var full: float = t.build_spec(cat).max_payload_kg()
			for payload: float in [0.0, full]:
				var macro: Dictionary = RouteModel.leg(r, t.build_spec(cat, payload))
				var phys: Dictionary = PhysicalTrip.run(r, t.build_spec(cat, payload))
				var dt: float = float(macro["drive_s"]) / float(phys["drive_s"]) - 1.0
				var df: float = float(macro["fuel_l"]) / float(phys["fuel_l"]) - 1.0
				var label: String = "%s-%s %s %d kg: time %+.3f fuel %+.3f" % [pair[0], pair[1], model, roundi(payload), dt, df]
				gut.p(label)
				assert_lt(absf(dt), TIME_TOL, label)
				assert_lt(absf(df), FUEL_TOL, label)
				worst_t = maxf(worst_t, absf(dt))
				worst_f = maxf(worst_f, absf(df))
	gut.p("parity worst: time %.3f fuel %.3f" % [worst_t, worst_f])


func test_fleet_trip_uses_the_validated_leg() -> void:
	var w: SimWorld = FleetFixture.company()
	var t: FleetTruck = FleetFixture.add_truck(w, &"lp1109", &"dharashiv")
	var d: Driver = FleetFixture.add_driver(w, t, 6)
	d.fuel_eff = 0.5
	d.driving = 0.5
	var l: Dictionary = FleetSim.make_leg(w, t, &"dharashiv", &"solapur", FleetTrip.LEG_LOADED, 6000.0)
	var m: Dictionary = RouteModel.leg_for(t, &"dharashiv", &"solapur", 6000.0)
	var cf: Dictionary = BusinessData.shared().fleet()
	# The fleet leg is the free-flow validated leg plus the macro traffic allowance.
	assert_almost_eq(float(l["drive_s"]), float(m["drive_s"]) * float(cf["time_traffic_mul"]), 1.0)
	assert_almost_eq(float(l["fuel_l"]), float(m["fuel_l"]) * float(cf["fuel_traffic_mul"]), 0.05)
	assert_between(float(cf["time_traffic_mul"]), 1.0, 1.25, "traffic allowance stays modest")
