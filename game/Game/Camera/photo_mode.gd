class_name PhotoMode
extends Node
## Photo mode (Stage 6 F; ui-ux-plan §: "Photo mode — free camera,
## time-of-day, filters"). Freezes the game (SceneTree.paused: physics,
## traffic and the Sim clock stop; this node, its camera and panel keep
## running), hides the HUD and flies a free camera around the truck:
##   * move with the drive keys (W/S/A/D), up/down with the gear keys (E/Q),
##     faster with the clutch key, look by dragging with the right mouse
##     button; the camera stays within RANGE_M of the truck and above ground
##   * field of view, roll, time of day (sky only: the Sim clock is not
##     touched), exposure, depth-of-field blur focused on the truck, and a
##     colour filter (none, warm, monochrome, film, vivid)
##   * "Take photo" saves the frame without the panel to user://photos/.
## Leaving restores the camera, HUD, environment and the real hour.

signal announce(key: StringName, args: Dictionary)
signal closed

const RANGE_M: float = 40.0
const MIN_CLEARANCE_M: float = 0.4
const MOVE_MPS: float = 6.0
const FAST_MUL: float = 4.0
const LOOK_RAD_PER_PX: float = 0.004
const PHOTO_DIR: String = "user://photos"
## Filter id -> Environment adjustments (brightness, contrast, saturation)
## and an optional colour grade (dark, mid, light).
const FILTERS: Dictionary = {
	&"none": {"adjust": false},
	&"warm": {"adjust": true, "brightness": 1.02, "contrast": 1.05, "saturation": 0.9,
		"grade": [Color(0.10, 0.05, 0.02), Color(0.62, 0.45, 0.30), Color(1.0, 0.95, 0.84)]},
	&"mono": {"adjust": true, "brightness": 1.0, "contrast": 1.12, "saturation": 0.0},
	&"film": {"adjust": true, "brightness": 0.98, "contrast": 1.22, "saturation": 0.82,
		"grade": [Color(0.03, 0.06, 0.08), Color(0.50, 0.50, 0.46), Color(1.0, 0.97, 0.90)]},
	&"vivid": {"adjust": true, "brightness": 1.03, "contrast": 1.1, "saturation": 1.45},
}

var target: Node3D
var sky: SkyController
var game_camera: Camera3D
## CanvasItems / CanvasLayers hidden while the photo mode is open.
var hidden_ui: Array[Node] = []
## Theme for the panel (the open world's UI theme).
var ui_theme: Theme
var camera: Camera3D
var panel: PhotoModePanel
var layer: CanvasLayer
var settings: Dictionary = {}
var active: bool = false
var _yaw: float = 0.0
var _pitch: float = 0.0
var _looking: bool = false
var _saved_env: Dictionary = {}
var _saved_hour: float = 12.0
var _was_paused: bool = false
var _ui_was_visible: Dictionary = {}


func _init(p_target: Node3D = null, p_sky: SkyController = null, p_game_camera: Camera3D = null, p_hidden: Array[Node] = []) -> void:
	name = &"PhotoMode"
	target = p_target
	sky = p_sky
	game_camera = p_game_camera
	hidden_ui = p_hidden
	process_mode = Node.PROCESS_MODE_ALWAYS


func defaults() -> Dictionary:
	return {"fov": game_camera.fov if game_camera != null else 70.0, "roll": 0.0,
		"hour": sky.hour_f if sky != null else 12.0, "exposure": 1.0, "blur": 0.0, "filter": &"none"}


## Opens the photo mode where the game camera is.
func enter() -> void:
	if active:
		return
	active = true
	_was_paused = get_tree().paused
	get_tree().paused = true
	camera = Camera3D.new()
	camera.name = &"PhotoCamera"
	camera.process_mode = Node.PROCESS_MODE_ALWAYS
	camera.attributes = CameraAttributesPractical.new()
	add_child(camera)
	var from: Transform3D = game_camera.global_transform if game_camera != null else Transform3D(Basis.IDENTITY, target.global_position + Vector3(0, 3, 10))
	camera.global_transform = from
	var e: Vector3 = from.basis.get_euler()
	_pitch = e.x
	_yaw = e.y
	camera.current = true
	if sky != null:
		_saved_hour = sky.hour_f
		var env: Environment = sky.env
		_saved_env = {"exposure": env.tonemap_exposure, "adjust": env.adjustment_enabled, "brightness": env.adjustment_brightness,
			"contrast": env.adjustment_contrast, "saturation": env.adjustment_saturation, "grade": env.adjustment_color_correction}
	for n: Node in hidden_ui:
		_ui_was_visible[n] = n.get(&"visible")
		n.set(&"visible", false)
	layer = CanvasLayer.new()
	layer.name = &"PhotoLayer"
	layer.layer = 10
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)
	panel = PhotoModePanel.create()
	panel.process_mode = Node.PROCESS_MODE_ALWAYS
	if ui_theme != null:
		panel.theme = ui_theme
	layer.add_child(panel)
	panel.changed.connect(set_param)
	panel.capture_requested.connect(capture)
	panel.reset_requested.connect(reset)
	panel.exit_requested.connect(leave)
	settings = defaults()
	_apply_all()


## Closes the photo mode and puts everything back.
func leave() -> void:
	if not active:
		return
	active = false
	if sky != null:
		var env: Environment = sky.env
		env.tonemap_exposure = float(_saved_env["exposure"])
		env.adjustment_enabled = bool(_saved_env["adjust"])
		env.adjustment_brightness = float(_saved_env["brightness"])
		env.adjustment_contrast = float(_saved_env["contrast"])
		env.adjustment_saturation = float(_saved_env["saturation"])
		env.adjustment_color_correction = _saved_env["grade"] as Texture
		sky.preview_hour(_saved_hour)
	for n: Node in hidden_ui:
		if is_instance_valid(n):
			n.set(&"visible", _ui_was_visible.get(n, true))
	if game_camera != null:
		game_camera.current = true
	camera.queue_free()
	layer.queue_free()
	camera = null
	panel = null
	layer = null
	get_tree().paused = _was_paused
	closed.emit()


func reset() -> void:
	settings = defaults()
	settings["hour"] = _saved_hour
	_apply_all()


func set_param(param: StringName, value: Variant) -> void:
	settings[param] = value
	match param:
		&"fov":
			camera.fov = clampf(float(value), 20.0, 100.0)
		&"roll":
			_orient()
		&"hour":
			if sky != null:
				sky.preview_hour(float(value))
		&"exposure":
			if sky != null:
				sky.env.tonemap_exposure = float(value)
		&"blur":
			_update_focus()
		&"filter":
			_apply_filter(StringName(value))


func _apply_all() -> void:
	for k: StringName in [&"fov", &"roll", &"hour", &"exposure", &"blur", &"filter"]:
		set_param(k, settings[k])
	if panel != null:
		panel.show_settings(settings)


func _apply_filter(id: StringName) -> void:
	if sky == null:
		return
	var f: Dictionary = FILTERS.get(id, FILTERS[&"none"])
	var env: Environment = sky.env
	env.adjustment_enabled = bool(f["adjust"])
	env.adjustment_brightness = float(f.get("brightness", 1.0))
	env.adjustment_contrast = float(f.get("contrast", 1.0))
	env.adjustment_saturation = float(f.get("saturation", 1.0))
	env.adjustment_color_correction = grade_texture(f["grade"] as Array) if f.has("grade") else null


## A 1D colour grade through dark, mid and light (Environment colour correction).
static func grade_texture(stops: Array) -> GradientTexture1D:
	var g: Gradient = Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	g.colors = PackedColorArray([stops[0] as Color, stops[1] as Color, stops[2] as Color])
	var t: GradientTexture1D = GradientTexture1D.new()
	t.gradient = g
	t.width = 256
	return t


func _orient() -> void:
	var b: Basis = Basis.from_euler(Vector3(_pitch, _yaw, 0.0))
	b = b.rotated(b.z, deg_to_rad(float(settings.get("roll", 0.0))))
	camera.global_transform = Transform3D(b, camera.global_position)


func _update_focus() -> void:
	var attr: CameraAttributesPractical = camera.attributes as CameraAttributesPractical
	var blur: float = float(settings.get("blur", 0.0))
	var d: float = camera.global_position.distance_to(target.global_position) if target != null else 10.0
	attr.dof_blur_amount = blur * 0.25
	attr.dof_blur_far_enabled = blur > 0.0
	attr.dof_blur_far_distance = d + 4.0
	attr.dof_blur_far_transition = 12.0
	attr.dof_blur_near_enabled = blur > 0.0 and d > 3.0
	attr.dof_blur_near_distance = maxf(d - 3.0, 0.1)
	attr.dof_blur_near_transition = minf(2.0, attr.dof_blur_near_distance)


## Free-camera step: `move` is (strafe, vertical, forward) in -1..1.
func fly(move: Vector3, delta: float, fast: bool = false) -> void:
	var b: Basis = camera.global_transform.basis
	var v: Vector3 = (b.x * move.x + Vector3.UP * move.y - b.z * move.z) * MOVE_MPS * (FAST_MUL if fast else 1.0) * delta
	camera.global_position = constrain(camera.global_position + v)
	_update_focus()


## Keeps a camera position within RANGE_M of the truck and above the ground.
func constrain(p: Vector3) -> Vector3:
	var out: Vector3 = p
	if target != null:
		var off: Vector3 = out - target.global_position
		if off.length() > RANGE_M:
			out = target.global_position + off.normalized() * RANGE_M
	var ground: float = ground_height(out)
	if not is_nan(ground):
		out.y = maxf(out.y, ground + MIN_CLEARANCE_M)
	return out


## Ground (the highest collider) at a point's x/z, or NAN when nothing is there.
func ground_height(p: Vector3) -> float:
	if camera == null or not camera.is_inside_tree():
		return NAN
	var space: PhysicsDirectSpaceState3D = camera.get_world_3d().direct_space_state
	# Cast from well above both the point and the truck, so a point already
	# under the terrain still finds the surface above it.
	var top: float = maxf(p.y, target.global_position.y if target != null else p.y) + 60.0
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(Vector3(p.x, top, p.z), Vector3(p.x, p.y - 200.0, p.z))
	if target is CollisionObject3D:
		q.exclude = [(target as CollisionObject3D).get_rid()]
	var hit: Dictionary = space.intersect_ray(q)
	return float((hit["position"] as Vector3).y) if not hit.is_empty() else NAN


func look(rel: Vector2) -> void:
	_yaw -= rel.x * LOOK_RAD_PER_PX
	_pitch = clampf(_pitch - rel.y * LOOK_RAD_PER_PX, deg_to_rad(-85.0), deg_to_rad(85.0))
	_orient()


func _process(delta: float) -> void:
	if not active:
		return
	var move: Vector3 = Vector3(Input.get_axis(&"steer_left", &"steer_right"), Input.get_axis(&"shift_down", &"shift_up"),
		Input.get_axis(&"brake", &"accelerate"))
	if move != Vector3.ZERO:
		fly(move, delta, Input.is_action_pressed(&"clutch"))


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
		_looking = (event as InputEventMouseButton).pressed
	elif event is InputEventMouseMotion and _looking:
		look((event as InputEventMouseMotion).relative)
	elif event.is_action_pressed(&"photo_capture"):
		capture()
	elif event.is_action_pressed(&"photo_mode") or event.is_action_pressed(&"pause_menu"):
		leave()
	else:
		return
	get_viewport().set_input_as_handled()


# --- Capture -------------------------------------------------------------------
## Saves the next rendered frame (panel hidden) and announces the file.
func capture() -> void:
	if not active:
		return
	panel.visible = false
	await RenderingServer.frame_post_draw
	var tex: ViewportTexture = get_viewport().get_texture()
	var img: Image = tex.get_image() if tex != null else null
	if panel != null:
		panel.visible = true
	var path: String = save_photo(img)
	if path == "":
		announce.emit(&"PHOTO_SAVE_FAILED", {})
	else:
		announce.emit(&"PHOTO_SAVED", {"file": ProjectSettings.globalize_path(path)})


## Writes a PNG named after the wall clock (longhaul_YYYYMMDD_HHMMSS.png,
## with a counter when two shots share a second). "" when there is no image.
static func save_photo(img: Image, dir: String = PHOTO_DIR, stamp: Dictionary = {}) -> String:
	if img == null or img.is_empty():
		return ""
	if DirAccess.make_dir_recursive_absolute(dir) != OK:
		return ""
	var t: Dictionary = stamp if not stamp.is_empty() else Time.get_datetime_dict_from_system()
	var base: String = "%s/longhaul_%04d%02d%02d_%02d%02d%02d" % [dir, int(t["year"]), int(t["month"]), int(t["day"]),
		int(t["hour"]), int(t["minute"]), int(t["second"])]
	var path: String = base + ".png"
	var n: int = 2
	while FileAccess.file_exists(path):
		path = "%s_%d.png" % [base, n]
		n += 1
	return path if img.save_png(path) == OK else ""
