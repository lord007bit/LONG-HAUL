class_name SimClock
extends RefCounted
## Deterministic game clock. Time only advances through advance(); there is no
## wall-clock access anywhere in Sim/ (architecture §6.2 rule 2).
## Unit: whole game-seconds (int, 64-bit).

const SECONDS_PER_MINUTE: int = 60
const SECONDS_PER_HOUR: int = 3600
const SECONDS_PER_DAY: int = 86400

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


func serialize() -> Dictionary:
	return {"game_seconds": game_seconds}


static func deserialize(data: Dictionary) -> SimClock:
	return SimClock.new(int(data.get("game_seconds", 0)))
