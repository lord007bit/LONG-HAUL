class_name TruckPreview
extends SubViewportContainer
## Turntable view of a truck rendered from the same TruckVisual the driving
## game uses (ui-ux-plan §5.3: customisation "rendered on the actual 3D
## truck"). Own 3D world, so it never shares lights or physics with the open
## world. Drag to turn; it spins slowly on its own otherwise.
## Scene: truck_preview.tscn (viewport, camera, light, environment).

const SCENE: String = "res://UI/Components/Business/truck_preview.tscn"
const SPIN_RAD_S: float = 0.35

@export var viewport: SubViewport
@export var pivot: Node3D
@export var camera: Camera3D
var visual: TruckVisual = null
var spinning: bool = true
var _dragging: bool = false


static func create() -> TruckPreview:
	return Kit.instantiate(SCENE) as TruckPreview


## Shows a truck spec in a paint colour and look (replaces any previous truck).
func show_spec(spec: TruckSpec, paint: Color, look: TruckLook = null) -> void:
	if visual != null:
		pivot.remove_child(visual)
		visual.queue_free()
		visual = null
	if spec == null:
		return
	visual = TruckVisual.build(spec, paint, look, false)
	# TruckVisual's origin is the body frame (mid-wheelbase, above ground):
	# lift it so the tyres sit on the turntable at y = 0.
	visual.position = Vector3(0, WheelRig.ORIGIN_HEIGHT, 0)
	pivot.add_child(visual)
	var length: float = spec.length_m if spec.length_m > 0.0 else spec.wheelbase_m + 2.4
	var d: float = maxf(length, 4.0) * 1.05
	camera.position = Vector3(d * 0.75, d * 0.38, d * 0.75)
	camera.look_at_from_position(camera.position, Vector3(0, 1.2, 0), Vector3.UP)


func _process(delta: float) -> void:
	if spinning and not _dragging and is_visible_in_tree():
		pivot.rotate_y(SPIN_RAD_S * delta)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_dragging = (event as InputEventMouseButton).pressed
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		pivot.rotate_y((event as InputEventMouseMotion).relative.x * 0.01)
		accept_event()
