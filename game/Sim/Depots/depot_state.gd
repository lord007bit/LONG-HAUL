class_name DepotState
extends RefCounted
## Owned or leased depots (business-economy §8). A depot is a plot at a
## place with modules (parking, workshop, fuel, rest house, warehouse,
## loading, dispatch office). Running costs (lease, staff, utilities, module
## upkeep) accrue per game day; warehouses earn storage revenue from local
## demand x utilisation. Everything posts to the ledger with the `depot`
## dimension, so the depot P&L is a ledger filter.

## id -> {id, place, owned:bool, price, book, modules:{module -> level},
##        opened_day, loan:"", revenue, costs}
var depots: Dictionary = {}


func has_depot(id: StringName) -> bool:
	return depots.has(id)


func ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for k: Variant in depots.keys():
		out.append(StringName(k))
	SimSort.by_text(out)
	return out


func get_depot(id: StringName) -> Dictionary:
	return depots.get(id, {})


func level(id: StringName, module: StringName) -> int:
	return int((get_depot(id).get("modules", {}) as Dictionary).get(String(module), 0))


## The depot at a place, or &"".
func at_place(place: StringName) -> StringName:
	for id: StringName in ids():
		if StringName(depots[id]["place"]) == place:
			return id
	return &""


func regions() -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in ids():
		var r: StringName = ContractRoutes.region_of(StringName(depots[id]["place"]))
		if not out.has(r):
			out.append(r)
	return out


func total_book_value() -> int:
	var s: int = 0
	for id: StringName in ids():
		s += int((depots[id] as Dictionary).get("book", 0))
	return s


func serialize() -> Dictionary:
	var out: Dictionary = {}
	for id: StringName in ids():
		out[String(id)] = (depots[id] as Dictionary).duplicate(true)
	return {"depots": out}


static func deserialize(d: Dictionary) -> DepotState:
	var s: DepotState = DepotState.new()
	var src: Dictionary = d.get("depots", {})
	for k: Variant in src.keys():
		var dep: Dictionary = (src[k] as Dictionary).duplicate(true)
		dep["id"] = String(dep.get("id", k))
		s.depots[StringName(k)] = dep
	return s
