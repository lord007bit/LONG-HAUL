class_name WorldKit
extends RefCounted
## The imported Blender kits the open world is assembled from (stage-0 report
## section 10: "road meshes generated from imported kits"). GLBs are loaded
## with ResourceLoader.load_threaded_request at world start; the streamer
## only reads the extracted meshes/materials/scenes afterwards.

const PATHS: Dictionary = {
	&"road": "res://Assets/Roads/road_nh2lane_straight20/road_nh2lane_straight20.glb",
	&"house": "res://Assets/Buildings/bld_house_flat/bld_house_flat.glb",
	&"shop": "res://Assets/Buildings/bld_shop_row/bld_shop_row.glb",
	&"dhaba": "res://Assets/Buildings/bld_dhaba/bld_dhaba.glb",
	# Stage 6 G: Tier-A yard buildings (tools/blender/yard_buildings.py).
	&"yard_workshop": "res://Assets/Buildings/bld_yard_workshop/bld_yard_workshop.glb",
	&"yard_dealer": "res://Assets/Buildings/bld_yard_dealer/bld_yard_dealer.glb",
	&"yard_depot": "res://Assets/Buildings/bld_yard_depot/bld_yard_depot.glb",
	&"yard_dock": "res://Assets/Buildings/bld_yard_dock/bld_yard_dock.glb",
	# Stage 8 D: unique roadside buildings and story landmarks (tools/blender/story_buildings.py).
	&"dhaba_punjabi": "res://Assets/Buildings/bld_dhaba_punjabi/bld_dhaba_punjabi.glb",
	&"dhaba_hotel": "res://Assets/Buildings/bld_dhaba_hotel/bld_dhaba_hotel.glb",
	&"fuel_bharatjyot": "res://Assets/Buildings/bld_fuel_bharatjyot/bld_fuel_bharatjyot.glb",
	&"fuel_surya": "res://Assets/Buildings/bld_fuel_surya/bld_fuel_surya.glb",
	&"fuel_narmada": "res://Assets/Buildings/bld_fuel_narmada/bld_fuel_narmada.glb",
	&"toll_office": "res://Assets/Buildings/bld_toll_office/bld_toll_office.glb",
	&"toll_office_small": "res://Assets/Buildings/bld_toll_office_small/bld_toll_office_small.glb",
	&"lmk_sahyadri_dhaba": "res://Assets/Landmarks/lmk_sahyadri_dhaba/lmk_sahyadri_dhaba.glb",
	&"lmk_datta_stall": "res://Assets/Landmarks/lmk_datta_stall/lmk_datta_stall.glb",
	&"lmk_anwar_works": "res://Assets/Landmarks/lmk_anwar_works/lmk_anwar_works.glb",
	&"lmk_jnpa_gate": "res://Assets/Landmarks/lmk_jnpa_gate/lmk_jnpa_gate.glb",
	&"lmk_tuljapur_mandi": "res://Assets/Landmarks/lmk_tuljapur_mandi/lmk_tuljapur_mandi.glb",
	&"barrier": "res://Assets/Props/prop_crash_barrier/prop_crash_barrier.glb",
	&"toll_booth": "res://Assets/Props/prop_toll_booth/prop_toll_booth.glb",
	&"fuel_canopy": "res://Assets/Props/prop_fuel_canopy/prop_fuel_canopy.glb",
	&"sign_board": "res://Assets/Props/prop_sign_board/prop_sign_board.glb",
	&"sign_warning": "res://Assets/Props/prop_sign_warning/prop_sign_warning.glb",
	&"milestone": "res://Assets/Probes/milestone/prop_milestone.glb",
	&"neem": "res://Assets/Vegetation/veg_neem_tree/veg_neem_tree.glb",
	&"babul": "res://Assets/Vegetation/veg_babul_shrub/veg_babul_shrub.glb",
	&"car": "res://Assets/Traffic/traffic_car_hatch/traffic_car_hatch.glb",
	&"auto": "res://Assets/Traffic/traffic_auto_rickshaw/traffic_auto_rickshaw.glb",
	&"two_wheeler": "res://Assets/Traffic/traffic_two_wheeler/traffic_two_wheeler.glb",
	&"bicycle": "res://Assets/Traffic/traffic_bicycle/traffic_bicycle.glb",
	&"bus": "res://Assets/Traffic/traffic_bus_state/traffic_bus_state.glb",
	&"tractor": "res://Assets/Traffic/traffic_tractor_trolley/traffic_tractor_trolley.glb",
	&"truck": "res://Assets/Traffic/traffic_truck_tenwheel/traffic_truck_tenwheel.glb",
}

static var _shared: WorldKit = null

var scenes: Dictionary = {}
## id -> merged visual Mesh (the *_body object of each kit asset).
var meshes: Dictionary = {}
var materials: Dictionary = {}
var _requested: bool = false


static func shared() -> WorldKit:
	if _shared == null:
		_shared = WorldKit.new()
	return _shared


## Starts the threaded loads. Sub-threads stay off: with them the loader
## leaves one LoadToken per shared dependency behind (Stage 7: the
## "ObjectDB instances leaked at exit" warning), and each kit asset still
## loads on its own worker thread.
func request() -> void:
	if _requested:
		return
	_requested = true
	for id: StringName in PATHS:
		ResourceLoader.load_threaded_request(String(PATHS[id]), "PackedScene", false)


## Collects loads still in flight (a world left while loading), so none is
## pending when the game quits. Blocks until they finish; no-op otherwise.
static func finish_pending() -> void:
	if _shared != null and _shared._requested and not _shared.is_loaded():
		_shared.load_all()


## Non-blocking: true once every kit asset has loaded and been extracted.
func poll() -> bool:
	request()
	var done: bool = true
	for id: StringName in PATHS:
		if scenes.has(id):
			continue
		var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(String(PATHS[id]))
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			_extract(id, ResourceLoader.load_threaded_get(String(PATHS[id])) as PackedScene)
		elif status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			push_error("WorldKit: failed to load %s" % PATHS[id])
			scenes[id] = null
		else:
			done = false
	if done:
		_build_materials()
	return done


## Blocking variant (headless tests, first frame).
func load_all() -> void:
	request()
	for id: StringName in PATHS:
		if not scenes.has(id):
			_extract(id, ResourceLoader.load_threaded_get(String(PATHS[id])) as PackedScene)
	_build_materials()


func is_loaded() -> bool:
	return scenes.size() == PATHS.size() and not materials.is_empty()


func _extract(id: StringName, ps: PackedScene) -> void:
	scenes[id] = ps
	if ps == null:
		return
	var root: Node = ps.instantiate()
	var best: MeshInstance3D = null
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		if best == null or String(mi.name).contains("body") or String(mi.name).contains("deck"):
			best = mi
	if best != null:
		meshes[id] = best.mesh
	root.free()


func _build_materials() -> void:
	if not materials.is_empty():
		return
	# Road surfaces come from the road kit's own materials (M_asphalt_worn,
	# M_paint_white); concrete / yellow paint / barrier are tinted copies.
	var asphalt: StandardMaterial3D = StandardMaterial3D.new()
	var paint: StandardMaterial3D = StandardMaterial3D.new()
	var road_mesh: Mesh = meshes.get(&"road", null)
	if road_mesh != null:
		for i: int in road_mesh.get_surface_count():
			var m: Material = road_mesh.surface_get_material(i)
			if m is StandardMaterial3D:
				if String(m.resource_name).contains("asphalt"):
					asphalt = (m as StandardMaterial3D).duplicate() as StandardMaterial3D
				elif String(m.resource_name).contains("paint"):
					paint = (m as StandardMaterial3D).duplicate() as StandardMaterial3D
	asphalt.roughness = 0.92
	var concrete: StandardMaterial3D = asphalt.duplicate() as StandardMaterial3D
	concrete.albedo_color = Color("8d8c86")
	var paint_white_mat: ShaderMaterial = _make_marking_material(paint.albedo_color if paint != null else Color("f0eee6"))
	var yellow: ShaderMaterial = _make_marking_material(Color("e0b02a"))
	var barrier: StandardMaterial3D = concrete.duplicate() as StandardMaterial3D
	barrier.albedo_color = Color("b8b6ae")
	var terrain: StandardMaterial3D = StandardMaterial3D.new()
	terrain.vertex_color_use_as_albedo = true
	# The soil palette (TileBuilder) is authored as sRGB hex; without this
	# the colours were read as linear and the ground looked washed out
	# (Stage 8 E1, item-e-audit V2).
	terrain.vertex_color_is_srgb = true
	# Stage 8 E3 (item-e-audit V3): dark, rough, textured asphalt and
	# brushed concrete. The tile textures cover 4 m and tile seamlessly; the
	# road/apron UVs are 1 unit = 4 m, so the texture repeats once per tile.
	_apply_surface_texture(asphalt, &"T_asphalt")
	_apply_surface_texture(concrete, &"T_concrete")
	terrain.roughness = 1.0
	var label_board: StandardMaterial3D = StandardMaterial3D.new()
	label_board.albedo_color = Color("0b6b38")
	_enable_foliage_tinting()
	meshes[&"km_stone"] = _make_km_stone_mesh()
	meshes[&"utility_pole"] = _make_utility_pole_mesh()
	materials = {&"asphalt": asphalt, &"concrete": concrete, &"paint_white": paint_white_mat, &"paint_yellow": yellow,
		&"barrier": barrier, &"terrain": terrain, &"sign_green": label_board}


## Stage 8 E3 (V7): road markings pull slightly toward the camera along the
## view ray in world space so shallow highway grazing angles never Z-fight
## with the road deck or adjacent segment overlaps.
static func _make_marking_material(col: Color) -> ShaderMaterial:
	var sh: Shader = Shader.new()
	sh.code = """shader_type spatial;
render_mode cull_back, world_vertex_coords;
uniform vec4 paint_color : source_color = vec4(0.94, 0.93, 0.90, 1.0);
void vertex() {
	vec3 to_cam = CAMERA_POSITION_WORLD - VERTEX;
	float d = length(to_cam);
	if (d > 0.01) {
		VERTEX += (to_cam / d) * clamp(d * 0.0018, 0.008, 0.24);
	}
}
void fragment() {
	ALBEDO = paint_color.rgb;
	ROUGHNESS = 0.80;
	SPECULAR = 0.25;
}
"""
	var sm: ShaderMaterial = ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("paint_color", col)
	sm.render_priority = 1
	return sm


## Stage 8 E3 (V6): allow per-instance MultiMesh colour tinting on the leaf
## surfaces of neem and babul while keeping trunks/stems natural bark brown.
func _enable_foliage_tinting() -> void:
	for id: StringName in [&"neem", &"babul"]:
		var src_mesh: ArrayMesh = meshes.get(id, null) as ArrayMesh
		if src_mesh == null:
			continue
		var copy_mesh: ArrayMesh = src_mesh.duplicate() as ArrayMesh
		for s: int in copy_mesh.get_surface_count():
			var m: StandardMaterial3D = copy_mesh.surface_get_material(s) as StandardMaterial3D
			if m != null and String(m.resource_name).contains("leaf"):
				var dm: StandardMaterial3D = m.duplicate() as StandardMaterial3D
				dm.vertex_color_use_as_albedo = true
				dm.vertex_color_is_srgb = true
				copy_mesh.surface_set_material(s, dm)
		meshes[id] = copy_mesh


## Stage 8 E3 (V6): Indian highway milestone / 200 m stone mesh (2 surfaces:
## white limewashed body + per-instance tinted semicircular cap for NH/SH).
static func _make_km_stone_mesh() -> ArrayMesh:
	var m: ArrayMesh = ArrayMesh.new()
	var st: SurfaceTool = SurfaceTool.new()
	# Surface 0: white stone body (0.44 x 0.62 x 0.18 m).
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_st_box(st, Vector3(0.0, 0.31, 0.0), Vector3(0.44, 0.62, 0.18))
	st.generate_normals()
	var white_mat: StandardMaterial3D = StandardMaterial3D.new()
	white_mat.albedo_color = Color("eeece4")
	white_mat.roughness = 0.92
	st.set_material(white_mat)
	st.commit(m)
	# Surface 1: arched crown cap (uses MultiMesh instance colour: NH yellow, SH green, 200m white).
	var st2: SurfaceTool = SurfaceTool.new()
	st2.begin(Mesh.PRIMITIVE_TRIANGLES)
	_st_box(st2, Vector3(0.0, 0.71, 0.0), Vector3(0.44, 0.18, 0.18))
	_st_box(st2, Vector3(0.0, 0.84, 0.0), Vector3(0.30, 0.09, 0.18))
	st2.generate_normals()
	var cap_mat: StandardMaterial3D = StandardMaterial3D.new()
	cap_mat.vertex_color_use_as_albedo = true
	cap_mat.vertex_color_is_srgb = true
	cap_mat.roughness = 0.85
	st2.set_material(cap_mat)
	st2.commit(m)
	return m


## Stage 8 E3 (V6): Indian PSC concrete utility pole (8.4 m) with steel
## cross-arm and three porcelain insulators.
static func _make_utility_pole_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color("9d9a92"))
	_st_box(st, Vector3(0.0, 4.2, 0.0), Vector3(0.18, 8.4, 0.18))
	st.set_color(Color("45494e"))
	_st_box(st, Vector3(0.0, 7.85, 0.0), Vector3(1.55, 0.09, 0.09))
	st.set_color(Color("5d4332"))
	for ix: float in [-0.68, 0.0, 0.68]:
		_st_box(st, Vector3(ix, 8.0, 0.0), Vector3(0.07, 0.18, 0.07))
	st.generate_normals()
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.88
	st.set_material(mat)
	return st.commit()


static func _st_box(st: SurfaceTool, c: Vector3, sz: Vector3) -> void:
	var h: Vector3 = sz * 0.5
	var p: Array[Vector3] = [
		c + Vector3(-h.x, -h.y, -h.z), c + Vector3(h.x, -h.y, -h.z),
		c + Vector3(h.x, h.y, -h.z), c + Vector3(-h.x, h.y, -h.z),
		c + Vector3(-h.x, -h.y, h.z), c + Vector3(h.x, -h.y, h.z),
		c + Vector3(h.x, h.y, h.z), c + Vector3(-h.x, h.y, h.z),
	]
	const F: Array = [
		[4, 5, 6, 7], [1, 0, 3, 2], [5, 1, 2, 6],
		[0, 4, 7, 3], [7, 6, 2, 3], [0, 1, 5, 4],
	]
	for q: Array in F:
		st.add_vertex(p[q[0]])
		st.add_vertex(p[q[1]])
		st.add_vertex(p[q[2]])
		st.add_vertex(p[q[0]])
		st.add_vertex(p[q[2]])
		st.add_vertex(p[q[3]])


## Applies wet/dry looks to the shared road materials (one change, every tile).
func set_wetness(w: float) -> void:
	for id: StringName in [&"asphalt", &"concrete"]:
		var m: StandardMaterial3D = materials.get(id, null)
		if m == null:
			continue
		m.roughness = lerpf(0.92, 0.25, clampf(w, 0.0, 1.0))
		m.metallic_specular = lerpf(0.5, 0.9, clampf(w, 0.0, 1.0))


## Loads res://Assets/World/Surfaces/<stem>_{albedo,normal}.png and wires them
## onto a StandardMaterial3D. AO is baked into the albedo by the generator, so
## the material keeps its own roughness/metallic authority (set_wetness).
## The textures tile by UV: the road/apron UVs are authored 1 unit = 4 m, so
## UVs past 1.0 repeat the 4 m tile automatically (Texture2D has no repeat
## flag in Godot 4; tiling is UV-driven).
func _apply_surface_texture(m: StandardMaterial3D, stem: StringName) -> void:
	var base: String = "res://Assets/World/Surfaces/%s" % stem
	var albedo: Texture2D = load(base + "_albedo.png")
	var normal: Texture2D = load(base + "_normal.png")
	if albedo == null or normal == null:
		push_warning("WorldKit: missing surface texture for %s" % stem)
		return
	m.albedo_color = Color.WHITE           # texture provides the true tone
	m.albedo_texture = albedo
	m.normal_enabled = true
	m.normal_texture = normal
	m.normal_scale = 0.8
