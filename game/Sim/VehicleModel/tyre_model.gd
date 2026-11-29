class_name TyreModel
extends RefCounted
## Simplified Pacejka "Magic Formula" with load sensitivity, a friction
## ellipse for combined slip (vehicles-physics §3.4) and a falling branch to
## locked-wheel (sliding) friction. Parameters are (cal).

## Peak-friction scale per surface for a passenger-car reference tyre
## (dry asphalt 0.8-0.9 peak, wet asphalt 0.5-0.7: Wong, Theory of Ground
## Vehicles, Table 1.3 as reproduced by hpwizard.com/tire-friction-coefficient).
const SURFACE_MU: Dictionary = {
	&"asphalt_dry": 1.00, &"concrete_dry": 0.95, &"asphalt_worn": 0.85, &"asphalt_wet": 0.65,
	&"gravel": 0.60, &"earth_dry": 0.55, &"mud": 0.30, &"oil": 0.25,
}
## Surfaces with a water film. Heavy-truck tyres lose more grip there than the
## reference tyre; see wet_grip_factor (decision D-16).
const WET_SURFACES: Dictionary = {&"asphalt_wet": true}
## Locked-wheel (sliding) friction as a fraction of peak friction, reached at
## 100 % slip. Dry 1/1.13 and wet 1/1.30: ABS raised the measured braking
## friction coefficient by 13 % (dry) and 30 % (wet) over locked wheels
## (Sustainability 2023, 15(8), 6945). Gravel/earth from the Wong peak/sliding
## pairs (0.60/0.55, 0.68/0.65). Mud and oil (cal).
const SURFACE_SLIDE_RATIO: Dictionary = {
	&"asphalt_dry": 0.885, &"concrete_dry": 0.885, &"asphalt_worn": 0.885, &"asphalt_wet": 0.77,
	&"gravel": 0.92, &"earth_dry": 0.95, &"mud": 0.77, &"oil": 0.77,
}
const DEFAULT_SLIDE_RATIO: float = 0.885
## Heavy-truck tyres deliver about 70 % of passenger-car friction on wet
## pavement (Harwood 1993, cited in highway geometric-design studies; the
## UNECE wet-grip-of-worn-tyres study WT-35-02 reports "about half"). 0.70 is
## the less severe end of that range (D-16).
const TRUCK_WET_GRIP_FACTOR: float = 0.70

var b_long: float = 10.0
var c_long: float = 1.65
var e_long: float = 0.97
var b_lat: float = 8.0
var c_lat: float = 1.3
var e_lat: float = -1.0
## Combined-slip weighting (G_yk, G_xa) shape factors (cal; Pacejka §4.3.2
## typical truck-tyre range B 6-10, C ~1).
const COMBINED_B_LAT: float = 8.0
const COMBINED_B_LONG: float = 8.0
const COMBINED_C: float = 1.0

var mu_peak: float = 0.9
var load_nominal_n: float = 25000.0
var load_sensitivity: float = 0.08   # mu drop per +100% load over nominal
var rolling_resistance: float = 0.007
## Multiplies peak grip on WET_SURFACES. 1.0 = passenger-car reference tyre;
## truck specs use TRUCK_WET_GRIP_FACTOR.
var wet_grip_factor: float = 1.0
var tyre_type: StringName = &"reference"
## Off-road tread: extra peak grip on loose surfaces (multiplier, cal).
var loose_surface_bonus: float = 1.0
## Lateral relaxation length (m): slip angle builds over this rolled
## distance, so a parked or crawling truck does not jitter (§3.4).
var relaxation_length_m: float = 0.6
const LOOSE_SURFACES: Dictionary = {&"gravel": true, &"earth_dry": true, &"mud": true}
var _peak_slip_key: Vector3 = Vector3(-1.0, -1.0, -1.0)
var _peak_slip: float = 1.0


static func magic(x: float, b: float, c: float, e: float) -> float:
	var bx: float = b * x
	return sin(c * atan(bx - e * (bx - atan(bx))))


func surface_factor(surface: StringName) -> float:
	var s: float = SURFACE_MU.get(surface, 1.0)
	if WET_SURFACES.has(surface):
		s *= wet_grip_factor
	if LOOSE_SURFACES.has(surface):
		s *= loose_surface_bonus
	return s


## Tyre presets per construction (vehicles-physics §3.4, cal). Every truck
## tyre carries the D-16 heavy-truck wet-grip factor.
static func preset(kind: StringName) -> TyreModel:
	var t: TyreModel = TyreModel.new()
	t.tyre_type = kind
	t.wet_grip_factor = TRUCK_WET_GRIP_FACTOR
	match kind:
		&"bias":
			t.mu_peak = 0.85
			t.b_long = 8.5
			t.b_lat = 6.5
			t.load_sensitivity = 0.10
			t.rolling_resistance = 0.0095
			t.relaxation_length_m = 0.8
		&"radial_highway":
			t.mu_peak = 0.90
			t.b_long = 10.0
			t.b_lat = 8.0
			t.rolling_resistance = 0.0065
		&"radial_mixed":
			t.mu_peak = 0.88
			t.b_long = 9.5
			t.b_lat = 7.5
			t.rolling_resistance = 0.0075
			t.loose_surface_bonus = 1.05
		&"offroad":
			t.mu_peak = 0.86
			t.b_long = 9.0
			t.b_lat = 7.0
			t.rolling_resistance = 0.009
			t.loose_surface_bonus = 1.18
		_:
			pass
	return t


func copy() -> TyreModel:
	var t: TyreModel = TyreModel.new()
	for p: Dictionary in get_property_list():
		if p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE and not String(p["name"]).begins_with("_"):
			t.set(p["name"], get(p["name"]))
	return t


## Relaxation-length lag of the slip angle: exact first-order step over the
## distance rolled this step (stable at any speed, frozen at standstill).
func relax_slip_angle(state: float, target: float, speed_ms: float, dt: float) -> float:
	if relaxation_length_m <= 0.0:
		return target
	return lerpf(state, target, 1.0 - exp(-absf(speed_ms) * dt / relaxation_length_m))


## Peak friction coefficient at this wheel load on this surface.
func effective_mu(load_n: float, surface: StringName) -> float:
	var over: float = maxf(load_n / load_nominal_n - 1.0, 0.0)
	return maxf(mu_peak * (1.0 - load_sensitivity * over), 0.05) * surface_factor(surface)


## Locked-wheel (100 % slip) friction coefficient.
func sliding_mu(load_n: float, surface: StringName) -> float:
	return effective_mu(load_n, surface) * float(SURFACE_SLIDE_RATIO.get(surface, DEFAULT_SLIDE_RATIO))


## Slip ratio at which the longitudinal Magic Formula peaks: solves
## C·atan(Bx − E(Bx − atan Bx)) = π/2 by bisection (the inner term grows
## monotonically for E < 1). Cached per (B, C, E).
func peak_slip() -> float:
	var key: Vector3 = Vector3(b_long, c_long, e_long)
	if key == _peak_slip_key:
		return _peak_slip
	_peak_slip_key = key
	_peak_slip = 1.0
	if c_long > 1.0 and e_long < 1.0:
		var target: float = tan(PI / (2.0 * c_long))
		var lo: float = 0.0
		var hi: float = 1.0
		if (1.0 - e_long) * b_long + e_long * atan(b_long) >= target:
			for _i: int in 40:
				var mid: float = (lo + hi) * 0.5
				var bx: float = b_long * mid
				if (1.0 - e_long) * bx + e_long * atan(bx) < target:
					lo = mid
				else:
					hi = mid
			_peak_slip = hi
	return _peak_slip


## Falling branch: 1 up to the peak slip, then linear to the surface's
## sliding ratio at 100 % slip (locked wheel / wheel spinning on the spot).
func slide_blend(abs_slip: float, surface: StringName) -> float:
	var sp: float = peak_slip()
	if abs_slip <= sp or sp >= 1.0:
		return 1.0
	var t: float = clampf((abs_slip - sp) / (1.0 - sp), 0.0, 1.0)
	return lerpf(1.0, float(SURFACE_SLIDE_RATIO.get(surface, DEFAULT_SLIDE_RATIO)), t)


## Longitudinal force (N) from slip ratio, lateral force from slip angle (rad).
## Combined slip is limited by a friction ellipse.
func forces(slip_ratio: float, slip_angle: float, load_n: float, surface: StringName) -> Vector2:
	if load_n <= 0.0:
		return Vector2.ZERO
	var d: float = effective_mu(load_n, surface) * load_n
	var fx: float = d * magic(slip_ratio, b_long, c_long, e_long) * slide_blend(absf(slip_ratio), surface)
	var fy: float = -d * magic(slip_angle, b_lat, c_lat, e_lat)
	# Combined slip (Pacejka, Tire and Vehicle Dynamics §4.3.2 weighting
	# functions): longitudinal slip erodes cornering force and slip angle
	# erodes braking/traction force. A locked wheel keeps only ~12 % of its
	# cornering force, which is what lets a locked drive axle jackknife a
	# semi. Pure-slip forces are unchanged (G = 1 when the other slip is 0).
	fy *= cos(COMBINED_C * atan(COMBINED_B_LAT * slip_ratio))
	fx *= cos(COMBINED_C * atan(COMBINED_B_LONG * slip_angle))
	var mag: float = sqrt(fx * fx + fy * fy)
	if mag > d:
		var k: float = d / mag
		fx *= k
		fy *= k
	return Vector2(fx, fy)


func rolling_force(load_n: float) -> float:
	return rolling_resistance * maxf(load_n, 0.0)
