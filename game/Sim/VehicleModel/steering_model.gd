class_name SteeringModel
extends RefCounted
## Ackermann steering geometry for any number of steered axles (§3.7).
## Body frame: +Z forward, +X left. A positive bicycle angle turns right.
## The turn centre lies on the lateral line through the rear reference axle
## (theoretical wheelbase end); every steered wheel points at it, so a second
## steered axle (twin steer 8x2 / 10x2) turns less than the first.
## Pure and static; unit-tested headless.

## Pneumatic trail for the self-aligning torque estimate (cal).
const PNEUMATIC_TRAIL_M: float = 0.045


## Road-wheel angle (rad, positive = right) of a wheel `l_axle` ahead of the
## rear reference axle at lateral offset `lateral_x` (+left), for a bicycle
## angle `delta` on a truck of wheelbase `wheelbase`.
static func wheel_angle(delta: float, wheelbase: float, l_axle: float, lateral_x: float) -> float:
	if absf(delta) < 1e-6 or wheelbase <= 0.0:
		return 0.0
	var s: float = signf(delta)
	var r_c: float = wheelbase / tan(absf(delta))
	return s * atan(l_axle / maxf(r_c + s * lateral_x, 0.05))


## Bicycle angle at which the outer front wheel follows a circle of radius
## `outer_radius` (kerb-to-kerb turning circle / 2).
static func bicycle_angle_for_circle(outer_radius: float, wheelbase: float, track: float) -> float:
	var under: float = outer_radius * outer_radius - wheelbase * wheelbase
	if under <= 0.0:
		return deg_to_rad(45.0)
	var r_c: float = sqrt(under) - track * 0.5
	return atan(wheelbase / maxf(r_c, 0.1))


## Kerb-to-kerb turning circle diameter (outer front wheel path) for a
## bicycle angle; inverse of bicycle_angle_for_circle.
static func turning_circle_for_angle(delta: float, wheelbase: float, track: float) -> float:
	var r_c: float = wheelbase / tan(maxf(absf(delta), 1e-4))
	return 2.0 * sqrt(pow(r_c + track * 0.5, 2.0) + wheelbase * wheelbase)


## Speed-sensitive steering-input filter for keyboard and gamepad only
## (§3.7): full lock up to walking pace, about a quarter of it at 80 km/h.
static func speed_limited_target(input: float, max_angle: float, speed_ms: float) -> float:
	return clampf(input, -1.0, 1.0) * max_angle / (1.0 + maxf(absf(speed_ms) - 2.0, 0.0) / 6.0)


## Self-aligning torque (N·m) at the kingpin from a lateral tyre force,
## exposed for future wheel force feedback (§3.7, RK-21).
static func self_aligning_torque(lateral_force_n: float) -> float:
	return -lateral_force_n * PNEUMATIC_TRAIL_M
