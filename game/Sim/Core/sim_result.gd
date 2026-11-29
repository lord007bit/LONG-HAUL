class_name SimResult
extends RefCounted
## Outcome of executing a SimCommand. Errors are localization String IDs plus
## typed arguments, never display text (localization-architecture §4).

var ok: bool = true
var error_key: StringName = &""
var error_args: Dictionary = {}
var events: Array[SimEvent] = []


static func success(produced: Array[SimEvent] = []) -> SimResult:
	var r: SimResult = SimResult.new()
	r.events = produced
	return r


static func failure(key: StringName, args: Dictionary = {}) -> SimResult:
	var r: SimResult = SimResult.new()
	r.ok = false
	r.error_key = key
	r.error_args = args
	return r
