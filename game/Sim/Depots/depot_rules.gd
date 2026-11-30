class_name DepotRules
extends RefCounted
## Depot economics (business-economy §8): purchase or lease of the 10 launch
## plots, module levels and their effects, daily running costs (lease, staff,
## utilities, module upkeep) and warehouse storage revenue from regional
## demand x utilisation. All money posts with the `depot` dimension.

const MEMO_COSTS: StringName = &"FIN_MEMO_DEPOT_COSTS"
const MEMO_STORAGE: StringName = &"FIN_MEMO_STORAGE_INCOME"
const MEMO_PURCHASE: StringName = &"FIN_MEMO_DEPOT_PURCHASE"
const MEMO_MODULE: StringName = &"FIN_MEMO_DEPOT_MODULE"
const MEMO_SEIZED: StringName = &"FIN_MEMO_DEPOT_SEIZED"
const MEMO_SOLD: StringName = &"FIN_MEMO_DEPOT_SOLD"
## Depots are sold at this share of book value.
const SALE_SHARE: float = 0.9


static func bd() -> BusinessData:
	return BusinessData.shared()


static func rules() -> Dictionary:
	return bd().depot_rules()


## Effective module value at a depot. Workshop gets Master Mechanic's
## depot_workshop_tier_add (when a workshop exists, max tier 3); parking
## capacity scales with Depot Management.
static func module_value(world: SimWorld, depot_id: StringName, module: StringName) -> float:
	if not world.business.depots.has_depot(depot_id):
		return 0.0
	var lvl: int = world.business.depots.level(depot_id, module)
	var v: float = bd().module_value(module, lvl)
	if module == &"workshop" and lvl > 0:
		v = minf(v + RpgRules.effect(world.profile, "depot_workshop_tier_add"), 3.0)
	elif module == &"parking":
		v = floorf(v * RpgRules.effect(world.profile, "depot_capacity_mul"))
	return v


## Company-contract slots on the board at `place` (0 without a depot there).
static func company_contract_slots(world: SimWorld, place: StringName) -> int:
	if not world.business.registered:
		return 0
	var id: StringName = world.business.depots.at_place(place)
	if id == &"":
		return 0
	var r: Dictionary = rules()
	return int(r["company_contracts_base"]) + int(r["company_contracts_per_dispatch_level"]) * world.business.depots.level(id, &"dispatch")


## Shippers a depot's dispatch office canvasses: the town's own plus those
## within company_contract_reach_km (nearest first).
static func company_sources(world: SimWorld, place: StringName) -> Array[StringName]:
	var out: Array[StringName] = ContractGenerator.source_industries(world, place)
	var reach: int = int(rules()["company_contract_reach_km"])
	for id: StringName in ContractState.nearby_sources(place, reach):
		if not out.has(id):
			out.append(id)
	return out


static func region_allowed(world: SimWorld, depot_id: StringName) -> bool:
	var place: StringName = StringName(bd().depot(depot_id).get("place", ""))
	if RpgRules.has_flag(world.profile, "unlock_depot_regions"):
		return true
	return (rules()["home_regions"] as Array).has(String(ContractRoutes.region_of(place)))


static func price_paise(depot_id: StringName) -> int:
	return int(bd().depot(depot_id).get("plot_price_inr", 0)) * 100


static func lease_day_paise(depot_id: StringName) -> int:
	return int(bd().depot(depot_id).get("lease_month_inr", 0)) * 100 * 12 / FleetPricing.DAYS_PER_YEAR


static func module_cost(depot_id: StringName, module: StringName, level: int) -> int:
	var levels: Array = bd().module_def(module).get("levels", [])
	if level < 0 or level >= levels.size():
		return 0
	return int((levels[level] as Dictionary)["cost_inr"]) * 100


## Daily running cost (paise): lease if leased, staff, utilities, upkeep;
## Depot Management lowers it.
static func daily_cost(world: SimWorld, depot_id: StringName) -> int:
	var dep: Dictionary = world.business.depots.get_depot(depot_id)
	if dep.is_empty():
		return 0
	var r: Dictionary = rules()
	var total: float = float(r["staff_day_inr"]) + float(r["utilities_day_inr"])
	var levels: int = 0
	for m: StringName in bd().module_ids():
		var lvl: int = world.business.depots.level(depot_id, m)
		levels += lvl
		var defs: Array = bd().module_def(m).get("levels", [])
		if lvl < defs.size():
			total += float((defs[lvl] as Dictionary)["upkeep_day_inr"])
	total += float(r["staff_per_module_level_inr"]) * float(levels)
	var paise: float = total * 100.0
	if not bool(dep.get("owned", false)):
		paise += float(lease_day_paise(depot_id))
	return int(roundf(paise * RpgRules.effect(world.profile, "depot_cost_mul")))


static func warehouse_utilisation(world: SimWorld, depot_id: StringName) -> float:
	var r: Dictionary = rules()
	var place: StringName = StringName(world.business.depots.get_depot(depot_id).get("place", ""))
	var region: StringName = ContractRoutes.region_of(place)
	var n: int = 0
	var cd: CareerData = CareerData.shared()
	for id: StringName in cd.industry_ids():
		if ContractRoutes.region_of(StringName(cd.industry(id).get("place", ""))) == region:
			n += 1
	return minf(float(r["warehouse_util_base"]) + float(r["warehouse_util_per_industry"]) * float(n), float(r["warehouse_util_max"]))


static func storage_revenue_day(world: SimWorld, depot_id: StringName) -> int:
	var cap_t: float = module_value(world, depot_id, &"warehouse")
	if cap_t <= 0.0:
		return 0
	return int(roundf(cap_t * warehouse_utilisation(world, depot_id) * float(rules()["warehouse_rate_inr_t_day"]) * 100.0))


## Drivers whose home is this depot (parking use).
static func based_here(world: SimWorld, depot_id: StringName) -> int:
	var n: int = 0
	for id: StringName in world.business.driver_ids():
		if world.business.driver(id).depot == depot_id:
			n += 1
	return n


static func daily(world: SimWorld, _day: int) -> Array[SimEvent]:
	var now: int = world.clock.game_seconds
	for id: StringName in world.business.depots.ids():
		var dims: Dictionary = {"depot": id}
		var cost: int = daily_cost(world, id)
		if cost > 0:
			world.ledger.post(&"depot_costs", &"cash", cost, id, now, MEMO_COSTS, dims)
		var rev: int = storage_revenue_day(world, id)
		if rev > 0:
			world.ledger.post(&"cash", &"storage_income", rev, id, now, MEMO_STORAGE, dims)
	return []


## Bank seizure of a mortgaged depot after repeated missed instalments: the
## depot settles the loan up to its book value; any shortfall stays owed as
## an unsecured working-capital balance.
static func seize(world: SimWorld, l: TruckLoan) -> Array[SimEvent]:
	var now: int = world.clock.game_seconds
	var dep: Dictionary = world.business.depots.get_depot(l.depot_id)
	if dep.is_empty():
		return []
	var book: int = int(dep.get("book", 0))
	var settled: int = mini(book, l.outstanding_paise)
	if settled > 0:
		world.ledger.post(&"loans", &"depot_property", settled, l.depot_id, now, MEMO_SEIZED, {"depot": l.depot_id})
		l.outstanding_paise -= settled
	if book - settled > 0:
		world.ledger.post(&"asset_disposal", &"depot_property", book - settled, l.depot_id, now, MEMO_SEIZED, {"depot": l.depot_id})
	_release_drivers(world, l.depot_id)
	world.business.depots.depots.erase(l.depot_id)
	var id: StringName = l.depot_id
	l.kind = &"working_capital"
	l.depot_id = &""
	l.missed = 0
	if l.outstanding_paise <= 0:
		world.fleet.loans.erase(l.id)
	world.business.add_alert(&"depot_seized", now, {"depot": String(id)})
	return [SimEvent.new(&"depot_seized", now, {"depot": String(id)})]


static func _release_drivers(world: SimWorld, depot_id: StringName) -> void:
	for did: StringName in world.business.driver_ids():
		var d: Driver = world.business.driver(did)
		if d.depot == depot_id:
			d.depot = &""


static func loan_for_depot(world: SimWorld, depot_id: StringName) -> TruckLoan:
	for l: TruckLoan in world.fleet.loans.values():
		if l.kind == &"depot" and l.depot_id == depot_id:
			return l
	return null


static func release(world: SimWorld, depot_id: StringName) -> void:
	_release_drivers(world, depot_id)
	world.business.depots.depots.erase(depot_id)
