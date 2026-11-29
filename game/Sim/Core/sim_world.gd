class_name SimWorld
extends RefCounted
## Root of all authoritative game state (architecture §6). Owns the clock, the
## RNG streams and the module states. Built only from injected inputs, so the
## same seed + the same commands + the same ticks give the same state_hash().

const SAVE_VERSION: int = 1

var clock: SimClock
var rng: SimRngSet
var ledger: Ledger
var ids: Ids = Ids.new()
var career_name_key: StringName = &""
var event_log: Array[SimEvent] = []
var _event_log_limit: int = 500


func _init(seed_value: int = 0, start_seconds: int = 0) -> void:
	clock = SimClock.new(start_seconds)
	rng = SimRngSet.new(seed_value)
	ledger = Ledger.new()


## The single entry point for state changes.
func execute(cmd: SimCommand) -> SimResult:
	var result: SimResult = cmd.apply(self)
	if result.ok:
		for e: SimEvent in result.events:
			_log(e)
	return result


## Advances game time. Systems with per-time behaviour hook in here as they are
## implemented (fleet, depots, economy in later stages).
func tick(seconds: int) -> Array[SimEvent]:
	var produced: Array[SimEvent] = []
	var day_before: int = clock.day()
	clock.advance(seconds)
	if clock.day() != day_before:
		produced.append(SimEvent.new(&"day_changed", clock.game_seconds, {"day": clock.day()}))
	for e: SimEvent in produced:
		_log(e)
	return produced


func _log(e: SimEvent) -> void:
	event_log.append(e)
	if event_log.size() > _event_log_limit:
		event_log.pop_front()


func serialize() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"clock": clock.serialize(),
		"rng": rng.serialize(),
		"ledger": ledger.serialize(),
		"ids": ids.serialize(),
	}


static func deserialize(data: Dictionary) -> SimWorld:
	var w: SimWorld = SimWorld.new()
	w.clock = SimClock.deserialize(data.get("clock", {}))
	w.rng = SimRngSet.deserialize(data.get("rng", {}))
	w.ledger = Ledger.deserialize(data.get("ledger", {}))
	w.ids = Ids.deserialize(data.get("ids", {}))
	return w


## Canonical hash of all authoritative state (sorted keys, so dictionary
## insertion order cannot change it).
func state_hash() -> String:
	return JSON.stringify(serialize(), "", true).sha256_text()
