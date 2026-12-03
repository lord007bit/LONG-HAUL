class_name CabMirrorRig
extends Node
## Stage 8 E3 (V9): live side-mirror SubViewport cameras for the player's cab,
## scaled by GraphicsProfile tier:
##   Ultra / High: live at 30 Hz (174x256 / 152x224)
##   Medium:       live at 15 Hz (109x160), staggered L/R across frames
##   Low:          static sky-tinted metallic glass (0 SubViewport updates)
## Updates are completely disabled whenever ChaseCamera is not in Mode.CAB.

const MIRROR_FOV: float = 40.0
const RIGHT_OUT_YAW_RAD: float = deg_to_rad(8.0)
const LEFT_OUT_YAW_RAD: float = deg_to_rad(-10.0)
const MIRROR_PITCH_RAD: float = deg_to_rad(-3.0)
const STATIC_TINT: Color = Color(0.46, 0.54, 0.62)

var truck: TruckBody = null
var camera: ChaseCamera = null
var refresh_hz: int = 0
var mirror_px: int = 0
var is_live: bool = false

var right_vp: SubViewport = null
var left_vp: SubViewport = null
var right_cam: Camera3D = null
var left_cam: Camera3D = null

var _right_mesh: MeshInstance3D = null
var _left_mesh: MeshInstance3D = null
var _static_mat: StandardMaterial3D = null
var _right_live_mat: StandardMaterial3D = null
var _left_live_mat: StandardMaterial3D = null
var _acc_r: float = 0.0
var _acc_l: float = 0.0


static func attach(p_truck: TruckBody, p_camera: ChaseCamera) -> CabMirrorRig:
	var rig: CabMirrorRig = CabMirrorRig.new()
	rig.name = &"CabMirrorRig"
	rig.truck = p_truck
	rig.camera = p_camera
	p_truck.add_child(rig)
	return rig


func _ready() -> void:
	_static_mat = StandardMaterial3D.new()
	_static_mat.albedo_color = STATIC_TINT
	_static_mat.metallic = 0.82
	_static_mat.roughness = 0.08
	right_vp = _make_vp(&"RightMirrorVP")
	right_cam = right_vp.get_node(^"MirrorCam") as Camera3D
	left_vp = _make_vp(&"LeftMirrorVP")
	left_cam = left_vp.get_node(^"MirrorCam") as Camera3D
	_right_live_mat = _make_live_mat(right_vp)
	_left_live_mat = _make_live_mat(left_vp)
	_bind_meshes()
	apply_tier()


func _make_vp(vp_name: StringName) -> SubViewport:
	var vp: SubViewport = SubViewport.new()
	vp.name = vp_name
	vp.size = Vector2i(109, 160)
	vp.own_world_3d = false
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	vp.positional_shadow_atlas_size = 0
	var cam: Camera3D = Camera3D.new()
	cam.name = &"MirrorCam"
	cam.fov = MIRROR_FOV
	cam.near = 0.25
	cam.far = 160.0
	cam.current = true
	vp.add_child(cam)
	add_child(vp)
	return vp


func _make_live_mat(vp: SubViewport) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.92, 0.95, 0.98)
	m.albedo_texture = vp.get_texture()
	# Horizontal flip produces a true mirror reflection.
	m.uv1_scale = Vector3(-1.0, 1.0, 1.0)
	m.uv1_offset = Vector3(1.0, 0.0, 0.0)
	return m


func _bind_meshes() -> void:
	if truck == null:
		return
	var vis: TruckVisual = truck.get_node_or_null(^"Visual") as TruckVisual
	if vis == null:
		return
	_right_mesh = vis.mirror_right
	_left_mesh = vis.mirror_left


func apply_tier() -> void:
	_bind_meshes()
	refresh_hz = GraphicsProfile.mirror_hz()
	mirror_px = GraphicsProfile.mirror_px()
	is_live = refresh_hz > 0 and mirror_px > 0
	if not is_live:
		if right_vp != null:
			right_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		if left_vp != null:
			left_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		if _right_mesh != null:
			_right_mesh.material_override = _static_mat
		if _left_mesh != null:
			_left_mesh.material_override = _static_mat
		return
	var sz: Vector2i = Vector2i(maxi(int(round(float(mirror_px) * 0.68)), 64), mirror_px)
	right_vp.size = sz
	left_vp.size = sz
	var far_m: float = maxf(180.0 * GraphicsProfile.draw_scale(), 90.0)
	right_cam.far = far_m
	left_cam.far = far_m
	if _right_mesh != null:
		_right_mesh.material_override = _right_live_mat
	if _left_mesh != null:
		_left_mesh.material_override = _left_live_mat
	var period: float = 1.0 / float(refresh_hz)
	_acc_r = period
	_acc_l = period * 0.5


func _process(delta: float) -> void:
	if not is_live or truck == null or camera == null:
		return
	if camera.mode != ChaseCamera.Mode.CAB:
		return
	var w3d: World3D = truck.get_world_3d()
	if w3d == null:
		return
	if right_vp.world_3d != w3d:
		right_vp.world_3d = w3d
		left_vp.world_3d = w3d
	var period: float = 1.0 / float(refresh_hz)
	_acc_r += delta
	_acc_l += delta
	if _acc_r >= period and _right_mesh != null:
		_acc_r = fmod(_acc_r, period)
		_aim_mirror_cam(right_cam, _right_mesh.global_position, RIGHT_OUT_YAW_RAD)
		right_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	if _acc_l >= period and _left_mesh != null:
		_acc_l = fmod(_acc_l, period)
		_aim_mirror_cam(left_cam, _left_mesh.global_position, LEFT_OUT_YAW_RAD)
		left_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _aim_mirror_cam(cam: Camera3D, pos: Vector3, out_yaw: float) -> void:
	var tb: Basis = truck.global_transform.basis.orthonormalized()
	# Look backward (-truck.z) and slightly outward along the body/trailer flank.
	var back_basis: Basis = Basis.looking_at(-tb.z, tb.y)
	var rot: Basis = back_basis * Basis(Vector3.UP, out_yaw) * Basis(Vector3.RIGHT, MIRROR_PITCH_RAD)
	cam.global_transform = Transform3D(rot, pos)
