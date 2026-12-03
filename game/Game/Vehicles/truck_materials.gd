class_name TruckMaterials
extends RefCounted
## Run-time materials of the truck, interior and body models (Stage 8 C).
## The GLBs exported by tools/blender/export_glb.py carry their materials by
## name only (no images): the 2K sheets live once in
## res://Assets/Trucks/_shared/ and are bound here, so eleven trucks and
## eleven bodies do not each embed a copy.
##   M_truck_atlas    exterior parts sheet (albedo + normal + ORM)
##   M_truck_cabin    interior sheet (albedo + normal + ORM)
##   M_truck_decals   truck-art decal atlas (albedo with alpha cut-out + ORM)
##   M_glass_tint     tinted glazing (TruckVisual.glass_material)
##   M_paint_cab      the cab paint (and the painted interior panels)
##   M_paint_body     the load body's painted panels
## Shared per sheet / per colour, so every truck on the road reuses the
## same few materials (draw-call batching, VRAM).

const SHARED_DIR: String = "res://Assets/Trucks/_shared/"
const SHEETS: Dictionary = {
	&"M_truck_atlas": "T_truck_atlas",
	&"M_truck_cabin": "T_truck_cabin",
	&"M_truck_decals": "T_truck_decals",
}
const PAINT_ROUGHNESS: float = 0.34
const PAINT_METALLIC: float = 0.18
const PAINT_CLEARCOAT: float = 0.45
const PAINT_CLEARCOAT_ROUGHNESS: float = 0.16
const DECAL_ALPHA_CUT: float = 0.5

static var _sheets: Dictionary = {}
static var _paints: Dictionary = {}


## The shared material for glTF material `mat_name`, or null when the name
## is not one of the truck sheets.
static func sheet(mat_name: StringName) -> BaseMaterial3D:
	if not SHEETS.has(mat_name):
		return null
	if _sheets.has(mat_name):
		return _sheets[mat_name]
	var stem: String = SHARED_DIR + String(SHEETS[mat_name])
	var m: ORMMaterial3D = ORMMaterial3D.new()
	m.resource_name = String(mat_name)
	m.albedo_texture = _tex(stem + "_albedo.png")
	m.orm_texture = _tex(stem + "_orm.png")
	var normal: Texture2D = _tex(stem + "_normal.png")
	if normal != null:
		m.normal_enabled = true
		m.normal_texture = normal
	if mat_name == &"M_truck_decals":
		# Cut-out, not blended: no sorting against the panel underneath.
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = DECAL_ALPHA_CUT
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_sheets[mat_name] = m
	return m


## Painted-panel material in colour `c` (cab or body paint).
static func paint(c: Color) -> StandardMaterial3D:
	var key: String = c.to_html(false)
	if not _paints.has(key):
		var m: StandardMaterial3D = StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = PAINT_ROUGHNESS
		m.metallic = PAINT_METALLIC
		m.clearcoat_enabled = true
		m.clearcoat = PAINT_CLEARCOAT
		m.clearcoat_roughness = PAINT_CLEARCOAT_ROUGHNESS
		_paints[key] = m
	return _paints[key]


static func _tex(path: String) -> Texture2D:
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


## Binds the run-time materials on every surface of every mesh under
## `root`, by the glTF material name: the sheets, the glazing, `cab_paint`
## on M_paint_cab and `body_paint` on M_paint_body.
static func apply(root: Node, cab_paint: Color, body_paint: Color) -> void:
	var list: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		list.push_front(root)
	for n: Node in list:
		var mi: MeshInstance3D = n
		if mi.mesh == null:
			continue
		for i: int in mi.mesh.get_surface_count():
			var src: Material = mi.mesh.surface_get_material(i)
			var nm: StringName = StringName(src.resource_name) if src != null else &""
			var m: Material = null
			match nm:
				&"M_paint_cab":
					m = paint(cab_paint)
				&"M_paint_body":
					m = paint(body_paint)
				&"M_glass_tint":
					m = TruckVisual.glass_material()
				_:
					m = sheet(nm)
			if m != null:
				mi.set_surface_override_material(i, m)
