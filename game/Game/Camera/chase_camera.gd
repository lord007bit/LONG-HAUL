class_name ChaseCamera
extends Camera3D
## Smoothed chase / cab (cockpit) / top camera for the driving scenes.

enum Mode { CHASE, CAB, TOP }

var target: Node3D
var mode: Mode = Mode.CHASE
var distance: float = 14.0
var height: float = 5.0
var smoothing: float = 6.0


func cycle_mode() -> void:
	mode = ((mode + 1) % Mode.size()) as Mode


func _physics_process(delta: float) -> void:
	if target == null:
		return
	var tb: Basis = target.global_transform.basis
	var tp: Vector3 = target.global_transform.origin
	var desired: Vector3
	var look: Vector3 = tp + tb.z * 6.0
	match mode:
		Mode.CHASE:
			desired = tp - tb.z * distance + Vector3.UP * height
		Mode.CAB:
			# Right-hand-drive cab: the driver's eye from the truck's own seat
			# position (TruckSpec.seat_offset via the visual), looking ahead
			# and slightly down over the dashboard.
			var eye: Vector3 = target.call(&"cab_eye_local") if target.has_method(&"cab_eye_local") else Vector3(-0.55, 2.1, 2.2)
			desired = tp + tb * eye
			look = tp + tb * (eye + Vector3(0, -1.2, 30.0))
		Mode.TOP:
			desired = tp + Vector3(0, 45.0, -0.1)
	var w: float = 1.0 if mode == Mode.CAB else clampf(delta * smoothing, 0.0, 1.0)
	global_position = global_position.lerp(desired, w)
	if global_position.distance_to(look) > 0.01:
		look_at(look, Vector3.UP)
