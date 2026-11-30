class_name RoadRoute
extends RefCounted
## Result of RoadRouter.find(): an ordered chain of segments through nodes.

var found: bool = false
## Node ids from start to goal (segments.size() + 1 entries when found).
var nodes: PackedInt32Array = []
## Segment ids in travel order.
var segments: PackedInt32Array = []
## +1 when the segment is driven a->b, -1 when b->a.
var directions: PackedInt32Array = []
var real_km: float = 0.0
var game_m: float = 0.0
## Truck driving time at class speed limits, real hours.
var hours: float = 0.0
## Tolls, dhabas, fuel and sites passed, in travel order (RoadPoi).
var pois: Array[RoadPoi] = []
## Real km driven by the end of each segment (filled by cumulative_km()).
var _cum_km: PackedFloat64Array = []


## Running real-km total at the end of every segment, built once per route
## (callers: the main thread only; FleetSim.position, promotion).
func cumulative_km(net: RoadNetwork) -> PackedFloat64Array:
	if _cum_km.size() != segments.size():
		var cum: PackedFloat64Array = PackedFloat64Array()
		cum.resize(segments.size())
		var acc: float = 0.0
		for i: int in segments.size():
			acc += net.segments[segments[i]].real_km
			cum[i] = acc
		_cum_km = cum
	return _cum_km


func toll_plazas() -> Array[RoadPoi]:
	var out: Array[RoadPoi] = []
	for p: RoadPoi in pois:
		if p.kind == RoadPoi.KIND_TOLL:
			out.append(p)
	return out


func toll_paise(rules: Dictionary, axle: TollTariff.AxleClass, has_fastag: bool = true) -> int:
	var sum: int = 0
	for p: RoadPoi in toll_plazas():
		sum += TollTariff.charge_paise(rules, p, axle, has_fastag)
	return sum


## Diesel price used for route quotes until the fuel economy lands
## (research log: ₹97.83/L, Maharashtra 2025).
const DIESEL_PAISE_PER_LITRE: int = 9783
## Loaded ICV (Sahyadri LP 1109 class) highway consumption.
const DEFAULT_KM_PER_LITRE_X10: int = 55


## Route-panel view-model (UI never computes money). Fuel litres are rounded
## up; all money is int paise.
func quote(rules: Dictionary, axle: TollTariff.AxleClass, from_key: StringName, to_key: StringName,
		km_per_litre_x10: int = DEFAULT_KM_PER_LITRE_X10, has_fastag: bool = true) -> Dictionary:
	var litres: int = ceili(real_km * 10.0 / float(maxi(km_per_litre_x10, 1)))
	var fuel: int = Money.mul_ratio(Money.rupees(litres), DIESEL_PAISE_PER_LITRE, 100)
	var toll: int = toll_paise(rules, axle, has_fastag)
	var stops: Array[StringName] = []
	for p: RoadPoi in pois:
		if (p.kind == RoadPoi.KIND_DHABA or p.kind == &"vishram_ghar") and p.name_key != &"" and not stops.has(p.name_key):
			stops.append(p.name_key)
	return {"from_key": from_key, "to_key": to_key, "econ_km": roundi(real_km), "minutes": roundi(hours * 60.0),
		"toll_paise": toll, "fuel_litres": litres, "fuel_paise": fuel, "total_paise": toll + fuel,
		"rest_stops": stops.slice(0, 6), "tolls": toll_plazas().size()}
