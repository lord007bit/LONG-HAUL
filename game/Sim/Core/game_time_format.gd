class_name GameTimeFormat
extends RefCounted
## Game date/time formatting arguments (ui-ux-plan §6), kept separate from the
## clock arithmetic in SimClock. Returns placeholder dictionaries for String IDs
## (FMT_DAY_TIME, FMT_DURATION_HM); the words live in MasterText.csv, so a
## locale can reorder them. Digits are ASCII in every locale for now; a
## per-locale digit system would be a Stage L decision.


## {"day": 1-based day number, "time": "HH:MM" 24-hour} for FMT_DAY_TIME.
static func day_time_args(game_seconds: int) -> Dictionary:
	var s: int = maxi(game_seconds, 0)
	var day: int = s / SimClock.SECONDS_PER_DAY + 1
	var hh: int = (s % SimClock.SECONDS_PER_DAY) / SimClock.SECONDS_PER_HOUR
	var mm: int = (s % SimClock.SECONDS_PER_HOUR) / SimClock.SECONDS_PER_MINUTE
	return {"day": day, "time": clock_hhmm(hh, mm)}


## Zero-padded 24-hour clock text, e.g. 6, 5 -> "06:05".
static func clock_hhmm(hours: int, minutes: int) -> String:
	return "%02d:%02d" % [clampi(hours, 0, 23), clampi(minutes, 0, 59)]


## {"hours", "minutes"} for FMT_DURATION_HM. Negative durations clamp to 0;
## hours are not wrapped (a 30 h trip shows 30 h).
static func duration_args(total_minutes: int) -> Dictionary:
	var m: int = maxi(total_minutes, 0)
	return {"hours": m / 60, "minutes": m % 60}
