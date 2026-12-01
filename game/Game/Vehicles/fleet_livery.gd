class_name FleetLivery
extends RefCounted
## Company livery on promoted fleet trucks (business-economy.md "Physical
## promotion": company livery, driver name tag). A promoted truck is drawn as
## its real model and fitted body (TruckVisual) in the company colours, with
## a contrasting band along the cab sides and the driver's name on both doors.
## The company colours are the owner's own truck paint (FleetSim.
## promotion_candidates), so no save field is involved.

const BAND_H_M: float = 0.12
const LIGHT_LUMA: float = 0.55
const BAND_ON_DARK: Color = Color("f2f2f0")
const BAND_ON_LIGHT: Color = Color("2b2f36")


## Band and lettering colour that reads against `livery`.
static func band_color(livery: Color) -> Color:
	return BAND_ON_LIGHT if livery.get_luminance() > LIGHT_LUMA else BAND_ON_DARK


static func spec_for(model: StringName, body: StringName) -> TruckSpec:
	if not TruckCatalog.shared().ids().has(model):
		return null
	var ft: FleetTruck = FleetTruck.new()
	ft.model = model
	ft.body_id = body
	return ft.build_spec(TruckCatalog.shared())


## The livery visual, or null for an unknown model. Node names: "Livery" (the
## TruckVisual root), "LiveryBand_L/R", "NameTag_L/R".
static func build(model: StringName, body: StringName, livery: Color, driver_name: String) -> TruckVisual:
	var spec: TruckSpec = spec_for(model, body)
	if spec == null:
		return null
	var v: TruckVisual = TruckVisual.build(spec, livery, null, false)   # no cab interior on traffic
	v.name = &"Livery"
	var g: float = -WheelRig.ORIGIN_HEIGHT
	var front_z: float = spec.wheelbase_m * 0.5 + spec.front_overhang_m
	var band: Color = band_color(livery)
	var band_y: float = g + spec.seat_offset.y - 0.30 - BAND_H_M * 0.5 - 0.04
	var cab_mid_z: float = front_z - spec.cab_length_m * 0.5
	for side: int in 2:
		var sx: float = 1.0 if side == 0 else -1.0
		var tag: String = "L" if side == 0 else "R"
		var b: MeshInstance3D = MeshInstance3D.new()
		var bm: BoxMesh = BoxMesh.new()
		bm.size = Vector3(0.01, BAND_H_M, spec.cab_length_m - 0.12)
		b.mesh = bm
		b.material_override = TruckVisual.mat(band)
		b.position = Vector3(sx * (spec.width_m * 0.5 + 0.006), band_y, cab_mid_z)
		b.name = StringName("LiveryBand_" + tag)
		v.add_child(b)
		if driver_name != "":
			var l: LocLabel3D = LocLabel3D.new()
			l.text_source = func() -> String: return LocaleService.person_name(driver_name)   # painted name, in the player's script
			l.text = String(l.text_source.call())
			l.font = ThemeFactory.world_text_font()
			l.font_size = 40
			l.pixel_size = 0.004
			l.modulate = band
			l.outline_modulate = livery.darkened(0.6)
			l.outline_size = 6
			l.double_sided = false
			l.position = Vector3(sx * (spec.width_m * 0.5 + 0.012), band_y - 0.16, front_z - spec.cab_length_m * 0.45)
			l.rotation = Vector3(0, sx * PI * 0.5, 0)
			l.name = StringName("NameTag_" + tag)
			v.add_child(l)
	v.set_meta(&"agent_offset", Vector3(0, WheelRig.ORIGIN_HEIGHT, -(front_z - spec.length_m * 0.5)))
	return v


## Agent transform (ground, vehicle centre) -> visual transform (the visual's
## origin is mid-wheelbase, ORIGIN_HEIGHT above the ground).
static func agent_offset(v: Node3D) -> Transform3D:
	return Transform3D(Basis.IDENTITY, v.get_meta(&"agent_offset", Vector3.ZERO) as Vector3)
