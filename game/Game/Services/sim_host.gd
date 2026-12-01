extends Node
## Autoload "SimHost": owns the active SimWorld, runs the fixed 10 Hz gameplay
## tick and re-emits SimEvents as signals (architecture §6.1). Presentation
## talks to the simulation only through execute() and read-only queries.

signal world_replaced
signal sim_event(event: SimEvent)
signal command_failed(error_key: StringName, error_args: Dictionary)

const TICK_HZ: int = 10
## Game seconds per real second (GDD: 1 real minute = 20 game minutes).
const TIME_SCALE: int = 20

var world: SimWorld = null
var paused: bool = true
## Save folder of the active career (SaveService), or "" for a world that is
## never saved (the developer verification area, test fixtures). Set by
## AppRoot when a career starts or loads (Stage 7: careers are saved).
var career_id: String = ""
var _accumulator: float = 0.0
var _game_seconds_debt: float = 0.0
## Events of the career start (Chapter 1 opening) kept until the first
## driving scene is ready to show them (Stage 8 E1, item-e-audit G1: they
## used to fire before anything listened, so the story never announced
## itself). Emitted by flush_start_events().
var _start_events: Array[SimEvent] = []


func has_world() -> bool:
	return world != null


func new_world(seed_value: int, starting_capital_paise: int) -> SimWorld:
	career_id = ""
	world = SimWorld.new(seed_value, 6 * SimClock.SECONDS_PER_HOUR)
	var r: SimResult = world.execute(LedgerCommands.InjectCapital.new(starting_capital_paise))
	if not r.ok:
		push_error("SimHost.new_world: capital injection failed: %s" % r.error_key)
		command_failed.emit(r.error_key, r.error_args)
	world_replaced.emit()
	return world


## Stage 3 career start: a fresh seeded world with the finance.json starter
## (owner capital, the used LP1109 on a loan, the starter cash in hand).
func new_career(seed_value: int) -> SimWorld:
	career_id = ""
	world = SimWorld.new(seed_value, 6 * SimClock.SECONDS_PER_HOUR)
	var r: SimResult = world.execute(FleetCommands.SetupStarterCareer.new())
	if not r.ok:
		push_error("SimHost.new_career: starter setup failed: %s" % r.error_key)
		command_failed.emit(r.error_key, r.error_args)
	# Stage 4: the Chapter 1 opening starts with the career; its events wait
	# for the open world (flush_start_events).
	var s: SimResult = world.execute(StoryCommands.StartStory.new())
	_start_events = s.events if s.ok else ([] as Array[SimEvent])
	world_replaced.emit()
	return world


## Emits the career-start events once (the open world calls this when the
## player can see the road). Returns how many were emitted.
func flush_start_events() -> int:
	var list: Array[SimEvent] = _start_events
	_start_events = []
	for e: SimEvent in list:
		sim_event.emit(e)
	return list.size()


func pending_start_events() -> int:
	return _start_events.size()


func replace_world(w: SimWorld) -> void:
	world = w
	_start_events = []
	world_replaced.emit()


func execute(cmd: SimCommand) -> SimResult:
	if world == null:
		var r: SimResult = SimResult.failure(&"ERR_NO_ACTIVE_CAREER")
		command_failed.emit(r.error_key, r.error_args)
		return r
	var result: SimResult = world.execute(cmd)
	if result.ok:
		for e: SimEvent in result.events:
			sim_event.emit(e)
	else:
		command_failed.emit(result.error_key, result.error_args)
	return result


## Skips game time now (loading, rest, DIY work) and re-emits the tick's
## events, exactly like the running clock would.
func advance(seconds: int) -> void:
	if world == null or seconds <= 0:
		return
	for e: SimEvent in world.tick(seconds):
		sim_event.emit(e)


## Executes a command whose event carries "minutes" of work (loading, rest,
## DIY) and then advances the clock by that time.
func execute_timed(cmd: SimCommand) -> SimResult:
	var r: SimResult = execute(cmd)
	if r.ok:
		var minutes: int = 0
		for e: SimEvent in r.events:
			minutes = maxi(minutes, int(e.payload.get("minutes", 0)))
		advance(minutes * 60)
	return r


## Hands a contract to the autopilot (skip-the-drive): runs the whole trip
## in the Sim (empty leg, pickup, loaded legs, fuel, tolls, rests, delivery)
## and re-emits its events. Returns the ContractAutopilot summary.
func autopilot(contract_id: StringName) -> Dictionary:
	if world == null:
		command_failed.emit(&"ERR_NO_ACTIVE_CAREER", {})
		return {"ok": false}
	var s: Dictionary = ContractAutopilot.run(world, contract_id)
	for e: SimEvent in s.get("events", []):
		sim_event.emit(e)
	if not bool(s.get("ok", false)):
		command_failed.emit(StringName(s.get("error", "ERR_CON_AUTOPILOT_FAILED")), s.get("error_args", {}))
	return s


func _process(delta: float) -> void:
	if world == null or paused:
		return
	_accumulator += delta
	var step: float = 1.0 / TICK_HZ
	while _accumulator >= step:
		_accumulator -= step
		_game_seconds_debt += step * TIME_SCALE
		var whole: int = int(_game_seconds_debt)
		if whole > 0:
			_game_seconds_debt -= whole
			for e: SimEvent in world.tick(whole):
				sim_event.emit(e)
