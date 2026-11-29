class_name TollTariff
extends RefCounted
## Toll charges in paise [R9]: per-real-km rates by axle class from
## road_classes.json poi_rules, the expressway 2-axle rate on expressway
## plazas, 1.25x when paid without a FASTag, rounded to the nearest Rs 5 as
## printed on NHAI fee boards.

const NO_FASTAG_FACTOR: float = 1.25
const ROUND_PAISE: int = 500

enum AxleClass { TWO_AXLE, THREE_AXLE, MULTI_AXLE }


static func axle_class_for(axles: int) -> AxleClass:
	if axles <= 2:
		return AxleClass.TWO_AXLE
	if axles == 3:
		return AxleClass.THREE_AXLE
	return AxleClass.MULTI_AXLE


static func rate_paise_per_km(rules: Dictionary, axle: AxleClass, road_class: StringName) -> int:
	var rates: Dictionary = rules.get("toll_rate_paise_per_real_km", {})
	match axle:
		AxleClass.TWO_AXLE:
			if road_class == &"expressway" and rates.has("expressway_2_axle"):
				return int(rates["expressway_2_axle"])
			return int(rates.get("2_axle", 500))
		AxleClass.THREE_AXLE:
			return int(rates.get("3_axle", 550))
		_:
			return int(rates.get("multi_axle", 800))


static func charge_paise(rules: Dictionary, poi: RoadPoi, axle: AxleClass, has_fastag: bool = true) -> int:
	if poi.kind != RoadPoi.KIND_TOLL:
		return 0
	var raw: float = poi.charge_real_km * float(rate_paise_per_km(rules, axle, poi.road_class))
	if not has_fastag:
		raw *= NO_FASTAG_FACTOR
	return int(roundf(raw / float(ROUND_PAISE))) * ROUND_PAISE
