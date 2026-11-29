class_name SimRngSet
extends RefCounted
## The fixed set of named streams (architecture §6.2). Each stream's seed is
## derived from one master seed and the stream name, so adding draws to one
## system never shifts the sequence of another.

const STREAMS: Array[StringName] = [&"contracts", &"fleet_events", &"weather", &"traffic_macro", &"recruitment", &"story",
	# Stage 3: used-truck stock, workshop inspections/misdiagnosis, number plates.
	&"dealer", &"workshop", &"plates",
	# Stage 4: industry production / consumption and the diesel index.
	&"economy"]

var master_seed: int = 0
var _streams: Dictionary = {}  # StringName -> SimRng


func _init(seed_value: int = 0) -> void:
	master_seed = seed_value
	for s: StringName in STREAMS:
		_streams[s] = SimRng.new(s, derive_seed(seed_value, s))


static func derive_seed(seed_value: int, name: StringName) -> int:
	# String.hash() is deterministic for identical input; widen to 64 bits by
	# combining two independent hashes.
	var key: String = "%d|%s" % [seed_value, String(name)]
	var hi: int = key.hash()
	var lo: int = (key + "#lo").hash()
	return (hi << 32) ^ lo


func stream(name: StringName) -> SimRng:
	assert(_streams.has(name), "Unknown RNG stream: %s" % name)
	return _streams[name]


func serialize() -> Dictionary:
	var out: Dictionary = {"master_seed": str(master_seed), "streams": {}}
	for s: StringName in STREAMS:
		(out["streams"] as Dictionary)[String(s)] = (_streams[s] as SimRng).serialize()
	return out


static func deserialize(data: Dictionary) -> SimRngSet:
	var set_: SimRngSet = SimRngSet.new(String(data.get("master_seed", "0")).to_int())
	var streams: Dictionary = data.get("streams", {})
	for s: StringName in STREAMS:
		if streams.has(String(s)):
			set_._streams[s] = SimRng.deserialize(streams[String(s)])
	return set_
