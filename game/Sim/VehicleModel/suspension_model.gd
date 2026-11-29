class_name SuspensionModel
extends RefCounted
## One wheel-end spring/damper (vehicles-physics §3.3). Kinds:
##  * legacy:    linear spring sized for the current load (Stage 1 rigs).
##  * leaf:      progressive multi-leaf pack (helper leaves engage under
##               load) with inter-leaf friction (Coulomb hysteresis).
##  * parabolic: progressive-free taper leaf, little inter-leaf friction.
##  * leaf_bogie: leaf pack on a balance-beam tandem (load equalised by the
##               adapter across the bogie, §3.3).
##  * air:       soft air spring with ride-height levelling (premium).
## Sized from the axle's design (GVW) load, so an empty truck rides high and
## stiff and a loaded one sags, as real fixed-rate springs do. Pure (cal).

const LEAF_DESIGN_SAG_M: float = 0.10
const LEAF_HELPER_ENGAGE_M: float = 0.05
const LEAF_HELPER_RATIO: float = 1.5      # helper adds 1.5x the main rate
const PARABOLIC_DESIGN_SAG_M: float = 0.09
const AIR_RIDE_SAG_M: float = 0.07
const AIR_RATE_SAG_M: float = 0.16       # air spring rate: design load / this
const AIR_LEVEL_TAU_S: float = 2.5
const BUMP_STOP_FRACTION: float = 0.85    # of the travel
const BUMP_STOP_RATE_MUL: float = 8.0

var kind: StringName = &"legacy"
var k_main: float = 0.0
var k_helper: float = 0.0
var engage_m: float = 0.0
var c_bump: float = 0.0
var c_rebound: float = 0.0
var friction_n: float = 0.0
var friction_v0: float = 0.02
var travel_m: float = 0.22
## Air spring: bag force at the ride height (levelling valve state).
var air_preload_n: float = 0.0
var air_target_m: float = AIR_RIDE_SAG_M
## Wear: a cracked/broken leaf softens the pack (1 = healthy).
var condition_rate_factor: float = 1.0


static func linear(k: float, c: float, travel: float) -> SuspensionModel:
	var s: SuspensionModel = SuspensionModel.new()
	s.kind = &"legacy"
	s.k_main = k
	s.c_bump = c
	s.c_rebound = c
	s.travel_m = travel
	return s


## Sized for one wheel-end: `static_n` is its current static load, and
## `design_n` its load at GVW (the springs are built for the laden truck).
## `rate_mul` applies upgrades/wear (heavy-duty leaf pack).
static func sized(p_kind: StringName, static_n: float, design_n: float, travel: float, rate_mul: float = 1.0) -> SuspensionModel:
	var s: SuspensionModel = SuspensionModel.new()
	s.kind = p_kind
	s.travel_m = travel
	var d_n: float = maxf(design_n, static_n)
	var zeta: float = 0.3
	match p_kind:
		&"leaf", &"leaf_bogie":
			s.k_main = d_n / (LEAF_HELPER_ENGAGE_M + (1.0 + LEAF_HELPER_RATIO) * (LEAF_DESIGN_SAG_M - LEAF_HELPER_ENGAGE_M))
			s.k_helper = s.k_main * LEAF_HELPER_RATIO
			s.engage_m = LEAF_HELPER_ENGAGE_M
			s.friction_n = 0.05 * d_n
			zeta = 0.28
		&"parabolic":
			s.k_main = d_n / PARABOLIC_DESIGN_SAG_M
			s.friction_n = 0.015 * d_n
			zeta = 0.35
		&"air":
			s.k_main = d_n / AIR_RATE_SAG_M
			s.air_preload_n = static_n
			zeta = 0.4
		_:
			s.kind = &"legacy"
			s.k_main = static_n / TruckSpec.STATIC_SAG_M
			s.c_bump = 2.0 * TruckSpec.SUSPENSION_ZETA * sqrt(s.k_main * static_n / LongitudinalSim.G)
			s.c_rebound = s.c_bump
			return s
	s.k_main *= rate_mul
	s.k_helper *= rate_mul
	var corner_mass: float = d_n / LongitudinalSim.G
	var c: float = 2.0 * zeta * sqrt((s.k_main + s.k_helper * 0.5) * corner_mass)
	s.c_bump = 0.7 * c
	s.c_rebound = 1.3 * c
	return s


## Spring force (N) at compression `comp` (m), without damping.
func spring_force(comp: float) -> float:
	var f: float
	if kind == &"air":
		f = air_preload_n + k_main * (comp - air_target_m)
	else:
		f = k_main * comp + k_helper * maxf(comp - engage_m, 0.0) if engage_m > 0.0 else k_main * comp
	var bump: float = travel_m * BUMP_STOP_FRACTION
	if comp > bump:
		f += k_main * BUMP_STOP_RATE_MUL * (comp - bump)
	return f * condition_rate_factor


## Total wheel force (N, >= 0): spring + asymmetric damper + smoothed
## inter-leaf friction (opposes compression velocity).
func force(comp: float, comp_vel: float) -> float:
	var c: float = c_bump if comp_vel > 0.0 else c_rebound
	var fr: float = friction_n * tanhf(comp_vel / friction_v0) if friction_n > 0.0 else 0.0
	return maxf(spring_force(comp) + c * comp_vel + fr, 0.0)


static func tanhf(x: float) -> float:
	var e2: float = exp(2.0 * clampf(x, -20.0, 20.0))
	return (e2 - 1.0) / (e2 + 1.0)


## Air levelling valve: slowly re-inflates/deflates the bag so the mean
## compression returns to the ride height whatever the load.
func step_levelling(comp: float, dt: float) -> void:
	if kind != &"air":
		return
	# Sagging below the ride height (comp > target) adds air; rising vents it.
	air_preload_n = maxf(air_preload_n + k_main * (comp - air_target_m) * (1.0 - exp(-dt / AIR_LEVEL_TAU_S)), 0.0)


## Static compression under a wheel load (bisection on the spring curve).
func static_compression(load_n: float) -> float:
	var lo: float = -0.5
	var hi: float = travel_m * 2.0
	for _i: int in 50:
		var mid: float = (lo + hi) * 0.5
		if spring_force(mid) < load_n:
			lo = mid
		else:
			hi = mid
	return (lo + hi) * 0.5
