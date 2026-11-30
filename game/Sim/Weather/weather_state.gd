class_name WeatherState
extends RefCounted
## Authoritative regional weather (architecture section 6: Sim/Weather).
## One condition per region, re-drawn hourly from season-and-region tables
## with the `weather` RNG stream; road wetness integrates rain and dries in
## sun. Game/World reads it for sky, fog, rain particles and the wet-road
## surface tag (D-16 wet braking). Deterministic and serialisable.

enum Condition { CLEAR, HAZE, CLOUDY, RAIN, HEAVY_RAIN, FOG }

const CONDITION_IDS: Array[StringName] = [&"clear", &"haze", &"cloudy", &"rain", &"heavy_rain", &"fog"]
## Weights [clear, haze, cloudy, rain, heavy_rain, fog] per season; monsoon
## splits by region: Konkan and the ghats are very wet, the Deccan rain
## shadow (Marathwada, Vidarbha, Desh plateau) much less so.
const TABLE: Dictionary = {
	&"winter": [55, 20, 12, 2, 0, 11],
	&"summer": [60, 30, 8, 2, 0, 0],
	&"post_monsoon": [45, 15, 25, 12, 3, 0],
	&"monsoon": [6, 0, 32, 40, 22, 0],
	&"monsoon_konkan": [2, 0, 16, 40, 42, 0],
	&"monsoon_deccan": [12, 0, 40, 36, 12, 0],
}
const RAIN: Array[float] = [0.0, 0.0, 0.0, 0.45, 1.0, 0.0]
const VISIBILITY_M: Array[float] = [8000.0, 2500.0, 6000.0, 1500.0, 450.0, 180.0]
## Fog only forms overnight and in the morning.
const FOG_HOURS: Vector2i = Vector2i(0, 9)
## Wetness is kept in integer thousandths so save/load is exact.
const DRY_PER_HOUR: int = 120
const DRY_PER_HOUR_SUMMER: int = 220
const WET_SURFACE_THRESHOLD: int = 300

var condition: PackedInt32Array = []
var hours_left: PackedInt32Array = []
## 0 = dry road, 1000 = standing water.
var wetness: PackedInt32Array = []


func _init() -> void:
	var n: int = WorldData.REGIONS.size()
	condition.resize(n)
	hours_left.resize(n)
	wetness.resize(n)


static func table_for(season: StringName, region: StringName) -> Array:
	if season == &"monsoon":
		if region == &"konkan":
			return TABLE[&"monsoon_konkan"]
		if region == &"marathwada" or region == &"vidarbha" or region == &"desh":
			return TABLE[&"monsoon_deccan"]
	return TABLE[season]


## Advance one game hour. `hour` is the hour of day just reached.
func step_hour(clock: SimClock, rng: SimRng) -> void:
	var season: StringName = clock.season()
	var hour: int = clock.hour_of_day()
	for r: int in WorldData.REGIONS.size():
		if hours_left[r] <= 0:
			condition[r] = _draw(table_for(season, WorldData.REGIONS[r]), hour, rng)
			hours_left[r] = rng.next_int(2, 8)
		elif condition[r] == Condition.FOG and (hour < FOG_HOURS.x or hour > FOG_HOURS.y):
			condition[r] = Condition.HAZE
		hours_left[r] -= 1
		var rain: float = RAIN[condition[r]]
		if rain > 0.0:
			wetness[r] = mini(1000, wetness[r] + int(350.0 * rain) + 100)
		else:
			wetness[r] = maxi(0, wetness[r] - (DRY_PER_HOUR_SUMMER if season == &"summer" else DRY_PER_HOUR))


static func _draw(weights: Array, hour: int, rng: SimRng) -> int:
	var total: int = 0
	for w: Variant in weights:
		total += int(w)
	var pick: int = rng.next_int(0, total - 1)
	var c: int = 0
	for i: int in weights.size():
		c += int(weights[i])
		if pick < c:
			if i == Condition.FOG and (hour < FOG_HOURS.x or hour > FOG_HOURS.y):
				return Condition.HAZE
			return i
	return Condition.CLEAR


## Holds region `r` at condition `c` for the next hour (world events: floods
## and cloudbursts keep raining while they last).
func force(r: int, c: int) -> void:
	condition[r] = c
	hours_left[r] = maxi(hours_left[r], 1)
	if RAIN[c] > 0.0:
		wetness[r] = maxi(wetness[r], 600)


func condition_at(region: StringName) -> int:
	return condition[maxi(WorldData.REGIONS.find(region), 0)]


func condition_id(region: StringName) -> StringName:
	return CONDITION_IDS[condition_at(region)]


func rain_intensity(region: StringName) -> float:
	return RAIN[condition_at(region)]


func visibility_m(region: StringName) -> float:
	return VISIBILITY_M[condition_at(region)]


## 0..1.
func wetness_at(region: StringName) -> float:
	return float(wetness[maxi(WorldData.REGIONS.find(region), 0)]) / 1000.0


## Surface tag for dry asphalt in this region (TyreModel.SURFACE_MU keys).
func asphalt_surface(region: StringName) -> StringName:
	return &"asphalt_wet" if wetness[maxi(WorldData.REGIONS.find(region), 0)] >= WET_SURFACE_THRESHOLD else &"asphalt_dry"


func serialize() -> Dictionary:
	return {"condition": Array(condition), "hours_left": Array(hours_left), "wetness_milli": Array(wetness)}


static func deserialize(data: Dictionary) -> WeatherState:
	var s: WeatherState = WeatherState.new()
	var c: Array = data.get("condition", [])
	var h: Array = data.get("hours_left", [])
	var w: Array = data.get("wetness_milli", [])
	for i: int in mini(c.size(), s.condition.size()):
		s.condition[i] = int(c[i])
	for i: int in mini(h.size(), s.hours_left.size()):
		s.hours_left[i] = int(h[i])
	for i: int in mini(w.size(), s.wetness.size()):
		s.wetness[i] = int(w[i])
	return s
