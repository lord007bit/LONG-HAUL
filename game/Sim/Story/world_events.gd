class_name WorldEventState
extends RefCounted
## World events (stage-0 section 10, Stage 6): festivals, monsoon floods, fuel
## shocks and transport strikes. Each event is data (story.json
## "world_events"): regions, a duration and effects on the rest of the Sim:
##   diesel_mul   diesel price multiplier in the regions
##   pay_mul      contract pay multiplier for loads picked up there
##   board_mul    job-board size multiplier there (strikes thin the boards)
##   weather      forced weather condition id there (floods, cloudbursts)
## Events start from the calendar (a month of the compressed year), from a
## yearly chance (the `story` RNG stream) or from story effects. Only the
## active set is saved; the economy's diesel multipliers are derived from it.

var active: Dictionary = {}       # String id -> {"start": day, "end": day}
var rolled_year: int = -1         # last year the random events were drawn
var _random_days: Dictionary = {}  # String id -> start day this year (-1 = none)


static func cd() -> CareerData:
	return CareerData.shared()


static func defs() -> Dictionary:
	return cd().story.get("world_events", {})


static func def(id: String) -> Dictionary:
	return defs().get(id, {})


func is_active(id: String) -> bool:
	return active.has(id)


func regions_of(id: String) -> Array:
	var r: Array = def(id).get("regions", [])
	return WorldData.REGIONS if r.is_empty() else r


func _mul(field: String, region: StringName) -> float:
	var m: float = 1.0
	for id: String in active:
		var fx: Dictionary = def(id).get("effects", {})
		if fx.has(field) and regions_of(id).has(String(region)):
			m *= float(fx[field])
	return m


func diesel_mul(region: StringName) -> float:
	return _mul("diesel_mul", region)


func pay_mul(region: StringName) -> float:
	return _mul("pay_mul", region)


func board_mul(region: StringName) -> float:
	return _mul("board_mul", region)


## Forced weather condition index for a region (-1 = none).
func forced_weather(region: StringName) -> int:
	for id: String in SimSort.by_text_strings(active.keys()):
		var fx: Dictionary = def(id).get("effects", {})
		var w: String = String(fx.get("weather", ""))
		if w != "" and regions_of(id).has(String(region)):
			return WeatherState.CONDITION_IDS.find(StringName(w))
	return -1


## Starts an event now (no-op when already running). Returns its events.
func start(world: SimWorld, id: String) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	var d: Dictionary = def(id)
	if d.is_empty() or active.has(id):
		return out
	var day: int = world.clock.day()
	active[id] = {"start": day, "end": day + maxi(int(d.get("days", 3)), 1)}
	sync(world)
	apply_weather(world)
	out.append(SimEvent.new(&"world_event_started", world.clock.game_seconds,
		{"event": id, "title_key": String(d.get("title_key", "")), "regions": regions_of(id).duplicate()}))
	return out


## One game day: ends expired events, starts calendar events on the first
## day of their month and draws the yearly random events.
func daily(world: SimWorld, day: int) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	for id: String in SimSort.by_text_strings(active.keys()):
		if day >= int((active[id] as Dictionary)["end"]):
			active.erase(id)
			out.append(SimEvent.new(&"world_event_ended", world.clock.game_seconds,
				{"event": id, "title_key": String(def(id).get("title_key", ""))}))
	var month: int = (day / SimClock.DAYS_PER_MONTH + SimClock.START_MONTH) % 12
	var first_of_month: bool = day % SimClock.DAYS_PER_MONTH == 0
	var year: int = day / (SimClock.DAYS_PER_MONTH * 12)
	if year != rolled_year:
		rolled_year = year
		_roll_year(world, year)
	for id: String in SimSort.by_text_strings(defs().keys()):
		var d: Dictionary = def(id)
		var sched: Dictionary = d.get("schedule", {})
		if sched.is_empty():
			continue
		var on: bool = false
		if sched.has("month"):
			on = first_of_month and month == int(sched["month"])
		elif sched.has("random_day"):
			on = day == int(sched["random_day"])
		if on:
			out.append_array(start(world, id))
	for id: String in random_due(day):
		out.append_array(start(world, id))
	if not out.is_empty():
		sync(world)
	return out


## Random events get a start day this year (or none) from the story stream:
## {"chance": 0..1, "months": [..]}; the day is kept in a per-year table so
## save/load reproduces it.
func _roll_year(world: SimWorld, year: int) -> void:
	_random_days.clear()
	var rng: SimRng = world.rng.stream(&"story")
	for id: String in SimSort.by_text_strings(defs().keys()):
		var r: Dictionary = def(id).get("random", {})
		if r.is_empty():
			continue
		var months: Array = r.get("months", [])
		if months.is_empty() or rng.next_float() >= float(r.get("chance", 0.0)):
			_random_days[id] = -1
			continue
		var m: int = int(months[rng.next_int(0, months.size() - 1)])
		var idx: int = (m - SimClock.START_MONTH + 12) % 12
		_random_days[id] = year * SimClock.DAYS_PER_MONTH * 12 + idx * SimClock.DAYS_PER_MONTH + rng.next_int(0, SimClock.DAYS_PER_MONTH - 1)


## Random events due today.
func random_due(day: int) -> Array[String]:
	var out: Array[String] = []
	for id: String in SimSort.by_text_strings(_random_days.keys()):
		if int(_random_days[id]) == day:
			out.append(id)
	return out


## Derived state: the economy's per-region diesel multipliers.
func sync(world: SimWorld) -> void:
	var m: Dictionary = {}
	for r: StringName in WorldData.REGIONS:
		var x: float = diesel_mul(r)
		if x != 1.0:
			m[r] = x
	world.economy.event_diesel = m


## Holds forced weather (floods) in the event regions.
func apply_weather(world: SimWorld) -> void:
	if active.is_empty():
		return
	for i: int in WorldData.REGIONS.size():
		var c: int = forced_weather(WorldData.REGIONS[i])
		if c >= 0:
			world.weather.force(i, c)


func serialize() -> Dictionary:
	return {"active": active.duplicate(true), "rolled_year": rolled_year, "random_days": _random_days.duplicate()}


static func deserialize(d: Dictionary) -> WorldEventState:
	var s: WorldEventState = WorldEventState.new()
	var a: Dictionary = d.get("active", {})
	for k: Variant in a:
		var e: Dictionary = a[k]
		s.active[String(k)] = {"start": int(e.get("start", 0)), "end": int(e.get("end", 0))}
	s.rolled_year = int(d.get("rolled_year", -1))
	var rd: Dictionary = d.get("random_days", {})
	for k: Variant in rd:
		s._random_days[String(k)] = int(rd[k])
	return s
