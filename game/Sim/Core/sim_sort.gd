class_name SimSort
extends RefCounted
## Deterministic ordering helpers for Sim code.
##
## Godot compares two StringNames by their interned pointer, not their text,
## so `Array.sort()` on StringName keys gives an order that depends on
## allocation history (which tests or screens ran first, load order...).
## Anything that affects state or serialized output must sort by text.


## Sorts `names` (StringName or String values) in place by their text.
static func by_text(names: Array) -> Array:
	names.sort_custom(func(a: Variant, b: Variant) -> bool: return String(a) < String(b))
	return names
