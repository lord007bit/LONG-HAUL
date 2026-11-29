class_name TruckSpec
extends RefCounted
## Data for one truck configuration. Display names are String IDs.
## Values marked (cal) are calibration estimates, not manufacturer data
## (all OEMs are fictional, assumption A-3).

var id: StringName
var name_key: StringName
var kerb_mass_kg: float
var payload_kg: float
var wheelbase_m: float
var track_m: float
var cog_height_m: float
var wheel_radius_m: float
var drag_cda_m2: float
var axle_count: int
var engine: EngineModel
var gearbox: GearboxModel
var tyre: TyreModel
var brake_torque_per_wheel_nm: float
var driven_axle_load_share: float     # fraction of weight on driven axle(s)
var tandem_spacing_m: float = 1.35    # between rear axles of a tandem (cal)
## Anti-lock brakes. Without ABS a wheel whose brake demand exceeds peak grip
## locks and slides at TyreModel.sliding_mu (D-16). The Stage 1 prototype
## trucks are non-ABS; ABS is a per-truck option for later stages.
var has_abs: bool = false
## Mean braking friction an ABS holds, as a fraction of peak (cal): the
## controller cycles just below the peak slip.
const ABS_EFFICIENCY: float = 0.95

## Suspension sizing: every wheel-end sags STATIC_SAG_M under its static load,
## damped at SUSPENSION_ZETA of critical (cal). Keeps the body level for any
## mass/axle layout instead of hand-tuned per-truck spring constants.
const STATIC_SAG_M: float = 0.07
const SUSPENSION_ZETA: float = 0.5


func total_mass() -> float:
	return kerb_mass_kg + payload_kg


## Axle positions along +Z (forward), origin at mid-wheelbase. Axle 0 is the
## steered front axle; the rest are driven rear axles (a tandem when > 1),
## centred `wheelbase_m` behind the front axle. Forward-most first.
func axle_z() -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array([wheelbase_m * 0.5])
	var rear_n: int = axle_count - 1
	for i: int in rear_n:
		out.append(-wheelbase_m * 0.5 - (float(i) - float(rear_n - 1) * 0.5) * tandem_spacing_m)
	return out


func is_driven_axle(axle: int) -> bool:
	return axle > 0


func wheel_end_count() -> int:
	return axle_count * 2


## Centre-of-gravity Z that gives the static driven-axle load share.
func cog_z_m() -> float:
	return wheelbase_m * 0.5 - driven_axle_load_share * wheelbase_m


func static_wheel_load_n(axle: int) -> float:
	var w: float = total_mass() * LongitudinalSim.G
	if axle == 0:
		return w * (1.0 - driven_axle_load_share) * 0.5
	return w * driven_axle_load_share / float((axle_count - 1) * 2)


func spring_rate_n_per_m(axle: int) -> float:
	return static_wheel_load_n(axle) / STATIC_SAG_M


func damper_rate_ns_per_m(axle: int) -> float:
	var corner_mass: float = static_wheel_load_n(axle) / LongitudinalSim.G
	return 2.0 * SUSPENSION_ZETA * sqrt(spring_rate_n_per_m(axle) * corner_mass)


func duplicate_spec() -> TruckSpec:
	var s: TruckSpec = TruckSpec.new()
	for p: Dictionary in get_property_list():
		if p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			s.set(p["name"], get(p["name"]))
	return s


## Starter truck "Sahyadri LP 1109" (vehicles-physics §2): N2B ICV 4×2, 11.0 t GVW,
## 3.8 L, 92 kW, 390 N·m, 5-speed manual. Ratios and curve are (cal).
static func sahyadri_lp1109(payload_kg_value: float = 0.0) -> TruckSpec:
	var s: TruckSpec = TruckSpec.new()
	s.id = &"veh.sahyadri.lp1109"
	s.name_key = &"VEH_SAHYADRI_LP1109_NAME"
	s.kerb_mass_kg = 4600.0
	s.payload_kg = payload_kg_value
	s.wheelbase_m = 4.2
	s.track_m = 1.9
	s.cog_height_m = 1.1
	s.wheel_radius_m = 0.49
	s.drag_cda_m2 = 4.5
	s.axle_count = 2
	# Peak 390 N·m at 1400-1800 rpm; ~92 kW at 2400 rpm (366 N·m × 2400 rpm).
	s.engine = EngineModel.new(
		PackedFloat32Array([700.0, 1000.0, 1400.0, 1800.0, 2400.0, 2800.0]),
		PackedFloat32Array([250.0, 330.0, 390.0, 390.0, 366.0, 300.0]),
		700.0, 2800.0, 55.0, 1.0)
	s.gearbox = GearboxModel.new(PackedFloat32Array([7.2, 4.1, 2.4, 1.5, 1.0]), 6.8, 5.29, 0.88)
	s.tyre = TyreModel.new()
	s.tyre.load_nominal_n = 22000.0
	s.tyre.wet_grip_factor = TyreModel.TRUCK_WET_GRIP_FACTOR
	s.brake_torque_per_wheel_nm = 6500.0
	s.driven_axle_load_share = 0.62
	return s


## Validation truck from vehicles-physics §9: 130 kW, drivetrain η 0.85,
## Crr 0.007, used for the gradeability acceptance test.
static func validation_28t(payload_kg_value: float = 18500.0) -> TruckSpec:
	var s: TruckSpec = TruckSpec.new()
	s.id = &"veh.validation.28t"
	s.name_key = &"VEH_VALIDATION_28T_NAME"
	s.kerb_mass_kg = 10000.0
	s.payload_kg = payload_kg_value
	s.wheelbase_m = 5.2
	s.track_m = 2.0
	s.cog_height_m = 1.6
	s.wheel_radius_m = 0.52
	s.drag_cda_m2 = 6.0
	s.axle_count = 3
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
	s.driven_axle_load_share = 0.70
	return s
