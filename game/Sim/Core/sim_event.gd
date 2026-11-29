class_name SimEvent
extends RefCounted
## An immutable fact produced by the simulation. Presentation reacts to events;
## it never infers state changes on its own.

var type: StringName
var at_seconds: int
var payload: Dictionary


func _init(event_type: StringName = &"", at: int = 0, data: Dictionary = {}) -> void:
	type = event_type
	at_seconds = at
	payload = data.duplicate(true)
	payload.make_read_only()


func serialize() -> Dictionary:
	return {"type": String(type), "at": at_seconds, "payload": payload.duplicate(true)}
