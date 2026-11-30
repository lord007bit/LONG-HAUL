class_name BusinessCommands
extends RefCounted
## Company commands (business-economy §5–§9). Every money movement goes
## through the ledger with dimensions; validation failures return error keys
## the UI translates.


static func bd() -> BusinessData:
	return BusinessData.shared()


static func _need_cash(world: SimWorld, amount: int) -> SimResult:
	if world.ledger.balance(&"cash") < amount:
		return SimResult.failure(&"ERR_LEDGER_INSUFFICIENT_FUNDS", {"amount": {"money": amount}})
	return null


static func _need_registered(world: SimWorld) -> SimResult:
	if not world.business.registered:
		return SimResult.failure(&"ERR_BIZ_NOT_REGISTERED")
	return null


static func _driver_or_fail(world: SimWorld, id: StringName) -> Variant:
	var d: Driver = world.business.driver(id)
	if d == null:
		return SimResult.failure(&"ERR_BIZ_UNKNOWN_DRIVER")
	return d


## Registers the proprietorship (stage 2): fee, minimum level.
class RegisterCompany extends SimCommand:
	func command_name() -> StringName:
		return &"RegisterCompany"

	func apply(world: SimWorld) -> SimResult:
		var co: Dictionary = BusinessCommands.bd().company()
		if world.business.registered:
			return SimResult.failure(&"ERR_BIZ_ALREADY_REGISTERED")
		if world.profile.level < int(co["registration_min_level"]):
			return SimResult.failure(&"ERR_BIZ_LEVEL_TOO_LOW", {"level": int(co["registration_min_level"])})
		var fee: int = int(co["registration_fee_inr"]) * 100
		var bad: SimResult = BusinessCommands._need_cash(world, fee)
		if bad != null:
			return bad
		world.ledger.post(&"fees", &"cash", fee, &"company", world.clock.game_seconds, &"FIN_MEMO_COMPANY_REGISTRATION", {})
		world.business.registered = true
		world.business.registered_day = world.clock.day()
		world.business.tax_period_start = world.clock.day() * SimClock.SECONDS_PER_DAY
		var ev: Array[SimEvent] = [SimEvent.new(&"company_registered", world.clock.game_seconds, {"fee": fee})]
		ev.append_array(BusinessRules.update_stage(world))
		return SimResult.success(ev)


## Opens (or refreshes the view of) a town's recruitment board.
class OpenRecruitment extends SimCommand:
	var place: StringName

	func _init(p_place: StringName) -> void:
		place = p_place

	func command_name() -> StringName:
		return &"OpenRecruitment"

	func apply(world: SimWorld) -> SimResult:
		var bad: SimResult = BusinessCommands._need_registered(world)
		if bad != null:
			return bad
		if not BusinessRules.candidate_places().has(place):
			return SimResult.failure(&"ERR_BIZ_NO_RECRUITMENT_HERE")
		BusinessRules.refresh_candidates(world, place)
		return SimResult.success([])


## Hires a candidate on an agreed monthly salary (default: the expectation).
class HireDriver extends SimCommand:
	var place: StringName
	var candidate: StringName
	var salary_paise: int

	func _init(p_place: StringName, p_candidate: StringName, p_salary: int = 0) -> void:
		place = p_place
		candidate = p_candidate
		salary_paise = p_salary

	func command_name() -> StringName:
		return &"HireDriver"

	func apply(world: SimWorld) -> SimResult:
		var bad: SimResult = BusinessCommands._need_registered(world)
		if bad != null:
			return bad
		var arr: Array = world.business.candidates.get(place, [])
		var found: Driver = null
		for c: Driver in arr:
			if c.id == candidate:
				found = c
		if found == null:
			return SimResult.failure(&"ERR_BIZ_UNKNOWN_CANDIDATE")
		var sal: int = salary_paise if salary_paise > 0 else found.expectation_month_paise
		if sal < int(float(found.expectation_month_paise) * 0.9):
			return SimResult.failure(&"ERR_BIZ_SALARY_TOO_LOW", {"amount": {"money": int(float(found.expectation_month_paise) * 0.9)}})
		arr.erase(found)
		found.salary_month_paise = sal
		found.hired_day = world.clock.day()
		found.probation_until = world.clock.day() + int(BusinessCommands.bd().drivers()["probation_days"])
		found.status = Driver.IDLE
		found.place = place
		world.business.add_driver(found)
		var ev: Array[SimEvent] = [SimEvent.new(&"driver_hired", world.clock.game_seconds, {"driver": String(found.id), "name": found.name, "salary": sal})]
		ev.append_array(BusinessRules.update_stage(world))
		return SimResult.success(ev)


## Dismissal: notice pay (none during probation), business reputation hit.
class FireDriver extends SimCommand:
	var driver_id: StringName

	func _init(p_driver: StringName) -> void:
		driver_id = p_driver

	func command_name() -> StringName:
		return &"FireDriver"

	func apply(world: SimWorld) -> SimResult:
		var v: Variant = BusinessCommands._driver_or_fail(world, driver_id)
		if v is SimResult:
			return v
		var d: Driver = v
		if d.status == Driver.ON_TRIP:
			return SimResult.failure(&"ERR_BIZ_DRIVER_BUSY")
		var notice: int = 0
		if world.clock.day() > d.probation_until:
			notice = d.daily_salary_paise() * int(BusinessCommands.bd().drivers()["notice_days_pay"])
			BusinessRules.adjust_rep(world, float(BusinessCommands.bd().fleet()["rep_fire"]))
		return SimResult.success(BusinessRules.remove_driver(world, d, &"fired", notice))


class WarnDriver extends SimCommand:
	var driver_id: StringName

	func _init(p_driver: StringName) -> void:
		driver_id = p_driver

	func command_name() -> StringName:
		return &"WarnDriver"

	func apply(world: SimWorld) -> SimResult:
		var v: Variant = BusinessCommands._driver_or_fail(world, driver_id)
		if v is SimResult:
			return v
		var d: Driver = v
		d.warnings += 1
		BusinessRules.adjust_morale(d, float(BusinessCommands.bd().drivers()["morale_daily"]["warning"]))
		d.reliability = minf(d.reliability + 0.03, 0.99)
		return SimResult.success([SimEvent.new(&"driver_warned", world.clock.game_seconds, {"driver": String(d.id), "warnings": d.warnings})])


class GiveRaise extends SimCommand:
	var driver_id: StringName

	func _init(p_driver: StringName) -> void:
		driver_id = p_driver

	func command_name() -> StringName:
		return &"GiveRaise"

	func apply(world: SimWorld) -> SimResult:
		var v: Variant = BusinessCommands._driver_or_fail(world, driver_id)
		if v is SimResult:
			return v
		var d: Driver = v
		var dd: Dictionary = BusinessCommands.bd().drivers()
		var cap: int = BusinessRules.inr((dd["salary_month_inr"] as Array)[1])
		if d.salary_month_paise >= cap:
			return SimResult.failure(&"ERR_BIZ_SALARY_AT_CAP")
		d.salary_month_paise = mini(int(roundf(float(d.salary_month_paise) * (1.0 + float(dd["raise_step"])) / 50000.0)) * 50000, cap)
		d.expectation_month_paise = maxi(d.expectation_month_paise, d.salary_month_paise)
		BusinessRules.adjust_morale(d, float(dd["morale_daily"]["raise"]))
		d.low_morale_days = 0
		return SimResult.success([SimEvent.new(&"driver_raise", world.clock.game_seconds, {"driver": String(d.id), "salary": d.salary_month_paise})])


## Assigns a driver to a truck (fixed assignment). &"" truck unassigns.
class AssignDriver extends SimCommand:
	var driver_id: StringName
	var truck_id: StringName

	func _init(p_driver: StringName, p_truck: StringName) -> void:
		driver_id = p_driver
		truck_id = p_truck

	func command_name() -> StringName:
		return &"AssignDriver"

	func apply(world: SimWorld) -> SimResult:
		var v: Variant = BusinessCommands._driver_or_fail(world, driver_id)
		if v is SimResult:
			return v
		var d: Driver = v
		if d.status == Driver.ON_TRIP:
			return SimResult.failure(&"ERR_BIZ_DRIVER_BUSY")
		if truck_id != &"":
			var t: FleetTruck = world.fleet.truck(truck_id)
			if t == null:
				return SimResult.failure(&"ERR_FLEET_UNKNOWN_TRUCK", {"truck": String(truck_id)})
			if world.business.trip_for_truck(truck_id) != null:
				return SimResult.failure(&"ERR_BIZ_TRUCK_BUSY")
			var other: Driver = world.business.driver_for_truck(truck_id)
			if other != null and other != d:
				world.business.set_driver_truck(other, &"")
		world.business.set_driver_truck(d, truck_id)
		return SimResult.success([SimEvent.new(&"driver_assigned", world.clock.game_seconds, {"driver": String(d.id), "truck": String(truck_id)})])


## Home depot (parking bay) of a driver; &"" = none.
class SetHomeDepot extends SimCommand:
	var driver_id: StringName
	var depot_id: StringName

	func _init(p_driver: StringName, p_depot: StringName) -> void:
		driver_id = p_driver
		depot_id = p_depot

	func command_name() -> StringName:
		return &"SetHomeDepot"

	func apply(world: SimWorld) -> SimResult:
		var v: Variant = BusinessCommands._driver_or_fail(world, driver_id)
		if v is SimResult:
			return v
		var d: Driver = v
		if depot_id != &"":
			if not world.business.depots.has_depot(depot_id):
				return SimResult.failure(&"ERR_BIZ_UNKNOWN_DEPOT")
			if d.depot != depot_id and DepotRules.based_here(world, depot_id) >= int(DepotRules.module_value(world, depot_id, &"parking")):
				return SimResult.failure(&"ERR_BIZ_DEPOT_FULL")
		d.depot = depot_id
		return SimResult.success([SimEvent.new(&"driver_home_set", world.clock.game_seconds, {"driver": String(d.id), "depot": String(depot_id)})])


class SetHoursPolicy extends SimCommand:
	var policy: StringName

	func _init(p_policy: StringName) -> void:
		policy = p_policy

	func command_name() -> StringName:
		return &"SetHoursPolicy"

	func apply(world: SimWorld) -> SimResult:
		if not BusinessState.HOURS_POLICIES.has(policy):
			return SimResult.failure(&"ERR_BIZ_UNKNOWN_POLICY")
		world.business.hours_policy = policy
		return SimResult.success([SimEvent.new(&"hours_policy_set", world.clock.game_seconds, {"policy": String(policy)})])


class SetInsurance extends SimCommand:
	var tier: StringName

	func _init(p_tier: StringName) -> void:
		tier = p_tier

	func command_name() -> StringName:
		return &"SetInsurance"

	func apply(world: SimWorld) -> SimResult:
		if not BusinessState.INSURANCE_TIERS.has(tier):
			return SimResult.failure(&"ERR_BIZ_UNKNOWN_POLICY")
		world.business.insurance = tier
		return SimResult.success([SimEvent.new(&"insurance_set", world.clock.game_seconds, {"tier": String(tier)})])


## Dispatch rules on/off (needs Fleet Management) and the service threshold.
class SetDispatchRules extends SimCommand:
	var enabled: bool
	var service_below: float

	func _init(p_enabled: bool, p_service_below: float = -1.0) -> void:
		enabled = p_enabled
		service_below = p_service_below

	func command_name() -> StringName:
		return &"SetDispatchRules"

	func apply(world: SimWorld) -> SimResult:
		if enabled and world.profile.rank(&"fleet_management") <= 0:
			return SimResult.failure(&"ERR_BIZ_NEEDS_FLEET_MANAGEMENT", {"skill": {"key": &"RPG_SKILL_FLEET_MANAGEMENT"}})
		world.business.auto_dispatch = enabled
		if service_below >= 0.0:
			world.business.service_below = clampf(service_below, 0.1, 0.9)
		return SimResult.success([SimEvent.new(&"dispatch_rules_set", world.clock.game_seconds, {"enabled": enabled})])


class TrainDriver extends SimCommand:
	var driver_id: StringName
	var course: StringName

	func _init(p_driver: StringName, p_course: StringName) -> void:
		driver_id = p_driver
		course = p_course

	func command_name() -> StringName:
		return &"TrainDriver"

	func apply(world: SimWorld) -> SimResult:
		var v: Variant = BusinessCommands._driver_or_fail(world, driver_id)
		if v is SimResult:
			return v
		var d: Driver = v
		var c: Dictionary = BusinessCommands.bd().course(course)
		if c.is_empty():
			return SimResult.failure(&"ERR_BIZ_UNKNOWN_COURSE")
		if d.status != Driver.IDLE:
			return SimResult.failure(&"ERR_BIZ_DRIVER_BUSY")
		var eff: Dictionary = c.get("effects", {})
		if eff.has("cert") and d.certs.has(StringName(eff["cert"])):
			return SimResult.failure(&"ERR_BIZ_ALREADY_CERTIFIED")
		var cost: int = BusinessRules.course_cost(world, course)
		var bad: SimResult = BusinessCommands._need_cash(world, cost)
		if bad != null:
			return bad
		world.ledger.post(&"training", &"cash", cost, d.id, world.clock.game_seconds, &"FIN_MEMO_DRIVER_TRAINING", BusinessRules._dims(d))
		d.status = Driver.TRAINING
		d.training_course = course
		d.training_until = world.clock.game_seconds + int(c["days"]) * SimClock.SECONDS_PER_DAY
		return SimResult.success([SimEvent.new(&"driver_training_started", world.clock.game_seconds, {"driver": String(d.id), "course": String(course), "cost": cost})])


## Working-capital or depot loan on the shared monthly schedule.
class TakeLoan extends SimCommand:
	var kind: StringName
	var amount: int
	var tenure: int
	var depot_id: StringName

	func _init(p_kind: StringName, p_amount: int, p_tenure: int, p_depot: StringName = &"") -> void:
		kind = p_kind
		amount = p_amount
		tenure = p_tenure
		depot_id = p_depot

	func command_name() -> StringName:
		return &"TakeLoan"

	func apply(world: SimWorld) -> SimResult:
		var bad: SimResult = BusinessCommands._need_registered(world)
		if bad != null:
			return bad
		var spec: Dictionary = (BusinessCommands.bd().finance()["loans"] as Dictionary).get(String(kind), {})
		if spec.is_empty():
			return SimResult.failure(&"ERR_BIZ_UNKNOWN_LOAN")
		if not (spec["tenures"] as Array).has(float(tenure)) and not (spec["tenures"] as Array).has(tenure):
			return SimResult.failure(&"ERR_BIZ_BAD_TENURE")
		var limit: int = BusinessViews.loan_limit(world, kind, depot_id)
		if amount <= 0 or amount > limit:
			return SimResult.failure(&"ERR_BIZ_LOAN_LIMIT", {"amount": {"money": limit}})
		if kind == &"working_capital" and amount < int(spec["min_inr"]) * 100:
			return SimResult.failure(&"ERR_BIZ_LOAN_LIMIT", {"amount": {"money": int(spec["min_inr"]) * 100}})
		var l: TruckLoan = TruckLoan.new()
		l.id = world.ids.allocate(&"loan")
		l.kind = kind
		l.depot_id = depot_id
		l.principal_paise = amount
		l.outstanding_paise = amount
		l.apr_bp = int(spec["apr_bp"]) + int(RpgRules.effect(world.profile, "loan_apr_add_bp"))
		l.tenure_months = tenure
		l.emi_paise = FleetPricing.emi(amount, l.apr_bp, tenure)
		l.start_day = world.clock.day()
		world.fleet.loans[l.id] = l
		world.ledger.post(&"cash", &"loans", amount, l.id, world.clock.game_seconds, &"FIN_MEMO_LOAN_DISBURSED", l.dims())
		return SimResult.success([SimEvent.new(&"business_loan_taken", world.clock.game_seconds, {"loan": String(l.id), "kind": String(kind),
			"amount": amount, "emi": l.emi_paise})])


## Pays a loan off early (outstanding + accrued interest).
class RepayLoan extends SimCommand:
	var loan_id: StringName

	func _init(p_loan: StringName) -> void:
		loan_id = p_loan

	func command_name() -> StringName:
		return &"RepayLoan"

	func apply(world: SimWorld) -> SimResult:
		var l: TruckLoan = world.fleet.loans.get(loan_id)
		if l == null:
			return SimResult.failure(&"ERR_BIZ_UNKNOWN_LOAN")
		var now: int = world.clock.game_seconds
		var payoff: int = l.payoff_paise()
		var bad: SimResult = BusinessCommands._need_cash(world, payoff)
		if bad != null:
			return bad
		if l.accrued_interest_paise > 0:
			world.ledger.post(&"interest", &"loans", l.accrued_interest_paise, l.id, now, &"FIN_MEMO_LOAN_INTEREST", l.dims())
			l.outstanding_paise += l.accrued_interest_paise
			l.accrued_interest_paise = 0
		if l.outstanding_paise > 0:
			world.ledger.post(&"loans", &"cash", l.outstanding_paise, l.id, now, &"FIN_MEMO_LOAN_REPAID", l.dims())
		world.fleet.loans.erase(l.id)
		if l.truck_id != &"":
			var t: FleetTruck = world.fleet.truck(l.truck_id)
			if t != null:
				t.loan_id = &""
		return SimResult.success([SimEvent.new(&"loan_closed", now, {"truck": String(l.truck_id), "loan": String(l.id)})])


## Buys (owned = true) or leases a depot plot. Buying can be part-financed
## by a depot loan taken afterwards against it.
class AcquireDepot extends SimCommand:
	var depot_id: StringName
	var owned: bool

	func _init(p_depot: StringName, p_owned: bool) -> void:
		depot_id = p_depot
		owned = p_owned

	func command_name() -> StringName:
		return &"AcquireDepot"

	func apply(world: SimWorld) -> SimResult:
		var bad: SimResult = BusinessCommands._need_registered(world)
		if bad != null:
			return bad
		var def: Dictionary = BusinessCommands.bd().depot(depot_id)
		if def.is_empty():
			return SimResult.failure(&"ERR_BIZ_UNKNOWN_DEPOT")
		if world.business.depots.has_depot(depot_id):
			return SimResult.failure(&"ERR_BIZ_DEPOT_OWNED")
		if not DepotRules.region_allowed(world, depot_id):
			return SimResult.failure(&"ERR_BIZ_DEPOT_REGION_LOCKED", {"skill": {"key": &"RPG_SKILL_COMPANY_EXPANSION"}})
		var now: int = world.clock.game_seconds
		var price: int = DepotRules.price_paise(depot_id) if owned else 0
		# A lease needs one month's rent as a deposit-free first payment.
		var first: int = DepotRules.lease_day_paise(depot_id) * SimClock.DAYS_PER_MONTH if not owned else 0
		bad = BusinessCommands._need_cash(world, price + first)
		if bad != null:
			return bad
		var dep: Dictionary = {"id": String(depot_id), "place": String(def["place"]), "owned": owned, "price": price, "book": price,
			"modules": {"parking": 0}, "opened_day": world.clock.day()}
		world.business.depots.depots[depot_id] = dep
		if price > 0:
			world.ledger.post(&"depot_property", &"cash", price, depot_id, now, DepotRules.MEMO_PURCHASE, {"depot": depot_id})
		if first > 0:
			world.ledger.post(&"depot_costs", &"cash", first, depot_id, now, DepotRules.MEMO_COSTS, {"depot": depot_id})
		var ev: Array[SimEvent] = [SimEvent.new(&"depot_acquired", now, {"depot": String(depot_id), "owned": owned, "price": price})]
		ev.append_array(BusinessRules.update_stage(world))
		return SimResult.success(ev)


## Builds the next level of a module (capitalised into the depot's book value).
class BuildDepotModule extends SimCommand:
	var depot_id: StringName
	var module: StringName

	func _init(p_depot: StringName, p_module: StringName) -> void:
		depot_id = p_depot
		module = p_module

	func command_name() -> StringName:
		return &"BuildDepotModule"

	func apply(world: SimWorld) -> SimResult:
		var dep: Dictionary = world.business.depots.get_depot(depot_id)
		if dep.is_empty():
			return SimResult.failure(&"ERR_BIZ_UNKNOWN_DEPOT")
		if BusinessCommands.bd().module_def(module).is_empty():
			return SimResult.failure(&"ERR_BIZ_UNKNOWN_MODULE")
		var lvl: int = world.business.depots.level(depot_id, module)
		if lvl >= BusinessCommands.bd().module_max_level(module):
			return SimResult.failure(&"ERR_BIZ_MODULE_MAX")
		var cost: int = DepotRules.module_cost(depot_id, module, lvl + 1)
		var bad: SimResult = BusinessCommands._need_cash(world, cost)
		if bad != null:
			return bad
		var now: int = world.clock.game_seconds
		if cost > 0:
			world.ledger.post(&"depot_property", &"cash", cost, depot_id, now, DepotRules.MEMO_MODULE, {"depot": depot_id})
		(dep["modules"] as Dictionary)[String(module)] = lvl + 1
		dep["book"] = int(dep.get("book", 0)) + cost
		return SimResult.success([SimEvent.new(&"depot_module_built", now, {"depot": String(depot_id), "module": String(module), "level": lvl + 1, "cost": cost})])


## Closes a depot: a lease simply ends; an owned depot is sold at 90 % of
## book (the loss posts to asset disposal; a depot loan is settled first).
class CloseDepot extends SimCommand:
	var depot_id: StringName

	func _init(p_depot: StringName) -> void:
		depot_id = p_depot

	func command_name() -> StringName:
		return &"CloseDepot"

	func apply(world: SimWorld) -> SimResult:
		var dep: Dictionary = world.business.depots.get_depot(depot_id)
		if dep.is_empty():
			return SimResult.failure(&"ERR_BIZ_UNKNOWN_DEPOT")
		var now: int = world.clock.game_seconds
		var book: int = int(dep.get("book", 0))
		var proceeds: int = int(roundf(float(book) * DepotRules.SALE_SHARE / 100.0)) * 100
		var l: TruckLoan = DepotRules.loan_for_depot(world, depot_id)
		var owed: int = l.payoff_paise() if l != null else 0
		if owed > proceeds + world.ledger.balance(&"cash"):
			return SimResult.failure(&"ERR_LEDGER_INSUFFICIENT_FUNDS", {"amount": {"money": owed - proceeds}})
		if proceeds > 0:
			world.ledger.post(&"cash", &"depot_property", proceeds, depot_id, now, DepotRules.MEMO_SOLD, {"depot": depot_id})
		if book - proceeds > 0:
			world.ledger.post(&"asset_disposal", &"depot_property", book - proceeds, depot_id, now, DepotRules.MEMO_SOLD, {"depot": depot_id})
		if l != null:
			if l.accrued_interest_paise > 0:
				world.ledger.post(&"interest", &"loans", l.accrued_interest_paise, l.id, now, &"FIN_MEMO_LOAN_INTEREST", l.dims())
				l.outstanding_paise += l.accrued_interest_paise
				l.accrued_interest_paise = 0
			if l.outstanding_paise > 0:
				world.ledger.post(&"loans", &"cash", l.outstanding_paise, l.id, now, &"FIN_MEMO_LOAN_REPAID", l.dims())
			world.fleet.loans.erase(l.id)
		DepotRules.release(world, depot_id)
		return SimResult.success([SimEvent.new(&"depot_closed", now, {"depot": String(depot_id), "proceeds": proceeds})])


## Manual dispatch (business-economy §7.3): a board offer, a truck, a driver.
class DispatchContract extends SimCommand:
	var contract_id: StringName
	var truck_id: StringName
	var driver_id: StringName

	func _init(p_contract: StringName, p_truck: StringName, p_driver: StringName) -> void:
		contract_id = p_contract
		truck_id = p_truck
		driver_id = p_driver

	func command_name() -> StringName:
		return &"DispatchContract"

	func apply(world: SimWorld) -> SimResult:
		var c: Contract = world.contracts.find_offer(contract_id)
		if c == null:
			return SimResult.failure(&"ERR_CON_UNKNOWN", {"contract": String(contract_id)})
		var t: FleetTruck = world.fleet.truck(truck_id)
		var d: Driver = world.business.driver(driver_id)
		var why: Dictionary = FleetSim.dispatch_problem(world, c, t, d)
		if not why.is_empty():
			return SimResult.failure(&"ERR_BIZ_CANNOT_DISPATCH", {"reason": {"key": String(why["key"]), "args": why.get("args", {})}})
		var e: Dictionary = FleetSim.estimate(world, t, d, c)
		if e.is_empty():
			return SimResult.failure(&"ERR_BIZ_NO_ROUTE")
		world.contracts.remove_offer(c.id)
		var trip: FleetTrip = FleetSim.start_trip(world, c, t, d, e["legs"], e)
		return SimResult.success([SimEvent.new(&"fleet_dispatched", world.clock.game_seconds, {"trip": String(trip.id), "contract": String(c.id),
			"truck": String(t.id), "driver": String(d.id), "auto": false, "profit": int(e["profit"])})])


## Sends an idle company truck (with its driver) to a place, e.g. home.
class SendTruck extends SimCommand:
	var truck_id: StringName
	var place: StringName

	func _init(p_truck: StringName, p_place: StringName) -> void:
		truck_id = p_truck
		place = p_place

	func command_name() -> StringName:
		return &"SendTruck"

	func apply(world: SimWorld) -> SimResult:
		var t: FleetTruck = world.fleet.truck(truck_id)
		var d: Driver = world.business.driver_for_truck(truck_id)
		if t == null:
			return SimResult.failure(&"ERR_FLEET_UNKNOWN_TRUCK", {"truck": String(truck_id)})
		if d == null:
			return SimResult.failure(&"ERR_BIZ_NO_DRIVER")
		if d.status != Driver.IDLE or world.business.trip_for_truck(truck_id) != null:
			return SimResult.failure(&"ERR_BIZ_TRUCK_BUSY")
		if t.location == place:
			return SimResult.failure(&"ERR_BIZ_ALREADY_THERE")
		var trip: FleetTrip = FleetSim.start_reposition(world, t, d, place)
		if trip == null:
			return SimResult.failure(&"ERR_BIZ_NO_ROUTE")
		return SimResult.success([SimEvent.new(&"fleet_dispatched", world.clock.game_seconds, {"trip": String(trip.id), "contract": "",
			"truck": String(t.id), "driver": String(d.id), "auto": false})])
