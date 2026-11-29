class_name TruckSpec
extends RefCounted
## Data for one truck configuration (vehicles-physics §2-§3). Display names
## are String IDs. Built from res://Data/Vehicles/trucks.json by TruckCatalog
## (production roster) or by the two legacy factories below (Stage 1
## validation rig and its tests). Values marked (cal) are calibration
## estimates, not manufacturer data (all OEMs are fictional, assumption A-3).
##
## Body frame: +Z forward (cab), +X left, +Y up. The origin is at
## mid-wheelbase, where the wheelbase runs from the first axle to the
## load-weighted centroid of the non-steered axles at GVW (the "theoretical
## wheelbase" of a multi-axle rigid). Any axle layout is supported: several
## steered axles (twin steer 8x2 / 10x2), driven or non-driven rear axles
## (6x2 tag, 6x4 tandem drive), lift axles and balance-beam bogies.

## Mean braking friction an ABS holds, as a fraction of peak (cal): the
## controller cycles just below the peak slip.
const ABS_EFFICIENCY: float = 0.95
## Suspension sizing: every wheel-end sags STATIC_SAG_M under its static load,
## damped at SUSPENSION_ZETA of critical (cal). Keeps the body level for any
## mass/axle layout instead of hand-tuned per-truck spring constants.
const STATIC_SAG_M: float = 0.07
const SUSPENSION_ZETA: float = 0.5
## Cargo centre of gravity above the deck when the load height is unknown.
const DEFAULT_CARGO_COG_ABOVE_DECK_M: float = 0.6
const LEGACY_STEER_MAX_RAD: float = 0.6


## One axle. Loads are axle totals (both wheel-ends) in kg.
class AxleSpec:
	extends RefCounted
	var offset_m: float = 0.0          # behind the first axle
	var steered: bool = false
	var driven: bool = false
	var dual: bool = false             # twin tyres (simulated as one wide wheel)
	var track_m: float = 1.9           # centre-to-centre of the wheel (pairs)
	var suspension: StringName = &"leaf"
	var bogie: int = -1                # balance-beam group (-1 = none)
	var liftable: bool = false
	var kerb_load_kg: float = 0.0
	var gvw_load_kg: float = 0.0

	func copy() -> AxleSpec:
		var a: AxleSpec = AxleSpec.new()
		a.offset_m = offset_m
		a.steered = steered
		a.driven = driven
		a.dual = dual
		a.track_m = track_m
		a.suspension = suspension
		a.bogie = bogie
		a.liftable = liftable
		a.kerb_load_kg = kerb_load_kg
		a.gvw_load_kg = gvw_load_kg
		return a


var id: StringName
var name_key: StringName
var oem_key: StringName
var role_key: StringName
var vehicle_class: StringName = &"N3B"
var config: StringName = &"4x2"
var trade_wheels: int = 6
var kerb_mass_kg: float
var payload_kg: float
var gvw_kg: float = 0.0
var gcw_kg: float = 0.0
var axles: Array[AxleSpec] = []
var wheel_radius_m: float
var tyre_width_m: float = 0.295
var drag_cda_m2: float
var engine: EngineModel
var gearbox: GearboxModel
var tyre: TyreModel
var brake_torque_per_wheel_nm: float
## Per-axle brake torque per wheel-end; empty = brake_torque_per_wheel_nm on
## every wheel-end (legacy rigs).
var brake_torque_by_axle: PackedFloat32Array = PackedFloat32Array()
## Rear load-sensing valve: non-steered axle brake torque scales with that
## axle's load (empty trucks do not over-brake the rear).
var brake_lsv: bool = false
var brake_system: StringName = &"air"       # air | hydraulic
var tandem_spacing_m: float = 1.35          # legacy layouts only (cal)
## Anti-lock brakes. Without ABS a wheel whose brake demand exceeds peak grip
## locks and slides at TyreModel.sliding_mu (D-16).
var has_abs: bool = false
var abs_from_year: int = 2016
var exhaust_brake_nm: float = 0.0
var retarder_type: StringName = &"none"     # none | hydraulic
var retarder_max_nm: float = 0.0            # at the propeller shaft
var retarder_stages: int = 3
var inter_axle_diff: bool = false
var hub_reduction: bool = false
var has_diff_lock: bool = false
var gearbox_type: StringName = &"manual"    # manual | amt
var shift_time_s: float = 0.8
var turbo: bool = false
var turbo_lag_s: float = 0.0
var bsfc_min_g_kwh: float = 210.0
var fuel_tank_l: float = 200.0
var turning_circle_m: float = 0.0           # kerb-to-kerb diameter; 0 = legacy
# Real-world dimensions (m) for colliders, visuals and legal checks.
var length_m: float = 0.0
var width_m: float = 2.3
var height_m: float = 2.5
var cab_height_m: float = 0.0               # cab roof above ground (overall height may be the body)
var front_overhang_m: float = 1.2
var cab_length_m: float = 1.8
var deck_height_m: float = 1.25
var body_length_m: float = 0.0
var dims_source: String = ""
var kerb_cog_height_m: float = 1.0
var cargo_cog_above_deck_m: float = DEFAULT_CARGO_COG_ABOVE_DECK_M
var fifth_wheel_offset_m: float = -1.0      # behind the first axle; < 0 = rigid
var fifth_wheel_height_m: float = 0.0
var price_new_inr: int = 0
var sold_new: bool = true
var year_intro: int = 2000
var ac_from_year: int = 2025
var dash_type: StringName = &"analogue"
var cab_type: StringName = &"day"
var body_id: StringName = &""
var bodies: Array[StringName] = []
var sound: Dictionary = {}
var seat_offset: Vector3 = Vector3(0.55, 1.85, 0.85)  # right of centre, above ground, behind the front bumper
var _fixed_cog_height: float = -1.0

## Combined CoG height (m above ground). Legacy rigs set it directly.
var cog_height_m: float:
	get:
		if _fixed_cog_height >= 0.0:
			return _fixed_cog_height
		var m: float = total_mass()
		if m <= 0.0:
			return kerb_cog_height_m
		return (kerb_mass_kg * kerb_cog_height_m + payload_kg * (deck_height_m + cargo_cog_above_deck_m)) / m
	set(value):
		_fixed_cog_height = value

var axle_count: int:
	get:
		return axles.size()

## Track of the first axle (rollover SSF uses the narrowest loaded track).
var track_m: float:
	get:
		return axles[0].track_m if not axles.is_empty() else 1.9
	set(value):
		for a: AxleSpec in axles:
			a.track_m = value

## Distance from the first axle to the GVW-load-weighted centroid of the
## non-steered axles.
var wheelbase_m: float:
	get:
		var num: float = 0.0
		var den: float = 0.0
		for a: AxleSpec in axles:
			if not a.steered:
				var w: float = maxf(a.gvw_load_kg, 1.0)
				num += a.offset_m * w
				den += w
		return num / den if den > 0.0 else 0.0

## Fraction of the static weight on driven axles at the current payload.
var driven_axle_load_share: float:
	get:
		var total: float = 0.0
		var driven: float = 0.0
		for i: int in axles.size():
			var l: float = axle_load_kg(i)
			total += l
			if axles[i].driven:
				driven += l
		return driven / total if total > 0.0 else 0.0


func total_mass() -> float:
	return kerb_mass_kg + payload_kg


func is_tractor() -> bool:
	return fifth_wheel_offset_m >= 0.0


## Rigid: legal payload (GVW - kerb). Tractor: the largest kingpin load
## that keeps every axle within its legal load.
func max_payload_kg() -> float:
	if is_tractor():
		return design_kingpin_kg()
	return maxf(gvw_kg - kerb_mass_kg, 0.0)


## Axle positions along +Z (forward), origin at mid-wheelbase. Forward-most first.
func axle_z() -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	var half: float = wheelbase_m * 0.5
	for a: AxleSpec in axles:
		out.append(half - a.offset_m)
	return out


func is_driven_axle(axle: int) -> bool:
	return axles[axle].driven


func is_steered_axle(axle: int) -> bool:
	return axles[axle].steered


func wheel_end_count() -> int:
	return axles.size() * 2


## Fraction of the payload carried by each axle. Rigid trucks distribute it
## like their legal axle loads at GVW; tractors by the fifth-wheel lever.
func payload_share(axle: int) -> float:
	if is_tractor():
		# Kingpin load splits between the front axle and the rear group by the
		# lever about the rear group's (theoretical) axle.
		var rear: float = wheelbase_m
		var lead: float = clampf(rear - fifth_wheel_offset_m, 0.0, rear)
		var front_share: float = lead / rear if rear > 0.0 else 0.0
		if axles[axle].steered:
			return front_share * _steered_weight(axle)
		return (1.0 - front_share) * _rear_weight(axle)
	var num: float = axles[axle].gvw_load_kg - axles[axle].kerb_load_kg
	var den: float = 0.0
	for a: AxleSpec in axles:
		den += a.gvw_load_kg - a.kerb_load_kg
	return num / den if den > 0.0 else 1.0 / float(axles.size())


func _steered_weight(axle: int) -> float:
	var tot: float = 0.0
	for a: AxleSpec in axles:
		if a.steered:
			tot += maxf(a.gvw_load_kg, 1.0)
	return maxf(axles[axle].gvw_load_kg, 1.0) / tot


func _rear_weight(axle: int) -> float:
	var tot: float = 0.0
	for a: AxleSpec in axles:
		if not a.steered:
			tot += maxf(a.gvw_load_kg, 1.0)
	return maxf(axles[axle].gvw_load_kg, 1.0) / tot


## Static axle load (kg, both wheel-ends) at the current payload.
func axle_load_kg(axle: int) -> float:
	return axles[axle].kerb_load_kg + payload_kg * payload_share(axle)


## Centre-of-gravity Z from the static axle loads (moment balance).
func cog_z_m() -> float:
	var z: PackedFloat32Array = axle_z()
	var num: float = 0.0
	var den: float = 0.0
	for i: int in axles.size():
		var l: float = axle_load_kg(i)
		num += l * z[i]
		den += l
	return num / den if den > 0.0 else 0.0


func static_wheel_load_n(axle: int) -> float:
	return axle_load_kg(axle) * LongitudinalSim.G * 0.5


func spring_rate_n_per_m(axle: int) -> float:
	return static_wheel_load_n(axle) / STATIC_SAG_M


func damper_rate_ns_per_m(axle: int) -> float:
	var corner_mass: float = static_wheel_load_n(axle) / LongitudinalSim.G
	return 2.0 * SUSPENSION_ZETA * sqrt(spring_rate_n_per_m(axle) * corner_mass)


## Service brake torque per wheel-end of an axle (before fade), including
## the load-sensing valve on non-steered axles.
func brake_torque_for_axle(axle: int) -> float:
	var t: float = brake_torque_per_wheel_nm if brake_torque_by_axle.is_empty() else brake_torque_by_axle[axle]
	if brake_lsv and not axles[axle].steered and axles[axle].gvw_load_kg > 0.0:
		t *= clampf(axle_load_kg(axle) / axles[axle].gvw_load_kg, 0.4, 1.0)
	return t


## Static stability factor T / 2h (quasi-static rollover threshold in g).
func static_stability_factor() -> float:
	var narrowest: float = INF
	for a: AxleSpec in axles:
		narrowest = minf(narrowest, a.track_m)
	return narrowest / (2.0 * cog_height_m)


## Bicycle-model steer angle at full lock that reproduces the data turning
## circle (outer front wheel path, kerb to kerb). Legacy rigs: 0.6 rad.
func max_steer_rad() -> float:
	if turning_circle_m <= 0.0:
		return LEGACY_STEER_MAX_RAD
	return SteeringModel.scrub_angle_for_circle(turning_circle_m * 0.5, scrub_turn_geometry(), axles[0].track_m)


## Turn-centre position and equivalent wheelbase (SteeringModel) with
## cornering stiffness taken proportional to each axle's legal load (lift
## axles down). Steered axles follow the rig's Ackermann linkage ratio.
func scrub_turn_geometry() -> Vector2:
	var x: PackedFloat32Array = PackedFloat32Array()
	var c: PackedFloat32Array = PackedFloat32Array()
	var k: PackedFloat32Array = PackedFloat32Array()
	var wb: float = wheelbase_m
	for a: AxleSpec in axles:
		x.append(a.offset_m)
		c.append(maxf(a.gvw_load_kg, 1.0))
		k.append((wb - a.offset_m) / wb if a.steered and wb > 0.0 else 0.0)
	return SteeringModel.scrub_turn_geometry(x, c, k)


func duplicate_spec() -> TruckSpec:
	var s: TruckSpec = TruckSpec.new()
	for p: Dictionary in get_property_list():
		if p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE and String(p["name"]) not in ["cog_height_m", "axle_count", "track_m", "wheelbase_m", "driven_axle_load_share"]:
			s.set(p["name"], get(p["name"]))
	s.engine = engine.copy()
	s.gearbox = gearbox.copy()
	s.tyre = tyre.copy()
	var ax: Array[AxleSpec] = []
	for a: AxleSpec in axles:
		ax.append(a.copy())
	s.axles = ax
	s.bodies = bodies.duplicate()
	s.sound = sound.duplicate(true)
	s.brake_torque_by_axle = brake_torque_by_axle.duplicate()
	return s


## Simple layout for the legacy rigs: one steered front axle and
## `axle_count - 1` driven rear axles (a tandem when > 1) centred `wheelbase`
## behind it, with a fixed driven-axle load share at any payload.
func set_legacy_layout(p_axle_count: int, p_wheelbase: float, p_track: float, p_driven_share: float, nominal_gvw: float) -> void:
	axles.clear()
	var rear_n: int = p_axle_count - 1
	var front: AxleSpec = AxleSpec.new()
	front.steered = true
	front.track_m = p_track
	front.kerb_load_kg = kerb_mass_kg * (1.0 - p_driven_share)
	front.gvw_load_kg = nominal_gvw * (1.0 - p_driven_share)
	axles.append(front)
	for i: int in rear_n:
		var a: AxleSpec = AxleSpec.new()
		a.offset_m = p_wheelbase + (float(i) - float(rear_n - 1) * 0.5) * tandem_spacing_m
		a.driven = true
		a.dual = true
		a.track_m = p_track
		a.bogie = 0 if rear_n > 1 else -1
		a.kerb_load_kg = kerb_mass_kg * p_driven_share / float(rear_n)
		a.gvw_load_kg = nominal_gvw * p_driven_share / float(rear_n)
		axles.append(a)
	gvw_kg = nominal_gvw


## Builds a spec from one trucks.json entry (TruckCatalog validates the data).
static func from_dict(d: Dictionary, payload_kg_value: float = 0.0) -> TruckSpec:
	var s: TruckSpec = TruckSpec.new()
	s.id = StringName(d["id"])
	s.name_key = StringName(d["name_key"])
	s.oem_key = StringName(d.get("oem_key", ""))
	s.role_key = StringName(d.get("role_key", ""))
	s.vehicle_class = StringName(d.get("class", "N3B"))
	s.config = StringName(d.get("config", "4x2"))
	s.trade_wheels = int(d.get("trade_wheels", 6))
	s.kerb_mass_kg = float(d["kerb_kg"])
	s.gvw_kg = float(d["gvw_kg"])
	s.gcw_kg = float(d.get("gcw_kg", 0.0))
	s.payload_kg = payload_kg_value
	var dims: Dictionary = d["dims"]
	s.length_m = float(dims["length"])
	s.width_m = float(dims["width"])
	s.height_m = float(dims["height"])
	s.cab_height_m = s.height_m
	s.front_overhang_m = float(dims["front_overhang"])
	s.cab_length_m = float(dims["cab_length"])
	s.deck_height_m = float(dims["deck_height"])
	s.body_length_m = float(dims.get("body_length", 0.0))
	s.dims_source = String(dims.get("src", ""))
	for ad: Dictionary in d["axles"]:
		var a: AxleSpec = AxleSpec.new()
		a.offset_m = float(ad["offset"])
		a.steered = bool(ad["steer"])
		a.driven = bool(ad["drive"])
		a.dual = bool(ad["dual"])
		a.track_m = float(ad["track"])
		a.suspension = StringName(ad.get("susp", "leaf"))
		a.bogie = int(ad.get("bogie", -1))
		a.liftable = bool(ad.get("lift", false))
		a.kerb_load_kg = float(ad["kerb_kg"])
		a.gvw_load_kg = float(ad["gvw_kg"])
		s.axles.append(a)
	if d.has("fifth_wheel"):
		s.fifth_wheel_offset_m = float(d["fifth_wheel"]["offset"])
		s.fifth_wheel_height_m = float(d["fifth_wheel"]["height"])
		s.cargo_cog_above_deck_m = 0.0  # kingpin load acts at the fifth-wheel plate
		s.deck_height_m = s.fifth_wheel_height_m
	s.turning_circle_m = float(d.get("turning_circle_m", 0.0))
	s.kerb_cog_height_m = float(d.get("kerb_cog_h", 1.0))
	s.drag_cda_m2 = float(d.get("cda", 5.0))
	s.inter_axle_diff = bool(d.get("inter_axle_diff", false))
	s.hub_reduction = bool(d.get("hub_reduction", false))
	var e: Dictionary = d["engine"]
	s.engine = EngineModel.new(PackedFloat32Array(e["rpm"]), PackedFloat32Array(e["torque"]), float(e["idle"]),
		float(e["redline"]), float(e["friction_nm"]), float(e["inertia"]))
	s.turbo = bool(e.get("turbo", false))
	s.turbo_lag_s = float(e.get("turbo_lag_s", 0.0))
	s.engine.turbo_lag_s = s.turbo_lag_s
	s.exhaust_brake_nm = float(e.get("exhaust_brake_nm", 0.0))
	s.bsfc_min_g_kwh = float(e.get("bsfc_min_g_kwh", 210.0))
	var g: Dictionary = d["gearbox"]
	s.gearbox = GearboxModel.new(PackedFloat32Array(g["ratios"]), float(g["reverse"]), float(g["final"]), float(g["eff"]))
	s.gearbox_type = StringName(g.get("type", "manual"))
	s.shift_time_s = float(g.get("shift_s", 0.8))
	var t: Dictionary = d["tyre"]
	s.tyre = TyreModel.preset(StringName(t["type"]))
	s.wheel_radius_m = float(t["radius"])
	s.tyre_width_m = float(t.get("width", 0.295))
	var b: Dictionary = d["brakes"]
	s.brake_system = StringName(b.get("system", "air"))
	s.brake_lsv = bool(b.get("lsv", false))
	s.abs_from_year = int(b.get("abs_from_year", 2016))
	s.has_abs = false
	s.has_diff_lock = bool(d.get("diff_lock", s.config.ends_with("x4")))
	s.retarder_type = StringName(b.get("retarder", "none"))
	s.retarder_max_nm = float(b.get("retarder_nm", 0.0))
	# Brake torque per wheel-end sized for a design deceleration at GVW,
	# distributed by legal axle load (brake balance for the laden truck).
	var decel: float = float(b.get("design_decel", 5.0))
	var gvw_mass: float = s.gvw_kg if not s.is_tractor() else s.kerb_mass_kg + s.design_kingpin_kg()
	var bt: PackedFloat32Array = PackedFloat32Array()
	var sum_load: float = 0.0
	for a: AxleSpec in s.axles:
		sum_load += a.gvw_load_kg
	for a: AxleSpec in s.axles:
		bt.append(decel * gvw_mass * s.wheel_radius_m * (a.gvw_load_kg / sum_load) * 0.5)
	s.brake_torque_by_axle = bt
	s.brake_torque_per_wheel_nm = decel * gvw_mass * s.wheel_radius_m / float(s.wheel_end_count())
	# Tyre nominal load: the mean wheel-end load at GVW (a dual pair carries
	# about twice a single, which the rear wheel-ends' higher load reflects).
	s.tyre.load_nominal_n = maxf(gvw_mass * LongitudinalSim.G / float(s.wheel_end_count()), 4000.0)
	s.fuel_tank_l = float(d.get("fuel_tank_l", 200.0))
	s.price_new_inr = int(d.get("price_new_inr", 0))
	s.sold_new = bool(d.get("sold_new", true))
	s.year_intro = int(d.get("year_intro", 2000))
	s.ac_from_year = int(d.get("ac_from_year", 2025))
	s.dash_type = StringName(d.get("dash", "analogue"))
	s.cab_type = StringName(d.get("cab", "day"))
	s.body_id = StringName(d.get("body", ""))
	for bid: Variant in d.get("bodies", []):
		s.bodies.append(StringName(bid))
	s.sound = (d.get("sound", {}) as Dictionary).duplicate(true)
	var seat: Array = d.get("seat", [0.55, 1.85, 0.85])
	s.seat_offset = Vector3(float(seat[0]), float(seat[1]), float(seat[2]))
	return s


## Design kingpin load for a tractor: the largest load for which no axle
## exceeds its legal (GVW) load.
func design_kingpin_kg() -> float:
	var p: float = INF
	for i: int in axles.size():
		var share: float = payload_share(i)
		if share > 1e-6:
			p = minf(p, (axles[i].gvw_load_kg - axles[i].kerb_load_kg) / share)
	return p if p < INF else 0.0


## Starter truck "Sahyadri LP 1109" (vehicles-physics §2): N2B ICV 4×2, 11.0 t
## GVW, 3.8 L, 92 kW, 390 N·m, 5-speed manual, real LPT 1109 dimensions.
## From the data roster (res://Data/Vehicles/trucks.json).
static func sahyadri_lp1109(payload_kg_value: float = 0.0) -> TruckSpec:
	return TruckCatalog.shared().spec(&"lp1109", payload_kg_value)


## Validation truck from vehicles-physics §9: 130 kW, drivetrain η 0.85,
## Crr 0.007, used for the gradeability acceptance test. Not in the roster.
static func validation_28t(payload_kg_value: float = 18500.0) -> TruckSpec:
	var s: TruckSpec = TruckSpec.new()
	s.id = &"veh.validation.28t"
	s.name_key = &"VEH_VALIDATION_28T_NAME"
	s.kerb_mass_kg = 10000.0
	s.payload_kg = payload_kg_value
	s.set_legacy_layout(3, 5.2, 2.0, 0.70, 28500.0)
	s.cog_height_m = 1.6
	s.wheel_radius_m = 0.52
	s.drag_cda_m2 = 6.0
	s.length_m = 9.9
	s.width_m = 2.5
	s.height_m = 3.0
	s.front_overhang_m = 1.4
	s.deck_height_m = 1.4
	# ~130 kW plateau from 1600 to 2200 rpm (776 N·m × 1600 rpm ≈ 130 kW).
	s.engine = EngineModel.new(
		PackedFloat32Array([700.0, 1000.0, 1200.0, 1600.0, 2200.0, 2500.0]),
		PackedFloat32Array([500.0, 800.0, 900.0, 776.0, 564.0, 420.0]),
		700.0, 2500.0, 0.0, 2.0)
	s.gearbox = GearboxModel.new(PackedFloat32Array([9.0, 6.5, 4.8, 3.5, 2.6, 1.9, 1.38, 1.0]), 8.5, 4.9, 0.85)
	s.tyre = TyreModel.new()
	s.tyre.load_nominal_n = 35000.0
	s.tyre.wet_grip_factor = TyreModel.TRUCK_WET_GRIP_FACTOR
	s.brake_torque_per_wheel_nm = 12000.0
	s.exhaust_brake_nm = 350.0
	return s
