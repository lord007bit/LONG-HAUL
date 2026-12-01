class_name VerificationArea
extends Node3D
## Stage 1 verification area: greybox test track + one drivable prototype
## truck (custom RigidBody3D by default; VehicleBody3D baseline selectable).

signal docked
signal exit_requested

enum Model { CUSTOM_RIGID_BODY, VEHICLE_BODY }

var model: Model = Model.CUSTOM_RIGID_BODY
var truck: Node3D
var camera: ChaseCamera
var hud: DrivingHud
var perf: PerfHud
var ui_layer: CanvasLayer
var spawn: Transform3D
var dock_area: Area3D
var _docked_reported: bool = false


func _init(p_model: Model = Model.CUSTOM_RIGID_BODY) -> void:
	model = p_model


func _ready() -> void:
	TestTrackBuilder.build_environment(self)
	var info: Dictionary = TestTrackBuilder.build_verification_area(self)
	spawn = info["spawn"]
	dock_area = info["dock"]
	_spawn_truck()
	camera = ChaseCamera.new()
	camera.target = truck
	camera.current = true
	add_child(camera)
	ui_layer = CanvasLayer.new()
	add_child(ui_layer)
	hud = DrivingHud.create()
	ui_layer.add_child(hud)
	perf = PerfHud.create()
	ui_layer.add_child(perf)


func _spawn_truck() -> void:
	if truck != null:
		truck.queue_free()
	if model == Model.CUSTOM_RIGID_BODY:
		var t: TruckBody = TruckBody.new(TruckSpec.sahyadri_lp1109(3000.0))
		t.player_controlled = true
		truck = t
	else:
		var v: VehicleBodyTruck = VehicleBodyTruck.new(TruckSpec.sahyadri_lp1109(3000.0))
		v.player_controlled = true
		truck = v
	truck.transform = spawn
	add_child(truck)
	if truck is TruckBody:
		TruckAudio.attach(truck as TruckBody)
	if camera != null:
		camera.target = truck


func switch_model() -> void:
	model = Model.VEHICLE_BODY if model == Model.CUSTOM_RIGID_BODY else Model.CUSTOM_RIGID_BODY
	_spawn_truck()


func _unhandled_input(event: InputEvent) -> void:
	if camera != null and camera.handle_look_input(event):
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"camera_next"):
		camera.cycle_mode()
	elif event.is_action_pressed(&"reset_vehicle"):
		truck.call(&"reset_to", spawn)
	elif event.is_action_pressed(&"toggle_perf_hud"):
		perf.visible = not perf.visible
	elif event.is_action_pressed(&"pause_menu"):
		exit_requested.emit()


func _process(_delta: float) -> void:
	DriveMouse.apply(DriveMouse.wanted(truck != null and get_window() != null and get_window().has_focus(), camera))
	if truck == null:
		return
	var t: Dictionary = truck.call(&"telemetry")
	hud.show_telemetry(t, &"HUD_MODEL_CUSTOM_RIGID" if model == Model.CUSTOM_RIGID_BODY else &"HUD_MODEL_VEHICLE_BODY")
	_check_dock(t)


func _check_dock(t: Dictionary) -> void:
	var inside: bool = dock_area.overlaps_body(truck as PhysicsBody3D)
	if inside and absf(float(t["speed_kmh"])) < 1.0 and not _docked_reported:
		_docked_reported = true
		docked.emit()
	elif not inside:
		_docked_reported = false


func _exit_tree() -> void:
	DriveMouse.release()
