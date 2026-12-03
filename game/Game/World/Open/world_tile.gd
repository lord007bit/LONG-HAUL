class_name WorldTile
extends Node3D
## One streamed 1 km tile: terrain, road ribbons + markings, barriers,
## MultiMesh vegetation and buildings, signs (Label3D from WorldText keys)
## and POI blockouts. Built on the main thread from TileBuilder output, in
## small steps (see `step_build`) so a tile never costs one long frame.
## Positioned at tile origin minus the floating-origin offset.

const VIS_TERRAIN: float = 4200.0
const VIS_ROAD: float = 2600.0
const VIS_MARKING: float = 450.0
const VIS_TREE: float = 900.0
const VIS_SHRUB: float = 350.0
const VIS_BUILDING: float = 1300.0
const VIS_PROP: float = 600.0
const VIS_LABEL: float = 160.0
const VIS_MARGIN: float = 60.0
const WET_SURFACE: Dictionary = {
	&"asphalt_dry": &"asphalt_wet", &"asphalt_worn": &"asphalt_wet", &"concrete_dry": &"asphalt_wet", &"earth_dry": &"mud",
}

## Kit blockout per roadside POI kind (toll and weighbridge are laid out
## across / beside the carriageway in _build_pois). Every RoadPoi kind must
## appear here (test_world_streaming checks it).
const POI_BLOCKOUT: Dictionary = {
	&"toll": &"toll_booth", &"weighbridge": &"toll_booth", &"fuel": &"fuel_canopy",
	&"dhaba": &"dhaba", &"vishram_ghar": &"dhaba",
	# Stage 6 G: every drive-in yard (YardRules.ROLES) gets the building of
	# its role, its front on the bay's back line.
	&"workshop": &"yard_workshop", &"dealership": &"yard_dealer", &"transport_nagar": &"yard_dock",
	&"depot_plot": &"yard_depot", &"freight_site": &"yard_dock",
	# Stage 8 D: a story place (sites.json "landmark" rows); LANDMARKS picks its building.
	&"landmark": &"dhaba",
}
## Stage 8 D: hero buildings of the story places, by the site's name key.
## They replace the generic building of the POI; landmarks on a yard site
## keep its front on the bay's back line (story_buildings.py contract).
const LANDMARKS: Dictionary = {
	&"MAP_SITE_SAHYADRI_DHABA": &"lmk_sahyadri_dhaba", &"MAP_SITE_DATTA_STALL": &"lmk_datta_stall",
	&"MAP_SITE_JNPA_GATE": &"lmk_jnpa_gate", &"MAP_SITE_TULJAPUR_MANDI": &"lmk_tuljapur_mandi",
}
## Landmarks on a site whose name key is shared, by "kind:place": the Solapur
## workshop is Anwar Shaikh's garage (story-characters.md).
const LANDMARK_PLACES: Dictionary = {&"workshop:solapur": &"lmk_anwar_works"}
## Unique roadside buildings: each dhaba / rest stop picks one of its kind's
## variants from its POI id (deterministic, so a place always looks the same).
const POI_VARIANTS: Dictionary = {
	&"dhaba": [&"dhaba_punjabi", &"dhaba_hotel", &"dhaba"],
	&"vishram_ghar": [&"dhaba_hotel", &"dhaba_punjabi"],
}
## Fuel stations are built in their (fictional) brand's colours.
const FUEL_KITS: Dictionary = {
	&"MAP_POI_FUEL_BHARATJYOT": &"fuel_bharatjyot", &"MAP_POI_FUEL_SURYA": &"fuel_surya",
	&"MAP_POI_FUEL_NARMADA": &"fuel_narmada",
}
## Toll plaza office beside the islands: two-storey on expressways and
## national highways, the tiled one on state highways.
const TOLL_OFFICES: Array[StringName] = [&"toll_office", &"toll_office_small"]
## Clear gap (m) between the outer toll island and the office front.
const TOLL_OFFICE_GAP: float = 12.0
## Name on the Stage 8 D buildings (story_buildings.py SIGNS; Blender -y is
## Godot +z): [centre x, height, front z, width px, font size].
const BUILDING_SIGN: Dictionary = {
	&"lmk_sahyadri_dhaba": [1.0, 5.6, 7.45, 3000.0, 128], &"lmk_datta_stall": [0.3, 3.55, 3.75, 1350.0, 80],
	&"lmk_anwar_works": [1.5, 6.3, 5.47, 3000.0, 128], &"lmk_jnpa_gate": [0.0, 8.0, 5.9, 3000.0, 160],
	&"lmk_tuljapur_mandi": [0.0, 7.7, 5.65, 1220.0, 72],
	&"dhaba_punjabi": [0.0, 4.7, 6.36, 3000.0, 128], &"dhaba_hotel": [0.0, 3.12, 4.9, 1220.0, 72],
	&"fuel_bharatjyot": [0.0, 6.85, 5.11, 3200.0, 120], &"fuel_surya": [0.0, 6.85, 5.11, 3200.0, 120],
	&"fuel_narmada": [0.0, 6.85, 5.11, 3200.0, 120],
	&"toll_office": [-2.0, 4.3, 4.1, 2000.0, 96], &"toll_office_small": [-1.5, 3.02, 5.05, 1350.0, 64],
}
## Signs painted dark (light board behind the text).
const DARK_SIGNS: Array[StringName] = [&"yard_workshop", &"dhaba_punjabi"]
## Name sign on each yard building's fascia: height (m) and the fascia front
## (local +Z, metres from the building centre; yard_buildings.py FASCIA_*).
const YARD_SIGN_Y: Dictionary = {&"yard_workshop": 5.3, &"yard_dealer": 6.25, &"yard_depot": 6.7, &"yard_dock": 6.35}
const YARD_FASCIA_Z: float = 5.45
## Kit placement distance behind the POI point, as a multiple of 18 m:
## yard buildings stand at YardRules.BUILDING_DEPTH.
const YARD_SETBACK: float = YardRules.BUILDING_DEPTH / 18.0


## Stage 8 D: the building a POI gets (tile POI dictionary: kind, name_key,
## place, id). Pure, so tests can check the choice without a tile.
static func building_for(p: Dictionary) -> StringName:
	var kind: StringName = p.get("kind", &"")
	var key: StringName = p.get("name_key", &"")
	if LANDMARKS.has(key):
		return LANDMARKS[key]
	var kp: StringName = StringName("%s:%s" % [kind, p.get("place", &"")])
	if LANDMARK_PLACES.has(kp):
		return LANDMARK_PLACES[kp]
	if kind == &"fuel" and FUEL_KITS.has(key):
		return FUEL_KITS[key]
	if POI_VARIANTS.has(kind):
		var v: Array = POI_VARIANTS[kind]
		return v[variant_index(int(p.get("id", 0)), v.size())]
	return POI_BLOCKOUT.get(kind, &"")


## Deterministic variant pick from a POI id (integer mix, stable across runs).
static func variant_index(id: int, n: int) -> int:
	if n <= 1:
		return 0
	var h: int = (id * 2654435761 + 40503) & 0x7fffffff
	h ^= h >> 13
	return posmod(h, n)


## True when the building stands at a yard's building line (front on the
## bay's back line) rather than the generic 18 m roadside setback.
static func at_yard_line(p: Dictionary, kit_id: StringName) -> bool:
	return YARD_SIGN_Y.has(kit_id) or (YARD_SIGN_Y.has(POI_BLOCKOUT.get(p.get("kind", &""), &"")) and kit_id.begins_with("lmk_"))


## Toll office for a plaza: by road class (state highways get the small one).
static func toll_office_for(road_class: StringName) -> StringName:
	return TOLL_OFFICES[1] if String(road_class).begins_with("sh") else TOLL_OFFICES[0]

var tile: Vector2i
var data: Dictionary
var region: StringName = &""
var colliders: Array[StaticBody3D] = []
var _steps: Array[Callable] = []
var _kit: WorldKit
## Name of the step that ran last (hitch attribution; WorldStreamer).
var last_step_name: StringName = &""
## Unloading (Stage 8 E2): the tile is hidden at once and its children are
## freed a few per frame (freeing a whole row of tiles in one frame was the
## 50 ms streaming spike in the owner's E1 benchmark).
var unloading: bool = false


static func tile_origin(t: Vector2i) -> Vector3:
	return Vector3(t.x * TileBuilder.TILE, 0.0, t.y * TileBuilder.TILE)


func setup(p_data: Dictionary, kit: WorldKit) -> void:
	data = p_data
	tile = data["tile"]
	region = data.get("region", &"")
	name = "Tile_%d_%d" % [tile.x, tile.y]
	_kit = kit
	# Stage 8 E2: each step is one mesh, one collider, one sign or one POI;
	# the group steps below only queue their parts (WorldStreamer runs as
	# many steps per frame as its time budget allows).
	_steps = [_terrain_mesh, _terrain_collider, _build_roads, _build_vegetation, _build_buildings, _build_dressing, _build_signs, _build_pois, _build_poi_aprons, _build_yards]


## Runs the next build step; returns true when the tile is complete.
func step_build() -> bool:
	if _steps.is_empty():
		return true
	var f: Callable = _steps.pop_front()
	last_step_name = StringName(f.get_method())
	f.call()
	return _steps.is_empty()


## Puts `parts` at the front of the queue, in order (group steps).
func _queue_parts(parts: Array[Callable]) -> void:
	for i: int in range(parts.size() - 1, -1, -1):
		_steps.push_front(parts[i])


func steps_left() -> int:
	return _steps.size()


## Starts unloading: hidden at once (it is beyond the load ring, so nothing
## touches its colliders); step_unload() then frees its nodes a few per frame.
func begin_unload() -> void:
	unloading = true
	_steps.clear()
	visible = false
	colliders.clear()


## Frees up to `count` children; returns true once the tile is gone.
func step_unload(count: int) -> bool:
	var n: int = 0
	for c: Node in get_children():
		if n >= count:
			return false
		if c.is_queued_for_deletion():
			continue
		c.queue_free()
		n += 1
	if n == 0:
		queue_free()
		return true
	return false


func build_all() -> void:
	while not step_build():
		pass


func is_built() -> bool:
	return _steps.is_empty()


func apply_wetness(wet: bool) -> void:
	for b: StaticBody3D in colliders:
		var dry: StringName = b.get_meta(&"surface_dry", &"asphalt_dry")
		b.set_meta(&"surface", WET_SURFACE.get(dry, dry) if wet else dry)


# -------------------------------------------------------------------- build

static func _mesh_from(surf: Dictionary, mat: Material) -> ArrayMesh:
	var verts: PackedVector3Array = surf["verts"]
	if verts.is_empty():
		return null
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = surf["normals"]
	arrays[Mesh.ARRAY_TEX_UV] = surf["uvs"]
	var m: ArrayMesh = ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	m.surface_set_material(0, mat)
	return m


## Stage 8 E2: draw distance of `g` for its layer's `range_end`, scaled by
## the graphics tier (GraphicsProfile.draw_scale, 1.0 on Ultra). Terrain and
## roads (range_end >= VIS_ROAD) are never scaled. The layer range is kept
## as metadata so a tier change rescales tiles already built (rescale).
static func set_range(g: GeometryInstance3D, range_end: float) -> void:
	g.set_meta(&"base_range", range_end)
	g.visibility_range_end = range_end if range_end >= VIS_ROAD else range_end * GraphicsProfile.draw_scale()
	g.visibility_range_end_margin = VIS_MARGIN


## Re-applies the current tier's draw scale to everything this tile drew.
func rescale() -> void:
	for c: Node in find_children("*", "GeometryInstance3D", true, false):
		var g: GeometryInstance3D = c as GeometryInstance3D
		if g.has_meta(&"base_range"):
			set_range(g, float(g.get_meta(&"base_range")))
		if g.name == &"Trees":
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if GraphicsProfile.tree_shadows() \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _instance(mesh: Mesh, range_end: float, shadows: bool = true) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = mesh
	set_range(mi, range_end)
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _collider(faces: PackedVector3Array, surface: StringName, body_name: String) -> void:
	if faces.is_empty():
		return
	var body: StaticBody3D = StaticBody3D.new()
	body.name = body_name
	body.set_meta(&"surface_dry", surface)
	body.set_meta(&"surface", surface)
	var cs: CollisionShape3D = CollisionShape3D.new()
	var shape: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	cs.shape = shape
	body.add_child(cs)
	add_child(body)
	colliders.append(body)


func _terrain_mesh() -> void:
	var t: Dictionary = data["terrain"]
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = t["verts"]
	arrays[Mesh.ARRAY_NORMAL] = t["normals"]
	arrays[Mesh.ARRAY_COLOR] = t["colors"]
	arrays[Mesh.ARRAY_INDEX] = t["indices"]
	var m: ArrayMesh = ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	m.surface_set_material(0, _kit.materials[&"terrain"])
	var mi: MeshInstance3D = _instance(m, VIS_TERRAIN)
	mi.name = "Terrain"
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _terrain_collider() -> void:
	var t: Dictionary = data["terrain"]
	# Height field collider (much cheaper for Jolt than a 12.8k-triangle
	# trimesh): same 81 x 81 samples as the visual mesh, centred on the tile.
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "TerrainBody"
	body.set_meta(&"surface_dry", &"earth_dry")
	body.set_meta(&"surface", &"earth_dry")
	var cs: CollisionShape3D = CollisionShape3D.new()
	var hm: HeightMapShape3D = HeightMapShape3D.new()
	hm.map_width = TileBuilder.TERRAIN_N
	hm.map_depth = TileBuilder.TERRAIN_N
	hm.map_data = t["heights"]
	cs.shape = hm
	var half: float = TileBuilder.TILE * 0.5
	cs.transform = Transform3D(Basis.from_scale(Vector3(TileBuilder.TERRAIN_STEP, 1.0, TileBuilder.TERRAIN_STEP)), Vector3(half, 0.0, half))
	body.add_child(cs)
	add_child(body)
	colliders.append(body)


func _build_roads() -> void:
	var r: Dictionary = data["roads"]
	var parts: Array[Callable] = []
	for id: StringName in [&"asphalt", &"concrete", &"barrier"]:
		parts.append(_road_mesh.bind(id, "Road_" + String(id), VIS_ROAD, id == &"barrier"))
	for id: StringName in [&"paint_white", &"paint_yellow"]:
		parts.append(_road_mesh.bind(id, "Marking_" + String(id), VIS_MARKING, false))
	var col: Dictionary = r["collision"]
	var keys: Array = col.keys()
	keys.sort()
	for surface: Variant in keys:
		parts.append(_road_collider.bind(StringName(surface)))
	_queue_parts(parts)


func _road_mesh(id: StringName, node_name: String, range_end: float, shadows: bool) -> void:
	var m: ArrayMesh = _mesh_from(data["roads"][String(id)], _kit.materials[id])
	if m != null:
		_instance(m, range_end, shadows).name = node_name


func _road_collider(surface: StringName) -> void:
	_collider(data["roads"]["collision"][surface], surface, "Road_" + String(surface))


func _multimesh(mesh: Mesh, xforms: Array[Transform3D], range_end: float, node_name: String, shadows: bool = true,
		colors: PackedColorArray = PackedColorArray()) -> void:
	if mesh == null or xforms.is_empty():
		return
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var use_col: bool = colors.size() == xforms.size()
	mm.use_colors = use_col
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i: int in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		if use_col:
			mm.set_instance_color(i, colors[i])
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	set_range(mmi, range_end)
	if not shadows:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func _build_vegetation() -> void:
	var parts: Array[Callable] = [_veg_trees, _veg_shrubs, _veg_trunks]
	_queue_parts(parts)


func _veg_trees() -> void:
	var v: Dictionary = data["vegetation"]
	_multimesh(_kit.meshes.get(&"neem", null), v["trees"], VIS_TREE, "Trees",
		GraphicsProfile.tree_shadows(), v.get("tree_tints", PackedColorArray()))


func _veg_shrubs() -> void:
	var v: Dictionary = data["vegetation"]
	_multimesh(_kit.meshes.get(&"babul", null), v["shrubs"], VIS_SHRUB, "Shrubs",
		false, v.get("shrub_tints", PackedColorArray()))


func _veg_trunks() -> void:
	# Tree trunks collide (real-scale clearance and collision testing).
	var trees: Array[Transform3D] = data["vegetation"]["trees"]
	if trees.is_empty():
		return
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "TreeTrunks"
	body.set_meta(&"surface_dry", &"earth_dry")
	body.set_meta(&"surface", &"earth_dry")
	for xf: Transform3D in trees:
		var sc: float = xf.basis.get_scale().y
		var cs: CollisionShape3D = CollisionShape3D.new()
		var cyl: CylinderShape3D = CylinderShape3D.new()
		cyl.radius = KitDims.NEEM_TRUNK_RADIUS * sc
		cyl.height = KitDims.NEEM_TRUNK_HEIGHT * sc
		cs.shape = cyl
		cs.position = xf.origin + Vector3(0, cyl.height * 0.5, 0)
		body.add_child(cs)
	add_child(body)


func _build_buildings() -> void:
	var parts: Array[Callable] = [_bld_houses, _bld_shops]
	if not (data["buildings"]["boxes"] as Array).is_empty():
		parts.append(_bld_occluder)
		parts.append(_bld_collider)
	_queue_parts(parts)


func _bld_houses() -> void:
	_multimesh(_kit.meshes.get(&"house", null), data["buildings"]["houses"], VIS_BUILDING, "Houses")


func _bld_shops() -> void:
	_multimesh(_kit.meshes.get(&"shop", null), data["buildings"]["shops"], VIS_BUILDING, "Shops")


func _bld_occluder() -> void:
	var b: Dictionary = data["buildings"]
	# Occlusion culling (project setting use_occlusion_culling): town
	# frontage hides the streets and fields behind it.
	var occ: Dictionary = b["occluder"]
	var ao: ArrayOccluder3D = ArrayOccluder3D.new()
	ao.set_arrays(occ["verts"], occ["indices"])
	var oi: OccluderInstance3D = OccluderInstance3D.new()
	oi.name = "BuildingOccluders"
	oi.occluder = ao
	add_child(oi)


func _bld_collider() -> void:
	var b: Dictionary = data["buildings"]
	var boxes: Array = b["boxes"]
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "Buildings"
	body.set_meta(&"surface_dry", &"concrete_dry")
	body.set_meta(&"surface", &"concrete_dry")
	var all_boxes: Array = boxes + (b.get("details", []) as Array)
	for e: Array in all_boxes:
		var cs: CollisionShape3D = CollisionShape3D.new()
		var box: BoxShape3D = BoxShape3D.new()
		box.size = e[1]
		cs.shape = box
		cs.transform = e[0]
		body.add_child(cs)
	add_child(body)


## Sign text node. Every world sign uses the shared world-text font (Noto
## Sans with the Noto Sans Devanagari fallback), so any Unicode/Devanagari
## string from WorldText.csv renders and shapes without per-sign setup
## (user requirement 2026-11-29; Hindi arrives at Stage L).
## `text_source` (optional) returns the text and runs again on a live language
## switch (LocLabel3D); signs built from keys always pass one.
static func make_sign_label(text: String, pos: Vector3, font_size: int = 64, width: float = 600.0,
		text_source: Callable = Callable()) -> Label3D:
	var label: LocLabel3D = LocLabel3D.new()
	label.name = "SignText"
	label.font = ThemeFactory.world_text_font()
	label.text_source = text_source
	label.text = String(text_source.call()) if text_source.is_valid() else text
	label.font_size = font_size
	label.pixel_size = 0.0045
	label.outline_size = 0
	label.modulate = Color.WHITE
	label.width = width
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.position = pos
	label.visibility_range_end = VIS_LABEL
	label.double_sided = false
	return label


func _build_signs() -> void:
	var parts: Array[Callable] = []
	for i: int in (data["signs"] as Array).size():
		parts.append(_sign.bind(i))
	_queue_parts(parts)


func _sign(i: int) -> void:
	var sgn: Dictionary = data["signs"][i]
	var kind: StringName = sgn["kind"]
	var ps: PackedScene = _kit.scenes.get(&"sign_warning" if kind == &"warning" else &"sign_board", null)
	if ps == null:
		return
	var n: Node3D = ps.instantiate() as Node3D
	n.transform = sgn["xform"]
	_cap_visibility(n, VIS_PROP)
	add_child(n)
	var label: Label3D
	if kind == &"warning":
		label = make_sign_label("", Vector3(0, 1.5, 0.05), 40, 300.0, translator(StringName(sgn["text_key"])))
		label.modulate = Color(0.1, 0.1, 0.1)
	else:
		label = make_sign_label("", Vector3(0, 3.1, 0.05), 64, 600.0, func() -> String: return sign_text(sgn))
	n.add_child(label)


## A resolver for a plain world-text key (make_sign_label).
static func translator(key: StringName) -> Callable:
	return func() -> String: return TranslationServer.translate(key)


## "<Place>  <km> km" plus the NH shield line, resolved from WorldText /
## MasterText keys (no literal strings in code).
static func sign_text(sgn: Dictionary) -> String:
	var place: String = TranslationServer.translate(StringName(sgn["place_key"]))
	var line: String = TranslationServer.translate(&"WORLD_SIGN_DEST_KM").format({"place": place, "km": int(sgn["km"])})
	var nh: String = String(sgn.get("nh", ""))
	if nh != "":
		line = TranslationServer.translate(&"WORLD_SIGN_ROUTE_NH").format({"nh": nh}) + "\n" + line
	return line


static func _cap_visibility(root: Node, range_end: float) -> void:
	for c: Node in root.find_children("*", "GeometryInstance3D", true, false):
		set_range(c as GeometryInstance3D, range_end)


func _place(id: StringName, xf: Transform3D, range_end: float = VIS_PROP) -> Node3D:
	var ps: PackedScene = _kit.scenes.get(id, null)
	if ps == null:
		return null
	var n: Node3D = ps.instantiate() as Node3D
	n.transform = xf
	_cap_visibility(n, range_end)
	add_child(n)
	return n


## Tier-B POI blockouts from the shared kit (the business logic that will use
## them arrives in later stages; here they are geometry plus a name board).
## Lateral offsets (from the road centre line) of the toll islands: one just
## outside each paved edge, plus one on the median when the median is wide
## enough to hold it (never inside a traffic lane). Pure; test_stage2_kit
## checks every lane's legal-width truck envelope against these islands.
static func toll_island_offsets(half_width: float, median_w: float) -> PackedFloat32Array:
	var edge: float = half_width + KitDims.TOLL_ISLAND_W * 0.5 + 0.3
	var out: PackedFloat32Array = PackedFloat32Array([-edge, edge])
	if median_w >= KitDims.TOLL_ISLAND_W:
		out.append(0.0)
	return out


## Stage 6 C: yard aprons (concrete, drivable) and bay markings.
## Stage 8 E3 (V6): roadside km stones, utility poles and W-beam guardrails.
func _build_dressing() -> void:
	var d: Dictionary = data.get("dressing", {})
	if d.is_empty():
		return
	_queue_parts([_dress_milestones, _dress_poles, _dress_guardrails])


func _dress_milestones() -> void:
	var d: Dictionary = data["dressing"]
	_multimesh(_kit.meshes.get(&"km_stone", null), d["km_stones"], VIS_SHRUB, "Milestones", false, d["km_colors"])


func _dress_poles() -> void:
	var d: Dictionary = data["dressing"]
	_multimesh(_kit.meshes.get(&"utility_pole", null), d["poles"], VIS_PROP, "UtilityPoles", false)


func _dress_guardrails() -> void:
	var d: Dictionary = data["dressing"]
	_multimesh(_kit.meshes.get(&"barrier", null), d["guardrails"], VIS_PROP, "Guardrails", false)


## Stage 8 E3 (V6): flared paved aprons and driveways for roadside POIs.
func _build_poi_aprons() -> void:
	var pa: Dictionary = data.get("poi_aprons", {})
	if int(pa.get("count", 0)) == 0:
		return
	_queue_parts([_poi_apron_meshes, _poi_apron_collider])


func _poi_apron_meshes() -> void:
	var pa: Dictionary = data["poi_aprons"]
	var m: ArrayMesh = _mesh_from(pa["apron"], _kit.materials[&"asphalt"])
	if m != null:
		_instance(m, VIS_ROAD, false).name = "Poi_apron"
	var m2: ArrayMesh = _mesh_from(pa["paint"], _kit.materials[&"paint_white"])
	if m2 != null:
		_instance(m2, VIS_MARKING, false).name = "Poi_lines"


func _poi_apron_collider() -> void:
	_collider(data["poi_aprons"]["collision"], &"asphalt_dry", "Poi_asphalt")


func _build_yards() -> void:
	var y: Dictionary = data.get("yards", {})
	if int(y.get("count", 0)) == 0:
		return
	var parts: Array[Callable] = [_yard_meshes, _yard_collider]
	_queue_parts(parts)


func _yard_meshes() -> void:
	var y: Dictionary = data["yards"]
	var m: ArrayMesh = _mesh_from(y["apron"], _kit.materials[&"concrete"])
	if m != null:
		_instance(m, VIS_ROAD, false).name = "Yard_apron"
	var m2: ArrayMesh = _mesh_from(y["paint"], _kit.materials[&"paint_yellow"])
	if m2 != null:
		_instance(m2, VIS_MARKING, false).name = "Yard_bays"


func _yard_collider() -> void:
	_collider(data["yards"]["collision"], &"concrete_dry", "Yard_concrete")


## The localized name on a building's fascia / board (yard buildings and the
## Stage 8 D buildings; the generic blockouts carry only the roadside board).
func _add_building_sign(bld: Node3D, kit_id: StringName, sign_key: StringName) -> void:
	if bld == null or sign_key == &"":
		return
	var fascia: Label3D = null
	if YARD_SIGN_Y.has(kit_id):
		fascia = make_sign_label("", Vector3(0, float(YARD_SIGN_Y[kit_id]), YARD_FASCIA_Z), 96, 1800.0, translator(sign_key))
	elif BUILDING_SIGN.has(kit_id):
		var s: Array = BUILDING_SIGN[kit_id]
		fascia = make_sign_label("", Vector3(float(s[0]), float(s[1]), float(s[2])), int(s[4]), float(s[3]), translator(sign_key))
	if fascia == null:
		return
	fascia.name = "FasciaSign"
	fascia.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fascia.modulate = Color("1b1b1b") if DARK_SIGNS.has(kit_id) else Color.WHITE
	bld.add_child(fascia)


func _build_pois() -> void:
	var parts: Array[Callable] = []
	for i: int in (data["pois"] as Array).size():
		parts.append(_poi.bind(i))
	_queue_parts(parts)


func _poi(i: int) -> void:
	var p: Dictionary = data["pois"][i]
	var kind: StringName = p["kind"]
	var pos: Vector3 = p["pos"]
	var fwd: Vector3 = p["forward"]
	var face: Vector3 = p["face"]
	var basis_face: Basis = Basis.looking_at(-face, Vector3.UP) if face.length_squared() > 0.0 else Basis.looking_at(fwd, Vector3.UP)
	var back: Vector3 = -face * 18.0
	match kind:
		&"toll":
			# Toll islands at real scale (KitDims, IRC SP:84): one beyond
			# each shoulder and one on a wide-enough median, so every lane
			# keeps clear room for a 2.6 m legal-width truck. (Per-lane booths need a widened plaza apron: road
			# geometry for the art pass.)
			var side_axis: Vector3 = Vector3(fwd.z, 0, -fwd.x)  # left of travel
			var booth_basis: Basis = Basis.looking_at(fwd, Vector3.UP)
			var offs: PackedFloat32Array = toll_island_offsets(float(p["half_width"]), float(p["median_w"]))
			for off: float in offs:
				_place(&"toll_booth", Transform3D(booth_basis, pos + side_axis * off), VIS_BUILDING)
			# Stage 8 D: the plaza office, on the left or right by POI id.
			var office: StringName = toll_office_for(p.get("road_class", &""))
			var dir: Vector3 = side_axis * (1.0 if variant_index(int(p.get("id", 0)), 2) == 0 else -1.0)
			var depth: float = 4.5
			var o_pos: Vector3 = pos + dir * (absf(offs[1]) + KitDims.TOLL_ISLAND_W * 0.5 + TOLL_OFFICE_GAP + depth)
			var o_bld: Node3D = _place(office, Transform3D(Basis.looking_at(dir, Vector3.UP), o_pos), VIS_BUILDING)
			_add_building_sign(o_bld, office, p.get("name_key", &""))
		&"weighbridge":
			_place(&"toll_booth", Transform3D(Basis.looking_at(fwd, Vector3.UP), pos + Vector3(fwd.z, 0, -fwd.x) * (float(p["half_width"]) + 3.0)), VIS_BUILDING)
		_:
			var kit_id: StringName = building_for(p)
			if kit_id != &"":
				var setback: float = YARD_SETBACK if at_yard_line(p, kit_id) else 1.0
				var bld: Node3D = _place(kit_id, Transform3D(basis_face, pos + back * setback), VIS_BUILDING)
				_add_building_sign(bld, kit_id, p.get("name_key", &""))
	# Name board at the roadside.
	var key: StringName = p.get("name_key", &"")
	if key != &"" and kind != &"toll":
		var board_pos: Vector3 = pos - face * 2.0 if face.length_squared() > 0.0 else pos
		var n: Node3D = _place(&"sign_board", Transform3D(Basis.looking_at(fwd, Vector3.UP), board_pos))
		if n != null:
			n.add_child(make_sign_label("", Vector3(0, 3.1, 0.05), 64, 600.0, translator(key)))
