class_name BusinessData
extends RefCounted
## Read-only Stage 5 business data (Data/Business/business.json, generated
## by tools/business/gen_business_data.py): company stages, drivers, hours
## policies, training, fleet macro-sim constants, finance, depots and their
## modules. Loaded once per process.

const PATH: String = "res://Data/Business/business.json"

var data: Dictionary = {}
var _traits: Dictionary = {}
var _policies: Dictionary = {}
var _courses: Dictionary = {}
var _depots: Dictionary = {}
var _depot_order: Array[StringName] = []
var _modules: Dictionary = {}
var _module_order: Array[StringName] = []

static var _shared: BusinessData = null


static func shared() -> BusinessData:
	if _shared == null:
		_shared = BusinessData.new()
		_shared._load(PATH)
	return _shared


func _load(path: String) -> void:
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	data = v as Dictionary if v is Dictionary else {}
	for t: Variant in data.get("traits", []):
		_traits[StringName((t as Dictionary)["id"])] = t
	for p: Variant in data.get("policies", []):
		_policies[StringName((p as Dictionary)["id"])] = p
	for c: Variant in data.get("courses", []):
		_courses[StringName((c as Dictionary)["id"])] = c
	for d: Variant in data.get("depots", []):
		var id: StringName = StringName((d as Dictionary)["id"])
		_depots[id] = d
		_depot_order.append(id)
	for m: Variant in data.get("modules", []):
		var mid: StringName = StringName((m as Dictionary)["id"])
		_modules[mid] = m
		_module_order.append(mid)


func section(name: String) -> Dictionary:
	return data.get(name, {})


func company() -> Dictionary:
	return section("company")


func drivers() -> Dictionary:
	return section("drivers")


func fleet() -> Dictionary:
	return section("fleet")


func finance() -> Dictionary:
	return section("finance")


func depot_rules() -> Dictionary:
	return section("depot_rules")


func stages() -> Array:
	return data.get("stages", [])


func trait_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for t: Variant in data.get("traits", []):
		out.append(StringName((t as Dictionary)["id"]))
	return out


func trait_def(id: StringName) -> Dictionary:
	return _traits.get(id, {})


func policy(id: StringName) -> Dictionary:
	return _policies.get(id, _policies.get(&"legal", {}))


func policy_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for p: Variant in data.get("policies", []):
		out.append(StringName((p as Dictionary)["id"]))
	return out


func course(id: StringName) -> Dictionary:
	return _courses.get(id, {})


func course_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for c: Variant in data.get("courses", []):
		out.append(StringName((c as Dictionary)["id"]))
	return out


func depot(id: StringName) -> Dictionary:
	return _depots.get(id, {})


func depot_ids() -> Array[StringName]:
	return _depot_order.duplicate()


func module_def(id: StringName) -> Dictionary:
	return _modules.get(id, {})


func module_ids() -> Array[StringName]:
	return _module_order.duplicate()


## Value of a depot module at a level (clamped to the defined levels).
func module_value(id: StringName, level: int) -> float:
	var levels: Array = module_def(id).get("levels", [])
	if levels.is_empty():
		return 0.0
	return float((levels[clampi(level, 0, levels.size() - 1)] as Dictionary)["value"])


func module_max_level(id: StringName) -> int:
	return maxi((module_def(id).get("levels", []) as Array).size() - 1, 0)
