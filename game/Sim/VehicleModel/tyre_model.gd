class_name TyreModel
extends RefCounted
## Simplified Pacejka "Magic Formula" with load sensitivity and a friction
## ellipse for combined slip (vehicles-physics §3.4). Parameters are (cal).

const SURFACE_MU: Dictionary = {
	&"asphalt_dry": 1.00, &"concrete_dry": 0.95, &"asphalt_worn": 0.85, &"asphalt_wet": 0.65,
	&"gravel": 0.60, &"earth_dry": 0.55, &"mud": 0.30, &"oil": 0.25,
}

var b_long: float = 10.0
var c_long: float = 1.65
var e_long: float = 0.97
var b_lat: float = 8.0
var c_lat: float = 1.3
var e_lat: float = -1.0
var mu_peak: float = 0.9
var load_nominal_n: float = 25000.0
var load_sensitivity: float = 0.08   # mu drop per +100% load over nominal
var rolling_resistance: float = 0.007


static func magic(x: float, b: float, c: float, e: float) -> float:
	var bx: float = b * x
	return sin(c * atan(bx - e * (bx - atan(bx))))


func effective_mu(load_n: float, surface: StringName) -> float:
	var s: float = SURFACE_MU.get(surface, 1.0)
	var over: float = maxf(load_n / load_nominal_n - 1.0, 0.0)
	return maxf(mu_peak * (1.0 - load_sensitivity * over), 0.05) * s


## Longitudinal force (N) from slip ratio, lateral force from slip angle (rad).
## Combined slip is limited by a friction ellipse.
func forces(slip_ratio: float, slip_angle: float, load_n: float, surface: StringName) -> Vector2:
	if load_n <= 0.0:
		return Vector2.ZERO
	var d: float = effective_mu(load_n, surface) * load_n
	var fx: float = d * magic(slip_ratio, b_long, c_long, e_long)
	var fy: float = -d * magic(slip_angle, b_lat, c_lat, e_lat)
	var mag: float = sqrt(fx * fx + fy * fy)
	if mag > d:
		var k: float = d / mag
		fx *= k
		fy *= k
	return Vector2(fx, fy)


func rolling_force(load_n: float) -> float:
	return rolling_resistance * maxf(load_n, 0.0)
