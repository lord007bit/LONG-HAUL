class_name ChaseCamera
extends Camera3D
## Smoothed chase / cab (cockpit) / top camera for the driving scenes.
##
## Free look (Stage 8 E1, item-e-audit G3): the mouse, the look keys and the
## gamepad's right stick turn the view. In the cab the driver turns his head
## (yaw / pitch clamped so the side windows and both mirrors are in reach);
## in the chase view the camera orbits the truck. Two mouse modes
## (Settings > Controls): "always" (the cursor is captured while driving and
## every mouse move looks around) and "hold" (look only while the right
## mouse button is held; the view springs back on release). In both modes
## the view eases back to straight ahead after RECENTER_DELAY_S without look
## input while the truck is moving. The top view does not look around.

enum Mode { CHASE, CAB, FAR_CHASE, TOP }
enum LookMode { ALWAYS, HOLD }

const CAB_FOV: float = 69.0
const CHASE_FOV: float = 75.0
const PARKING_MAX_SPEED_MS: float = 3.5

var target: Node3D
var mode: Mode = Mode.CHASE:
	set(value):
		mode = value
		fov = CAB_FOV if mode == Mode.CAB else CHASE_FOV
var distance: float = 14.0
var height: float = 5.0
var far_distance: float = 24.0
var far_height: float = 9.5
var smoothing: float = 6.0
var parking_allowed: bool = false
## Accessibility "reduce motion" (GDD §7; set by SettingsService): the chase
## camera follows the heading only (no pitch / roll from the suspension) and
## more softly; the cab view keeps a level horizon and filters the seat's
## vertical bounce.
static var reduce_motion: bool = false
const CAB_BOUNCE_FILTER: float = 4.0

## Free-look settings (SettingsService "controls" section).
static var look_mode: LookMode = LookMode.ALWAYS
## Mouse sensitivity multiplier (Settings slider, 0.25 .. 2.0).
static var look_sensitivity: float = 1.0
static var look_invert_y: bool = false

const MOUSE_RAD_PER_PX: float = 0.0035
## Look keys / right stick: full deflection turns this fast.
const AXIS_RAD_PER_S: float = 2.2
const CAB_YAW_MAX: float = deg_to_rad(150.0)
const CAB_PITCH_MIN: float = deg_to_rad(-55.0)
const CAB_PITCH_MAX: float = deg_to_rad(40.0)
## Chase orbit: looking up (+pitch) lowers the camera, looking down raises it.
const CHASE_PITCH_MIN: float = deg_to_rad(-55.0)
const CHASE_PITCH_MAX: float = deg_to_rad(12.0)
const RECENTER_DELAY_S: float = 1.5
const RECENTER_RATE: float = 2.5
const HOLD_RETURN_RATE: float = 8.0
## Truck speed (m/s) above which the view recentres by itself.
const RECENTER_MIN_SPEED: float = 1.5

## Current look offsets (radians): +yaw turns left, +pitch looks up.
var look_yaw: float = 0.0
var look_pitch: float = 0.0
var _idle_s: float = 0.0
## Right mouse button held (hold mode).
var holding: bool = false
## Set every frame by the driving scene (DriveMouse.driving): mouse look is
## read in _input, before the GUI, only while this is on. (E1 playtest: the
## full-screen UI host swallowed every mouse event before _unhandled_input.)
var input_enabled: bool = false


func cycle_mode() -> void:
	if mode == Mode.FAR_CHASE and not is_parking_speed():
		mode = Mode.CHASE
	else:
		mode = ((mode + 1) % Mode.size()) as Mode
	reset_look()


func is_parking_speed() -> bool:
	if parking_allowed:
		return true
	if target is TruckBody:
		var tb: TruckBody = target as TruckBody
		if tb.powertrain != null and tb.powertrain.gear() < 0:
			return true
	return _target_speed() <= PARKING_MAX_SPEED_MS


func reset_look() -> void:
	look_yaw = 0.0
	look_pitch = 0.0
	_idle_s = 0.0


## True when mouse motion should turn the view (and the cursor be captured).
func mouse_looks() -> bool:
	return mode != Mode.TOP and (look_mode == LookMode.ALWAYS or holding)


func _input(event: InputEvent) -> void:
	if not input_enabled:
		holding = false
		return
	if handle_look_input(event):
		get_viewport().set_input_as_handled()


## Mouse and right-mouse-button handling (from _input while driving).
## Returns true if the event was used.
func handle_look_input(event: InputEvent) -> bool:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_RIGHT:
		holding = mb.pressed
		return look_mode == LookMode.HOLD
	var mm: InputEventMouseMotion = event as InputEventMouseMotion
	if mm != null and mouse_looks():
		var k: float = MOUSE_RAD_PER_PX * look_sensitivity
		add_look(-mm.relative.x * k, -mm.relative.y * k * (-1.0 if look_invert_y else 1.0))
		return true
	return false


## Turns the view by (yaw, pitch) radians, clamped for the current mode.
func add_look(d_yaw: float, d_pitch: float) -> void:
	if mode == Mode.TOP:
		return
	look_yaw += d_yaw
	look_pitch += d_pitch
	_idle_s = 0.0
	_clamp_look()


func _clamp_look() -> void:
	if mode == Mode.CAB:
		look_yaw = clampf(look_yaw, -CAB_YAW_MAX, CAB_YAW_MAX)
		look_pitch = clampf(look_pitch, CAB_PITCH_MIN, CAB_PITCH_MAX)
	else:
		look_yaw = wrapf(look_yaw, -PI, PI)
		look_pitch = clampf(look_pitch, CHASE_PITCH_MIN, CHASE_PITCH_MAX)


## Look keys (numpad by default) and the right stick, every frame.
func _axis_look(delta: float) -> void:
	if not InputMap.has_action(&"look_left") or not input_enabled:
		return
	var x: float = Input.get_axis(&"look_left", &"look_right")
	var y: float = Input.get_axis(&"look_down", &"look_up")
	if absf(x) > 0.01 or absf(y) > 0.01:
		add_look(-x * AXIS_RAD_PER_S * delta, y * AXIS_RAD_PER_S * delta * (-1.0 if look_invert_y else 1.0))


## Eases the view back to straight ahead: at once-ish when the hold button
## is let go, after a pause in look input while the truck moves.
func _recenter(delta: float) -> void:
	_idle_s += delta
	var rate: float = 0.0
	if look_mode == LookMode.HOLD and not holding:
		rate = HOLD_RETURN_RATE
	elif _idle_s >= RECENTER_DELAY_S and _target_speed() > RECENTER_MIN_SPEED:
		rate = RECENTER_RATE
	if rate > 0.0:
		var w: float = clampf(delta * rate, 0.0, 1.0)
		look_yaw = lerpf(look_yaw, 0.0, w)
		look_pitch = lerpf(look_pitch, 0.0, w)


func _target_speed() -> float:
	if target is RigidBody3D:
		return (target as RigidBody3D).linear_velocity.length()
	return 0.0


## The target's glazing mode last set (set_cab_view), so it changes only
## when the camera mode does.
var _cab_view_applied: bool = false
var _cab_view_target: Node3D = null


func _sync_cab_view() -> void:
	var on: bool = mode == Mode.CAB
	if on == _cab_view_applied and target == _cab_view_target:
		return
	if _cab_view_target != null and is_instance_valid(_cab_view_target) and _cab_view_target != target and _cab_view_target.has_method(&"set_cab_view"):
		_cab_view_target.call(&"set_cab_view", false)
	_cab_view_applied = on
	_cab_view_target = target
	if target.has_method(&"set_cab_view"):
		target.call(&"set_cab_view", on)


func _physics_process(delta: float) -> void:
	if target == null:
		return
	if mode == Mode.TOP and not is_parking_speed() and _target_speed() > 5.0:
		mode = Mode.FAR_CHASE
	_sync_cab_view()
	_axis_look(delta)
	_recenter(delta)
	var tb: Basis = target.global_transform.basis
	var tp: Vector3 = target.global_transform.origin
	var desired: Vector3
	var look: Vector3 = tp + tb.z * 6.0
	var flat: Vector3 = Vector3(tb.z.x, 0.0, tb.z.z)
	flat = flat.normalized() if flat.length_squared() > 1e-6 else Vector3.FORWARD
	match mode:
		Mode.CHASE:
			var back: Vector3 = -flat if reduce_motion else -tb.z
			if reduce_motion:
				look = tp + flat * 6.0
			desired = tp + orbit_offset(back * distance + Vector3.UP * height, look_yaw, look_pitch)
			# Looking around the truck: aim at the cab instead of ahead of it.
			var around: float = clampf(maxf(absf(look_yaw), absf(look_pitch)) / 0.5, 0.0, 1.0)
			look = look.lerp(tp + Vector3.UP * 1.5, around)
		Mode.FAR_CHASE:
			var back_far: Vector3 = -flat if reduce_motion else -tb.z
			look = tp + (flat if reduce_motion else tb.z) * 11.0
			desired = tp + orbit_offset(back_far * far_distance + Vector3.UP * far_height, look_yaw, look_pitch)
			var around_far: float = clampf(maxf(absf(look_yaw), absf(look_pitch)) / 0.5, 0.0, 1.0)
			look = look.lerp(tp + Vector3.UP * 2.0, around_far)
		Mode.CAB:
			# Right-hand-drive cab: the driver's eye from the truck's own seat
			# position (TruckSpec.seat_offset via the visual), looking ahead
			# and slightly down over the dashboard, turned by free look.
			var eye: Vector3 = target.call(&"cab_eye_local") if target.has_method(&"cab_eye_local") else Vector3(-0.55, 2.1, 2.2)
			desired = tp + tb * eye
			var ahead: Vector3 = cab_look_dir(look_yaw, look_pitch)
			look = desired + tb * ahead
			if reduce_motion:
				look = desired + Basis(Vector3.UP, atan2(flat.x, flat.z)) * ahead
		Mode.TOP:
			desired = tp + Vector3(0, 45.0, -0.1)
	var w: float = 1.0 if mode == Mode.CAB else clampf(delta * smoothing * (0.5 if reduce_motion else 1.0), 0.0, 1.0)
	if mode == Mode.CAB and reduce_motion:
		var y: float = lerpf(global_position.y, desired.y, clampf(delta * CAB_BOUNCE_FILTER, 0.0, 1.0))
		global_position = Vector3(desired.x, y, desired.z)
	else:
		global_position = global_position.lerp(desired, w)
	if global_position.distance_to(look) > 0.01:
		look_at(look, Vector3.UP)


## Cab view direction in the truck's local frame (+Z ahead, +X left): the
## default "ahead and slightly down" ray turned by yaw, then pitched.
static func cab_look_dir(yaw: float, pitch: float) -> Vector3:
	var base: Vector3 = Vector3(0, -3.5, 30.0)
	var b: Basis = Basis(Vector3.UP, yaw)
	var right: Vector3 = b * Vector3.LEFT   # local -X is the driver's right
	return Basis(right, pitch) * (b * base)


## Chase offset (camera minus target, world frame) orbited by yaw around
## the vertical; +pitch (looking up) swings it lower, -pitch higher. Never
## lower than 1 m above the target.
static func orbit_offset(base: Vector3, yaw: float, pitch: float) -> Vector3:
	var o: Vector3 = base.rotated(Vector3.UP, yaw)
	var side: Vector3 = o.cross(Vector3.UP)
	if side.length_squared() > 1e-6 and absf(pitch) > 1e-5:
		o = o.rotated(side.normalized(), -pitch)
	if o.y < 1.0:
		o.y = 1.0
	return o
