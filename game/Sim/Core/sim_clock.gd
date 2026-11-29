class_name SimClock
extends RefCounted
## Deterministic game clock. Time only advances through advance(); there is no
## wall-clock access anywhere in Sim/ (architecture §6.2 rule 2).
## Unit: whole game-seconds (int, 64-bit).

const SECONDS_PER_MINUTE: int = 60
const SECONDS_PER_HOUR: int = 3600
const SECONDS_PER_DAY: int = 86400
## Seasonal compression (GDD section 3.1): one in-game month = 6 game days.
const DAYS_PER_MONTH: int = 6
## Month index (0 = January) at day 0. October: the cane-crushing season
## opens and the monsoon has just ended (provisional, Stage 2 report).
const START_MONTH: int = 9

var game_seconds: int = 0


func _init(start_seconds: int = 0) -> void:
	assert(start_seconds >= 0)
	game_seconds = start_seconds


func advance(seconds: int) -> void:
	if seconds < 0:
		push_error("SimClock.advance: negative step %d ignored" % seconds)
		return
	game_seconds += seconds


func day() -> int:
	return game_seconds / SECONDS_PER_DAY


func hour_of_day() -> int:
	return (game_seconds % SECONDS_PER_DAY) / SECONDS_PER_HOUR


func minute_of_hour() -> int:
	return (game_seconds % SECONDS_PER_HOUR) / SECONDS_PER_MINUTE


## 0 = January ... 11 = December.
func month_of_year() -> int:
	return (day() / DAYS_PER_MONTH + START_MONTH) % 12


## Calendar season: &"winter" (Nov-Feb), &"summer" (Mar-May),
## &"monsoon" (Jun-Sep), &"post_monsoon" (Oct).
func season() -> StringName:
	return season_of_month(month_of_year())


static func season_of_month(m: int) -> StringName:
	if m >= 5 and m <= 8:
		return &"monsoon"
	if m == 9:
		return &"post_monsoon"
	if m >= 2 and m <= 4:
		return &"summer"
	return &"winter"


## Sugar-cane crushing season, October to March (tractor-trolley traffic).
func is_cane_season() -> bool:
	var m: int = month_of_year()
	return m >= 9 or m <= 2


func serialize() -> Dictionary:
	return {"game_seconds": game_seconds}


static func deserialize(data: Dictionary) -> SimClock:
	return SimClock.new(int(data.get("game_seconds", 0)))
