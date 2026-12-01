class_name DriveMouse
extends RefCounted
## OS cursor while driving (Stage 8 E1, item-e-audit G3/G4).
##
## While the player drives (no pause menu, map, photo mode or screen open and
## the window focused) the cursor is hidden; it is captured whenever mouse
## motion turns the view (free look "always", or "hold" while the right
## button is down). Everywhere else it is the normal visible cursor. The
## driving scenes call apply(wanted(...)) every frame and release() when a
## menu opens or the scene leaves the tree (a paused tree stops _process).


static func wanted(driving: bool, camera: ChaseCamera) -> Input.MouseMode:
	if not driving:
		return Input.MOUSE_MODE_VISIBLE
	if camera != null and camera.mouse_looks():
		return Input.MOUSE_MODE_CAPTURED
	return Input.MOUSE_MODE_HIDDEN


static func apply(mode: Input.MouseMode) -> void:
	if Input.mouse_mode != mode:
		Input.mouse_mode = mode


static func release() -> void:
	apply(Input.MOUSE_MODE_VISIBLE)
