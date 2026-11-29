class_name Ids
extends RefCounted
## Stable identifiers (architecture §12). Two kinds:
##  - definition IDs: hand-authored dotted slugs, e.g. &"veh.sahyadri.lp1109";
##  - instance IDs: allocated at runtime per kind, e.g. &"contract.000042".
##    Allocation is a per-kind counter owned by SimWorld and saved with it, so
##    the same seed + commands always yield the same IDs (no UUIDs, no clock).

const _SLUG_PATTERN: String = "^[a-z][a-z0-9_]*(\\.[a-z0-9_]+)+$"
const _KIND_PATTERN: String = "^[a-z][a-z0-9_]*$"
const DIGITS: int = 6

static var _slug_re: RegEx
static var _kind_re: RegEx

var _next: Dictionary = {}    # String kind -> int next number


static func is_valid_slug(id: StringName) -> bool:
	if _slug_re == null:
		_slug_re = RegEx.create_from_string(_SLUG_PATTERN)
	return _slug_re.search(String(id)) != null


static func is_valid_kind(kind: StringName) -> bool:
	if _kind_re == null:
		_kind_re = RegEx.create_from_string(_KIND_PATTERN)
	return _kind_re.search(String(kind)) != null


## The kind prefix of an ID (&"contract.000042" → &"contract").
static func kind_of(id: StringName) -> StringName:
	return StringName(String(id).get_slice(".", 0))


## Allocates the next instance ID of `kind`. Returns &"" for an invalid kind.
func allocate(kind: StringName) -> StringName:
	if not is_valid_kind(kind):
		return &""
	var n: int = int(_next.get(String(kind), 1))
	_next[String(kind)] = n + 1
	return StringName("%s.%s" % [kind, str(n).pad_zeros(DIGITS)])


func peek_next(kind: StringName) -> int:
	return int(_next.get(String(kind), 1))


func serialize() -> Dictionary:
	return _next.duplicate()


static func deserialize(data: Dictionary) -> Ids:
	var ids: Ids = Ids.new()
	for k: Variant in data:
		if typeof(k) == TYPE_STRING and is_valid_kind(StringName(k as String)):
			ids._next[k as String] = maxi(int(data[k]), 1)
	return ids
