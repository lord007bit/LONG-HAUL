class_name ContractPricing
extends RefCounted
## Freight pricing (contracts-cargo section 5):
##   base    = max(rate/t-km x tonnes x econ km x haul discount,
##                 class floor/km x econ km)
##   payment = base x urgency x risk x relationship x competition x demand
##             x tag premiums, rounded to Rs 50.
## Anchors (cal): Rs 3.78 per tonne-km average [R12]; truck per-km floors
## LCV 30-45, ICV 45-65, MCV 55-75, 10-wheeler 65-85, MAV 80-110 [R14].
## Example: 6 t over 330 km in an ICV -> about Rs 16,000.

const CLASS_ORDER: Array[StringName] = [&"lcv_s", &"lcv", &"icv", &"mcv", &"hcv", &"mav", &"tractor"]


static func cd() -> CareerData:
	return CareerData.shared()


## Rate in paise per tonne-km for a cargo (cargo override, else its class).
static func rate_paise_per_tkm(cargo: StringName, cargo_class: StringName) -> int:
	var e: Dictionary = cd().economy
	var per: Dictionary = e["cargo_rate_paise_per_tkm"]
	if per.has(String(cargo)):
		return int(per[String(cargo)])
	return int((e["rate_paise_per_tkm"] as Dictionary).get(String(cargo_class), 378))


## Long-haul discount on the tonne-km part: 0 below 300 km, up to 15 % at 1000 km.
static func haul_discount(econ_km: int) -> float:
	var h: Dictionary = cd().economy["haul_discount"]
	var f: float = clampf((float(econ_km) - float(h["from_km"])) / (float(h["to_km"]) - float(h["from_km"])), 0.0, 1.0)
	return 1.0 - f * float(h["max"])


static func floor_paise_per_km(vclass: StringName) -> int:
	return int(cd().vehicle_class(vclass).get("floor_paise_per_km", 4800))


## Base freight before modifiers (paise, unrounded).
static func base_paise(econ_km: int, weight_kg: int, cargo: StringName, cargo_class: StringName, vclass: StringName) -> int:
	var tkm: float = float(rate_paise_per_tkm(cargo, cargo_class)) * float(weight_kg) / 1000.0 * float(econ_km) * haul_discount(econ_km)
	var fl: float = float(floor_paise_per_km(vclass)) * float(econ_km)
	return int(maxf(tkm, fl))


## Full price with modifiers {urgency, risk, relationship, competition,
## demand, premium}; each defaults to 1. Rounded to Rs 50 (min Rs 500).
static func price(econ_km: int, weight_kg: int, cargo: StringName, cargo_class: StringName, vclass: StringName,
		mods: Dictionary = {}) -> int:
	var p: float = float(base_paise(econ_km, weight_kg, cargo, cargo_class, vclass))
	for k: String in ["urgency", "risk", "relationship", "competition", "demand", "premium"]:
		p *= float(mods.get(k, 1.0))
	return round_paise(int(p))


static func round_paise(paise: int) -> int:
	var step: int = int(cd().contracts["round_inr"]) * 100
	return maxi(int(roundf(float(paise) / float(step))) * step, 500 * 100)


## Bounds the board guarantees for any offer (pricing-bounds test):
## at least the class floor (after the lowest modifiers) and at most
## base x the highest modifier product.
static func bounds(econ_km: int, weight_kg: int, cargo: StringName, cargo_class: StringName, vclass: StringName) -> Vector2i:
	var c: Dictionary = cd().contracts
	var base: float = float(base_paise(econ_km, weight_kg, cargo, cargo_class, vclass))
	var lo: float = base * float(c["relationship"][0]) * float(cd().economy["competition"][0])
	var hi: float = base * float(c["urgency"][1]) * float(c["risk"][1]) * float(c["relationship"][1]) \
		* float(cd().economy["competition"][1]) * float(cd().economy["starved_premium"]) * 1.6 * 1.5
	return Vector2i(round_paise(int(lo)) - 5000, round_paise(int(hi)) + 5000)


## Vehicle class that a truck spec belongs to (GVW; tractors by role).
static func class_of_spec(s: TruckSpec, is_tractor: bool) -> StringName:
	if is_tractor:
		return &"tractor"
	for v: Variant in cd().economy["vehicle_classes"]:
		var vd: Dictionary = v
		if StringName(vd["id"]) != &"tractor" and s.gvw_kg <= float(vd["max_gvw_kg"]):
			return StringName(vd["id"])
	return &"mav"


static func class_rank(vclass: StringName) -> int:
	return CLASS_ORDER.find(vclass)


## Smallest rigid class that carries `weight_kg` (typical payload ~ 62 % of GVW).
static func class_for_weight(weight_kg: int) -> StringName:
	for v: Variant in cd().economy["vehicle_classes"]:
		var vd: Dictionary = v
		if StringName(vd["id"]) == &"tractor":
			continue
		if float(weight_kg) <= float(vd["max_gvw_kg"]) * 0.62:
			return StringName(vd["id"])
	return &"mav"


## Highway diesel use in km per litre for a class at a load fraction.
static func kmpl(vclass: StringName, load_frac: float) -> float:
	var r: Array = cd().vehicle_class(vclass).get("kmpl", [4.5, 5.5])
	return lerpf(float(r[1]), float(r[0]), clampf(load_frac, 0.0, 1.0))
