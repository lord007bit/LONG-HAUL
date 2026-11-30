class_name SimWorld
extends RefCounted
## Root of all authoritative game state (architecture §6). Owns the clock, the
## RNG streams and the module states. Built only from injected inputs, so the
## same seed + the same commands + the same ticks give the same state_hash().

## v3 (Stage 3): fleet (owned trucks, loans, dealer listings) and the
## depreciation / customisation / asset_disposal accounts. v2 saves load
## with an empty fleet and the missing accounts added (migrate()).
## v4 (Stage 4): RPG profile, economy stockpiles, contracts, story and the
## per-truck fuel level. v3 saves load as a fresh Khalasi profile with
## half-full stockpiles, the story started and every tank full.
## v5 (Stage 5): the company (drivers, fleet trips, depots, tax periods) and
## the business accounts. v4 saves load as an unregistered stage-1 company.
## v6 (Stage 6 follow-up): the bank's cash-credit line and the protected
## original truck. v5 saves get a fresh line (limit from their ledger) and
## their first truck, if still owned, as the original.
const SAVE_VERSION: int = 6
## Guard against runaway event cascades in post-processing.
const MAX_FOLLOW_UPS: int = 200
## Upper bound of game days processed by one tick() call (long sleeps).
const MAX_DAYS_PER_TICK: int = 400

var clock: SimClock
var rng: SimRngSet
var ledger: Ledger
## Stage 2: regional weather and macro traffic, stepped every game hour.
var weather: WeatherState
var traffic: TrafficMacro
## Stage 3: owned trucks, truck finance and dealer stock.
var fleet: FleetState = FleetState.new()
## Stage 4: the owner-driver (RPG), the industrial economy, contracts and
## the quest engine.
var profile: RpgProfile = RpgProfile.new()
var economy: EconomyState = EconomyState.new()
var contracts: ContractState = ContractState.new()
var story: StoryState = StoryState.new()
## Stage 5: the company (drivers, AI fleet trips, depots).
var business: BusinessState = BusinessState.new()
## Stage 6: world events (festivals, floods, fuel shocks, strikes).
var events: WorldEventState = WorldEventState.new()
## Stage 6 follow-up: the cash-credit (overdraft) line.
var credit: CreditLine = CreditLine.new()
var ids: Ids = Ids.new()
var career_name_key: StringName = &""
var event_log: Array[SimEvent] = []
var _event_log_limit: int = 500


func _init(seed_value: int = 0, start_seconds: int = 0) -> void:
	clock = SimClock.new(start_seconds)
	rng = SimRngSet.new(seed_value)
	ledger = Ledger.new()
	weather = WeatherState.new()
	traffic = TrafficMacro.new()
	# Initial draw so a new career does not start with every region "clear".
	weather.step_hour(clock, rng.stream(&"weather"))
	RpgCommands.apply_background(profile, StringName(CareerData.shared().progression.get("default_background", "khalasi")))
	profile.professional = float(CareerData.shared().progression["reputation"]["start_professional"])
	economy.init_stock()
	economy.last_day = clock.day()
	RpgRules.seed_home(profile, &"dharashiv")
	credit.recompute_limit(self)


## The single entry point for state changes.
func execute(cmd: SimCommand) -> SimResult:
	var result: SimResult = cmd.apply(self)
	if result.ok:
		business.quantize()
		result.events.append_array(credit.settle(self))
		result.events.append_array(_follow_ups(result.events))
		for e: SimEvent in result.events:
			_log(e)
	return result


## Advances game time. Systems with per-time behaviour hook in here as they are
## implemented (fleet, depots, economy in later stages).
func tick(seconds: int) -> Array[SimEvent]:
	var produced: Array[SimEvent] = []
	var day_before: int = clock.day()
	var hours_before: int = clock.game_seconds / SimClock.SECONDS_PER_HOUR
	clock.advance(seconds)
	var hours_after: int = clock.game_seconds / SimClock.SECONDS_PER_HOUR
	for _h: int in mini(hours_after - hours_before, 48):
		weather.step_hour(clock, rng.stream(&"weather"))
		events.apply_weather(self)
		traffic.step_hour(rng.stream(&"traffic_macro"))
	if hours_after != hours_before:
		produced.append_array(contracts.hourly(self))
		produced.append_array(FleetSim.hourly(self))
	if clock.day() != day_before:
		var first: int = maxi(day_before + 1, clock.day() - MAX_DAYS_PER_TICK + 1)
		for d: int in range(first, clock.day() + 1):
			produced.append_array(fleet.daily(self, TruckCatalog.shared(), d))
			economy.daily(self, d)
			RpgRules.daily(self)
			produced.append_array(BusinessRules.daily(self, d))
			if story.started:
				produced.append_array(events.daily(self, d))
			produced.append_array(credit.settle(self))
			produced.append_array(credit.daily(self, d))
		produced.append(SimEvent.new(&"day_changed", clock.game_seconds, {"day": clock.day()}))
	produced.append_array(credit.settle(self))
	produced.append_array(_follow_ups(produced))
	for e: SimEvent in produced:
		_log(e)
	return produced


## Events caused by other events: quest objectives, achievements and the
## lifetime stats that come from fleet events (loans closed). Runs to a fixed
## point (follow-ups can complete further quests) with a hard cap.
func _follow_ups(events: Array[SimEvent]) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	var pending: Array[SimEvent] = events.duplicate()
	var guard: int = 0
	while not pending.is_empty() and guard < MAX_FOLLOW_UPS:
		guard += 1
		var e: SimEvent = pending.pop_front()
		if e.type == &"loan_closed":
			profile.add_stat("loans_closed", 1.0)
		FinanceNotices.observe(self, e)
		var more: Array[SimEvent] = story.observe(self, e)
		out.append_array(more)
		pending.append_array(more)
	var ach: Array[SimEvent] = RpgRules.check_achievements(self)
	out.append_array(ach)
	return out


func _log(e: SimEvent) -> void:
	event_log.append(e)
	if event_log.size() > _event_log_limit:
		event_log.pop_front()


## Canonical form: integral floats become ints (as after a JSON round trip),
## so state_hash() and the save checksum are identical before and after load.
func serialize() -> Dictionary:
	return SaveCodec.canonical({
		"version": SAVE_VERSION,
		"clock": clock.serialize(),
		"rng": rng.serialize(),
		"ledger": ledger.serialize(),
		"ids": ids.serialize(),
		"weather": weather.serialize(),
		"traffic": traffic.serialize(),
		"fleet": fleet.serialize(),
		"profile": profile.serialize(),
		"economy": economy.serialize(),
		"contracts": contracts.serialize(),
		"story": story.serialize(),
		"business": business.serialize(),
		"events": events.serialize(),
		"credit": credit.serialize(),
	})


static func deserialize(data: Dictionary) -> SimWorld:
	var w: SimWorld = SimWorld.new()
	w.clock = SimClock.deserialize(data.get("clock", {}))
	w.rng = SimRngSet.deserialize(data.get("rng", {}))
	w.ledger = Ledger.deserialize(data.get("ledger", {}))
	w.ids = Ids.deserialize(data.get("ids", {}))
	w.weather = WeatherState.deserialize(data.get("weather", {}))
	w.traffic = TrafficMacro.new()
	w.traffic.load_state(data.get("traffic", {}))
	w.fleet = FleetState.deserialize(data.get("fleet", {}))
	if data.has("profile"):
		w.profile = RpgProfile.deserialize(data["profile"])
	if data.has("economy"):
		w.economy = EconomyState.deserialize(data["economy"])
	w.contracts = ContractState.deserialize(data.get("contracts", {}))
	w.story = StoryState.deserialize(data.get("story", {}))
	w.business = BusinessState.deserialize(data.get("business", {}))
	w.events = WorldEventState.deserialize(data.get("events", {}))
	w.events.sync(w)
	w.credit = CreditLine.deserialize(data.get("credit", {}))
	var from_version: int = int(data.get("version", 1))
	if not data.has("economy"):
		from_version = mini(from_version, int(data.get("migrated_from", 3)))
	if not data.has("business"):
		from_version = mini(from_version, 4)
	if not data.has("credit"):
		from_version = mini(from_version, 5)
	migrate(w, from_version)
	return w


## Brings older state up to SAVE_VERSION (additive only: nothing is lost).
## The chart of accounts is checked on every load, so a save written before an
## account existed (v2 → v3 added depreciation / customisation /
## asset_disposal) gains it with a zero balance.
static func migrate(w: SimWorld, from_version: int) -> void:
	for a: Dictionary in Ledger.DEFAULT_ACCOUNTS:
		w.ledger.add_account(a["id"], a["type"], a["name_key"])
	# v3 -> v4: tanks full, economy dated today, story started (its opening
	# events are not replayed; the first dialogue is simply open).
	var cat: TruckCatalog = TruckCatalog.shared()
	for t: FleetTruck in w.fleet.trucks.values():
		if t.fuel_l < 0.0:
			t.fuel_l = t.tank_l(cat)
	if from_version < 4:
		w.economy.last_day = w.clock.day()
		if not w.fleet.trucks.is_empty():
			w.story.start(w)
	# v4 -> v5: an unregistered stage-1 company; the tax period starts today.
	if from_version < 5:
		w.business = BusinessState.new()
		w.business.tax_period_start = w.clock.day() * SimClock.SECONDS_PER_DAY
	# v5 -> v6: the cash-credit line (limit from the ledger; any negative
	# cash a v5 save carries is drawn on it) and the original truck (the
	# first vehicle id, if still owned).
	if from_version < 6:
		w.credit = CreditLine.new()
		w.credit.recompute_limit(w)
		w.credit.settle(w)
		var first: StringName = StringName("veh." + "1".pad_zeros(Ids.DIGITS))
		if w.fleet.original_truck == &"" and w.fleet.trucks.has(first):
			w.fleet.original_truck = first


## Canonical hash of all authoritative state (sorted keys, so dictionary
## insertion order cannot change it).
## Hash of the canonical save form (integral floats as ints, as a save
## reload produces), so a reloaded world hashes like the live one.
func state_hash() -> String:
	return JSON.stringify(SaveCodec.canonical(serialize()), "", true).sha256_text()
