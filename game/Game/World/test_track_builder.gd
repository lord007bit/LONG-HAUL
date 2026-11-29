class_name TestTrackBuilder
extends RefCounted
## Builds the Stage 1 verification area geometry procedurally (greybox):
## flat apron, 6% ghat climb + plateau + 8% descent, speed-breaker, wet patch,
## docking bay. Surfaces are tagged with meta "surface" for the tyre model.
## Shared by the playable scene and the headless benchmark.

const ROAD_WIDTH: float = 9.0


static func _static_box(parent: Node3D, size: Vector3, xform: Transform3D, surface: StringName, color: Color) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.transform = xform
	body.set_meta(&"surface", surface)
	var cs: CollisionShape3D = CollisionShape3D.new()
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	var mi: MeshInstance3D = MeshInstance3D.new()
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.35 if surface == &"asphalt_wet" else 0.9
	mi.material_override = mat
	body.add_child(mi)
	parent.add_child(body)
	return body


## Flat ground only (benchmark baseline).
static func build_flat(parent: Node3D, length: float = 1200.0) -> void:
	_static_box(parent, Vector3(200.0, 1.0, length), Transform3D(Basis.IDENTITY, Vector3(0, -0.5, length * 0.5 - 50.0)), &"asphalt_dry", Color("3b3f45"))


## A ramp of `grade` (rise/run) starting at z0, `run` metres long, from height y0.
static func build_ramp(parent: Node3D, z0: float, run: float, grade: float, y0: float = 0.0, surface: StringName = &"asphalt_dry") -> float:
	var angle: float = atan(grade)
	var length: float = run / cos(angle)
	var rise: float = run * grade
	var basis: Basis = Basis(Vector3.RIGHT, -angle)
	var center: Vector3 = Vector3(0, y0 + rise * 0.5, z0 + run * 0.5)
	# Offset down by half thickness along the ramp normal so the top face is the road.
	center -= basis.y * 0.5
	_static_box(parent, Vector3(ROAD_WIDTH, 1.0, length), Transform3D(basis, center), surface, Color("4a4f57"))
	return y0 + rise


static func build_verification_area(parent: Node3D) -> Dictionary:
	# Apron and straight (z from -50 to 350).
	_static_box(parent, Vector3(160.0, 1.0, 400.0), Transform3D(Basis.IDENTITY, Vector3(0, -0.5, 150.0)), &"asphalt_dry", Color("3b3f45"))
	# Lane markings for left-hand traffic (centre dashed line), visual only.
	for i: int in 40:
		var mark: MeshInstance3D = MeshInstance3D.new()
		var m: BoxMesh = BoxMesh.new()
		m.size = Vector3(0.15, 0.02, 3.0)
		mark.mesh = m
		mark.position = Vector3(0, 0.01, -30.0 + i * 9.0)
		var mm: StandardMaterial3D = StandardMaterial3D.new()
		mm.albedo_color = Color.WHITE
		mark.material_override = mm
		parent.add_child(mark)
	# Speed-breaker across the road at z = 60 (0.1 m high, 3.6 m long hump).
	_static_box(parent, Vector3(ROAD_WIDTH, 0.1, 3.6), Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 60.0)), &"concrete_dry", Color("d9c34a"))
	# Wet patch z 120-170 (thin slab, surface-tagged).
	_static_box(parent, Vector3(ROAD_WIDTH, 0.02, 50.0), Transform3D(Basis.IDENTITY, Vector3(0, 0.01, 145.0)), &"asphalt_wet", Color("2a3440"))
	# Ghat: 6% climb (z 350-550), plateau, 8% descent.
	var top: float = build_ramp(parent, 350.0, 200.0, 0.06)
	_static_box(parent, Vector3(ROAD_WIDTH * 2.0, 1.0, 60.0), Transform3D(Basis.IDENTITY, Vector3(0, top - 0.5, 580.0)), &"asphalt_dry", Color("3b3f45"))
	build_ramp(parent, 610.0, 150.0, -0.08, top)
	_static_box(parent, Vector3(60.0, 1.0, 120.0), Transform3D(Basis.IDENTITY, Vector3(0, top - 150.0 * 0.08 - 0.5, 820.0)), &"asphalt_dry", Color("3b3f45"))
	# Docking bay off the apron: walls + target zone at x = -40, z = 20.
	for side: float in [-1.0, 1.0]:
		_static_box(parent, Vector3(0.4, 1.5, 12.0), Transform3D(Basis.IDENTITY, Vector3(-40.0 + side * 1.8, 0.75, 14.0)), &"concrete_dry", Color("8a8f96"))
	_static_box(parent, Vector3(4.0, 1.2, 0.5), Transform3D(Basis.IDENTITY, Vector3(-40.0, 0.6, 7.5)), &"concrete_dry", Color("8a8f96"))
	var dock: Area3D = Area3D.new()
	dock.name = "DockTarget"
	var dcs: CollisionShape3D = CollisionShape3D.new()
	var dshape: BoxShape3D = BoxShape3D.new()
	dshape.size = Vector3(3.2, 3.0, 8.0)
	dcs.shape = dshape
	dock.add_child(dcs)
	dock.position = Vector3(-40.0, 1.5, 13.0)
	parent.add_child(dock)
	return {"spawn": Transform3D(Basis.IDENTITY, Vector3(3.0, 1.3, -20.0)), "dock": dock}


static func build_environment(parent: Node3D) -> void:
	var env: WorldEnvironment = WorldEnvironment.new()
	var e: Environment = Environment.new()
	e.background_mode = Environment.BG_SKY
	var sky: Sky = Sky.new()
	var mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	mat.sky_top_color = Color("6f9ccf")
	mat.sky_horizon_color = Color("e5d3b0")   # dusty Deccan horizon
	sky.sky_material = mat
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.fog_enabled = true
	e.fog_density = 0.0008
	env.environment = e
	parent.add_child(env)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-48.0), deg_to_rad(35.0), 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 250.0
	parent.add_child(sun)
