class_name SimRng
extends RefCounted
## A named, seeded random stream. Wraps RandomNumberGenerator (PCG32) with an
## explicit seed and persisted state, so a save/load round trip continues the
## exact same sequence. The global RNG (randi/randf/randomize) is banned in Sim/.

var stream_name: StringName
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(name: StringName = &"default", seed_value: int = 0) -> void:
	stream_name = name
	_rng.seed = seed_value


func next_int(from: int, to: int) -> int:
	return _rng.randi_range(from, to)


func next_float() -> float:
	return _rng.randf()


## Returns true with the given probability expressed in basis points (1/10,000),
## keeping probability tables integer-only.
func chance_bp(basis_points: int) -> bool:
	return _rng.randi_range(0, 9999) < basis_points


func pick_index(count: int) -> int:
	assert(count > 0)
	return _rng.randi_range(0, count - 1)


func get_state() -> int:
	return _rng.state


func serialize() -> Dictionary:
	# Seed and state are 64-bit ints; stored as strings so JSON never rounds them.
	return {"name": String(stream_name), "seed": str(_rng.seed), "state": str(_rng.state)}


static func deserialize(data: Dictionary) -> SimRng:
	var r: SimRng = SimRng.new(StringName(data.get("name", "default")), String(data.get("seed", "0")).to_int())
	r._rng.state = String(data.get("state", "0")).to_int()
	return r
