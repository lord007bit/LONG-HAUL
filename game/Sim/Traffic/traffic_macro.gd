class_name TrafficMacro
extends RefCounted
## Macro traffic state (stage-0 report section 10: "traffic macro state lives
## in Sim/"). Decides how much traffic and which mix each road context has at
## a given hour, season and weather; Game/Traffic only spawns and drives the
## agents that make it visible. Regional congestion drifts hourly using the
## `traffic_macro` RNG stream. Deterministic and serialisable.

const CLASSES: Array[StringName] = [&"two_wheeler", &"car", &"auto", &"bus", &"truck", &"tractor", &"cycle"]
enum Kind { TWO_WHEELER, CAR, AUTO, BUS, TRUCK, TRACTOR, CYCLE }
## Relative traffic volume by hour of day (1.0 = daytime base).
const DIURNAL: Array[float] = [0.35, 0.3, 0.28, 0.28, 0.35, 0.5, 0.75, 0.95, 1.1, 1.1, 1.0, 1.0,
	1.0, 1.0, 1.0, 1.0, 1.05, 1.15, 1.2, 1.1, 0.9, 0.7, 0.55, 0.45]
## Night (22:00-05:59): highways belong to trucks; two-wheelers, cycles and
## autos mostly go home.
const NIGHT_FACTOR: Array[float] = [0.35, 0.8, 0.4, 0.8, 1.6, 0.4, 0.15]
const RAIN_FACTOR: Array[float] = [0.65, 1.0, 0.9, 1.0, 1.0, 0.8, 0.4]
const CANE_TRACTOR_FACTOR: float = 1.8
## Regions where cane tractor-trolleys crowd the roads in season.
const CANE_REGIONS: Array[StringName] = [&"marathwada", &"desh", &"southern"]
const CONGESTION_MIN: int = 800
const CONGESTION_MAX: int = 1200

var mix_table: Dictionary = {}
## Per region, thousandths (1000 = normal).
var congestion: PackedInt32Array = []


func _init(world_data: WorldData = null) -> void:
	var wd: WorldData = world_data if world_data != null else WorldData.shared()
	var doc: Dictionary = wd.traffic_mix()
	for k: Variant in doc.keys():
		if str(k).begins_with("_") or str(k) == "classes":
			continue
		var row: PackedFloat32Array = []
		for v: Variant in doc[k]:
			row.append(float(v))
		mix_table[StringName(str(k))] = row
	congestion.resize(WorldData.REGIONS.size())
	congestion.fill(1000)


static func is_night(hour: int) -> bool:
	return hour >= 22 or hour < 6


## Presence shares (sum 1) for a road context under the given conditions.
func shares(context: StringName, hour: int = 12, rain: float = 0.0, cane_season: bool = false, region: StringName = &"") -> PackedFloat32Array:
	var base: PackedFloat32Array = mix_table.get(context, mix_table.get(&"nh_rural", PackedFloat32Array()))
	var out: PackedFloat32Array = base.duplicate()
	var night: bool = is_night(hour)
	for i: int in out.size():
		if night:
			out[i] *= NIGHT_FACTOR[i]
		if rain > 0.0:
			out[i] *= lerpf(1.0, RAIN_FACTOR[i], clampf(rain, 0.0, 1.0))
	if cane_season and CANE_REGIONS.has(region):
		out[Kind.TRACTOR] *= CANE_TRACTOR_FACTOR
	var sum: float = 0.0
	for v: float in out:
		sum += v
	if sum > 0.0:
		for i: int in out.size():
			out[i] /= sum
	return out


## Target vehicles per km of road (both directions) for a segment.
func density_per_km(seg: RoadSegment, hour: int, rain: float, region: StringName) -> float:
	var r: int = maxi(WorldData.REGIONS.find(region), 0)
	var weather: float = lerpf(1.0, 0.8, clampf(rain, 0.0, 1.0))
	return seg.density_per_km * DIURNAL[clampi(hour, 0, 23)] * float(congestion[r]) / 1000.0 * weather


## Hourly drift of regional congestion (bounded random walk).
func step_hour(rng: SimRng) -> void:
	for r: int in congestion.size():
		congestion[r] = clampi(congestion[r] + rng.next_int(-60, 60), CONGESTION_MIN, CONGESTION_MAX)


## Deficit-weighted class choice: spawns favour the classes furthest below
## their target share among the agents present, so presence (not spawn
## rate) converges to `shares` even though slow vehicles linger longer.
## `u` is a uniform draw in [0, 1) from the caller's RNG.
static func pick_class(target: PackedFloat32Array, present: PackedInt32Array, u: float) -> int:
	var n: int = 0
	for c: int in present:
		n += c
	var weights: PackedFloat32Array = []
	weights.resize(target.size())
	var total: float = 0.0
	for i: int in target.size():
		var w: float = maxf(target[i] * float(n + 1) - float(present[i] if i < present.size() else 0), 0.0)
		weights[i] = w
		total += w
	if total <= 0.0:
		weights = target
		total = 0.0
		for v: float in target:
			total += v
	var x: float = u * total
	for i: int in weights.size():
		x -= weights[i]
		if x < 0.0:
			return i
	return weights.size() - 1


func serialize() -> Dictionary:
	return {"congestion": Array(congestion)}


func load_state(data: Dictionary) -> void:
	var c: Array = data.get("congestion", [])
	for i: int in mini(c.size(), congestion.size()):
		congestion[i] = int(c[i])
