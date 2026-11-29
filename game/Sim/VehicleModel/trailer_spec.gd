class_name TrailerSpec
extends RefCounted
## Semi-trailer data (res://Data/Vehicles/trailers.json, vehicles-physics
## §3.9). Positions are measured from the trailer's front face along its
## length; the kingpin sits kingpin_from_front behind it. The trailer is held
## at the kingpin (by the tractor's fifth wheel, or its landing legs when
## parked) and its axle group. Pure; values (cal).

const DESIGN_DECEL: float = 4.5              # brake sizing at max payload (m/s²)
const KERB_COG_FRACTION: float = 0.55        # of length, from the front
const KERB_COG_H: float = 1.0

var id: StringName
var name_key: StringName
var length_m: float = 12.0
var width_m: float = 2.5
var kingpin_from_front_m: float = 1.0
var plate_height_m: float = 1.25
var deck_height_m: float = 1.35
var body_h_m: float = 0.0
var kerb_mass_kg: float = 6000.0
var max_payload_kg: float = 30000.0
var payload_kg: float = 0.0
var payload_cog_from_front_m: float = -1.0   # < 0 = centred on the deck
var cargo_cog_above_deck_m: float = 0.8
var cda_add_m2: float = 2.0
var axles: Array[TruckSpec.AxleSpec] = []    # offset_m = from the front face
var legs_from_kingpin_m: float = 2.0
var classes: Array[StringName] = []
var compartments: int = 1
var baffles: bool = false
var reefer_unit: bool = false
var odc: bool = false
var requires_gcw_kg: float = 0.0
var price_inr: int = 0
var wheel_radius_m: float = 0.52
var tyre: TyreModel
var brake_torque_per_wheel_nm: float = 0.0
var has_abs: bool = false


static func from_dict(d: Dictionary, p_payload_kg: float = 0.0) -> TrailerSpec:
	var t: TrailerSpec = TrailerSpec.new()
	t.id = StringName(d["id"])
	t.name_key = StringName(d["name_key"])
	t.length_m = float(d["length"])
	t.width_m = float(d["width"])
	t.kingpin_from_front_m = float(d["kingpin_from_front"])
	t.plate_height_m = float(d["plate_height"])
	t.deck_height_m = float(d["deck_height"])
	t.body_h_m = float(d.get("body_h", 0.0))
	t.kerb_mass_kg = float(d["kerb_kg"])
	t.max_payload_kg = float(d["max_payload_kg"])
	t.payload_kg = p_payload_kg
	t.cda_add_m2 = float(d.get("cda_add", 2.0))
	t.legs_from_kingpin_m = float(d.get("legs_from_kingpin", 2.0))
	t.compartments = int(d.get("compartments", 1))
	t.baffles = bool(d.get("baffles", false))
	t.reefer_unit = bool(d.get("reefer_unit", false))
	t.odc = bool(d.get("odc", false))
	t.requires_gcw_kg = float(d.get("requires_gcw_kg", 0.0))
	t.price_inr = int(d.get("price_inr", 0))
	for c: Variant in d.get("classes", []):
		t.classes.append(StringName(c))
	for ad: Dictionary in d["axles"]:
		var a: TruckSpec.AxleSpec = TruckSpec.AxleSpec.new()
		a.offset_m = float(ad["offset"])
		a.dual = bool(ad.get("dual", true))
		a.track_m = float(ad.get("track", 1.85))
		a.suspension = StringName(ad.get("susp", "leaf_bogie"))
		a.bogie = int(ad.get("bogie", 0))
		a.liftable = bool(ad.get("lift", false))
		a.steered = false
		a.driven = false
		t.axles.append(a)
	t.cargo_cog_above_deck_m = clampf(t.body_h_m * 0.4, 0.5, 1.4) if t.body_h_m > 0.0 else 0.6
	t.tyre = TyreModel.preset(&"radial_highway")
	# Brakes sized for DESIGN_DECEL with the full payload, shared by the axle
	# group (the kingpin share is braked by the tractor).
	var axle_mass: float = t.axle_group_load_kg(t.max_payload_kg)
	t.brake_torque_per_wheel_nm = DESIGN_DECEL * axle_mass * t.wheel_radius_m / float(t.axles.size() * 2)
	t.tyre.load_nominal_n = maxf(axle_mass * LongitudinalSim.G / float(t.axles.size() * 2), 20000.0)
	return t


func total_mass() -> float:
	return kerb_mass_kg + payload_kg


## Centroid of the axle group from the front face (m).
func axle_group_x() -> float:
	var s: float = 0.0
	for a: TruckSpec.AxleSpec in axles:
		s += a.offset_m
	return s / float(maxi(axles.size(), 1))


func payload_cog_x() -> float:
	return payload_cog_from_front_m if payload_cog_from_front_m >= 0.0 else length_m * 0.5


## Combined CoG from the front face (m).
func cog_x(p_payload: float = -1.0) -> float:
	var p: float = payload_kg if p_payload < 0.0 else p_payload
	var m: float = kerb_mass_kg + p
	return (kerb_mass_kg * length_m * KERB_COG_FRACTION + p * payload_cog_x()) / m


func cog_height_m() -> float:
	var m: float = total_mass()
	return (kerb_mass_kg * KERB_COG_H + payload_kg * (deck_height_m + cargo_cog_above_deck_m)) / m


## Static kingpin load (kg) by the moment balance about the axle group.
func kingpin_load_kg(p_payload: float = -1.0) -> float:
	var p: float = payload_kg if p_payload < 0.0 else p_payload
	var span: float = axle_group_x() - kingpin_from_front_m
	if span <= 0.0:
		return 0.0
	return (kerb_mass_kg + p) * (axle_group_x() - cog_x(p)) / span


func axle_group_load_kg(p_payload: float = -1.0) -> float:
	var p: float = payload_kg if p_payload < 0.0 else p_payload
	return kerb_mass_kg + p - kingpin_load_kg(p)


func axle_load_kg(_axle: int) -> float:
	return axle_group_load_kg() / float(maxi(axles.size(), 1))


func static_wheel_load_n(axle: int) -> float:
	return axle_load_kg(axle) * LongitudinalSim.G * 0.5


## Largest payload whose axle group and kingpin loads stay within legal
## limits for the group size and the tractor's design kingpin load.
func legal_payload_kg(tractor_kingpin_kg: float) -> float:
	var group_lim: float = TruckCatalog.CMVR_TANDEM_KG if axles.size() == 2 else TruckCatalog.CMVR_TRIDEM_KG
	if axles.size() == 1:
		group_lim = TruckCatalog.CMVR_SINGLE_DUAL_TYRE_KG
	if axles.size() > 3:
		return max_payload_kg
	var lo: float = 0.0
	var hi: float = max_payload_kg
	for _i: int in 40:
		var mid: float = (lo + hi) * 0.5
		if axle_group_load_kg(mid) <= group_lim and kingpin_load_kg(mid) <= tractor_kingpin_kg:
			lo = mid
		else:
			hi = mid
	return lo
