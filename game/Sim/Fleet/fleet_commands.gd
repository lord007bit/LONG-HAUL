class_name FleetCommands
extends RefCounted
## Typed commands for owning, buying, selling, maintaining, upgrading and
## customising trucks (Stage 3 gameplay: dealer, workshop, garage). Same
## pattern as LedgerCommands: validate first, then mutate through the Ledger.
## Every posting carries the `truck` dimension, so P&L by truck works.


static func _cat() -> TruckCatalog:
	return TruckCatalog.shared()


static func _fail_truck(world: SimWorld, truck_id: StringName) -> SimResult:
	if world.fleet.truck(truck_id) == null:
		return SimResult.failure(&"ERR_FLEET_UNKNOWN_TRUCK", {"truck": String(truck_id)})
	return null


static func _need_cash(world: SimWorld, amount: int) -> SimResult:
	if world.ledger.balance(&"cash") < amount:
		return SimResult.failure(&"ERR_LEDGER_INSUFFICIENT_FUNDS", {"amount": {"money": amount}})
	return null


## Essentials (fuel, repairs and servicing, a meal or a bed, overdue EMIs) may also use
## the cash-credit line's unused limit (CreditLine): an owner is never
## stranded with a broken or empty truck while the bank would still pay.
## Discretionary spending keeps _need_cash.
static func _need_funds(world: SimWorld, amount: int) -> SimResult:
	if world.credit.available(world) < amount:
		return SimResult.failure(&"ERR_LEDGER_INSUFFICIENT_FUNDS", {"amount": {"money": amount}})
	return null


## Skill / background loan terms for player purchases (rpg §6.5).
static func _apr_add(world: SimWorld) -> int:
	return int(RpgRules.effect(world.profile, "loan_apr_add_bp"))


static func _fee_mul(world: SimWorld) -> float:
	return RpgRules.effect(world.profile, "processing_fee_mul")


## Misdiagnosis chance at a workshop tier after Troubleshooting.
static func misdiagnosis(world: SimWorld, shop: Dictionary) -> float:
	return float(shop["misdiagnosis"]) * RpgRules.effect(world.profile, "misdiagnosis_mul")


static func _tier_ok(tier: int) -> SimResult:
	if _cat().workshop_tier(tier).is_empty():
		return SimResult.failure(&"ERR_WORKSHOP_BAD_TIER", {"tier": tier})
	return null


## Career start (finance.json "starter"): owner capital, then the used LP1109
## bought on a used-vehicle loan, leaving the starter cash in hand.
class SetupStarterCareer extends SimCommand:
	func command_name() -> StringName:
		return &"SetupStarterCareer"

	func apply(world: SimWorld) -> SimResult:
		if not world.fleet.trucks.is_empty():
			return SimResult.failure(&"ERR_FLEET_ALREADY_STARTED")
		var cat: TruckCatalog = FleetCommands._cat()
		var s: Dictionary = cat.finance()["starter"]
		var price: int = int(s["price_inr"]) * 100
		var loan: int = int(s["loan_inr"]) * 100
		var down: int = price - loan
		var fee: int = FleetPricing.processing_fee(cat, loan)
		var capital: int = int(s["cash_inr"]) * 100 + down + fee
		var r: SimResult = world.ledger.post(&"cash", &"owner_equity", capital, &"career_start", world.clock.game_seconds, &"FIN_MEMO_STARTING_CAPITAL")
		if not r.ok:
			return r
		var t: FleetTruck = FleetTruck.new()
		t.model = StringName(s["model"])
		t.model_year = int(s["year"])
		t.body_id = StringName(s.get("body", ""))
		t.paint = StringName(s.get("paint", "sahyadri_orange"))
		t.condition = VehicleCondition.new(float(s["condition"]))
		t.condition.odometer_km = float(s["odometer_km"])
		var events: Array[SimEvent] = world.fleet.acquire(world, cat, t, price, true, down, int(s["tenure_months"]))
		world.fleet.original_truck = t.id
		for dealer: StringName in FleetState.DEALERS:
			world.fleet.refresh_listings(world, cat, dealer)
		return SimResult.success(events)


## New-truck price after Business Negotiation's dealer discount.
static func new_truck_price(world: SimWorld, cat: TruckCatalog, model: StringName) -> int:
	return int(roundf(float(FleetPricing.new_price_paise(cat, model)) * RpgRules.effect(world.profile, "new_truck_price_mul") / 100.0)) * 100


class BuyNewTruck extends SimCommand:
	var dealer: StringName
	var model: StringName
	var body_id: StringName
	var paint: StringName
	var down_paise: int
	var tenure_months: int

	func _init(p_dealer: StringName, p_model: StringName, p_body: StringName = &"", p_paint: StringName = &"",
			p_down: int = 0, p_tenure: int = 0) -> void:
		dealer = p_dealer
		model = p_model
		body_id = p_body
		paint = p_paint
		down_paise = p_down
		tenure_months = p_tenure

	func command_name() -> StringName:
		return &"BuyNewTruck"

	func apply(world: SimWorld) -> SimResult:
		var cat: TruckCatalog = FleetCommands._cat()
		if not FleetState.DEALERS.has(dealer):
			return SimResult.failure(&"ERR_FLEET_UNKNOWN_DEALER", {"dealer": String(dealer)})
		if not cat.has_truck(model) or not bool(cat.truck_data(model).get("sold_new", true)):
			return SimResult.failure(&"ERR_FLEET_NOT_SOLD_NEW", {"model": String(model)})
		var d: Dictionary = cat.truck_data(model)
		var b: StringName = body_id if body_id != &"" else StringName(d.get("body", ""))
		var bodies: Array = d.get("bodies", [])
		if b != &"" and not bodies.has(String(b)):
			return SimResult.failure(&"ERR_FLEET_BODY_NOT_OFFERED", {"body": String(b)})
		var price: int = FleetCommands.new_truck_price(world, cat, model)
		var prob: Dictionary = world.fleet.purchase_problem(world, cat, price, false, down_paise, tenure_months, FleetCommands._fee_mul(world))
		if not prob.is_empty():
			return SimResult.failure(prob["key"], prob["args"])
		var t: FleetTruck = FleetTruck.new()
		t.model = model
		t.model_year = FleetPricing.year_at_day(world.clock.day())
		t.body_id = b
		if paint != &"" and not FleetPricing.cosmetic_entry(cat, "paints", paint).is_empty():
			t.paint = paint
		t.condition = VehicleCondition.new(1.0)
		t.condition.odometer_km = 25.0      # delivery km
		return SimResult.success(world.fleet.acquire(world, cat, t, price, false, down_paise, tenure_months,
			FleetCommands._apr_add(world), FleetCommands._fee_mul(world)))


class BuyUsedTruck extends SimCommand:
	var dealer: StringName
	var listing: int
	var down_paise: int
	var tenure_months: int

	func _init(p_dealer: StringName, p_listing: int, p_down: int = 0, p_tenure: int = 0) -> void:
		dealer = p_dealer
		listing = p_listing
		down_paise = p_down
		tenure_months = p_tenure

	func command_name() -> StringName:
		return &"BuyUsedTruck"

	func apply(world: SimWorld) -> SimResult:
		var cat: TruckCatalog = FleetCommands._cat()
		var items: Array = world.fleet.dealer_listings(dealer)
		var idx: int = -1
		for i: int in items.size():
			if int((items[i] as Dictionary)["listing"]) == listing:
				idx = i
		if idx < 0:
			return SimResult.failure(&"ERR_FLEET_LISTING_GONE")
		var item: Dictionary = items[idx]
		var price: int = int(item["price"])
		var prob: Dictionary = world.fleet.purchase_problem(world, cat, price, true, down_paise, tenure_months, FleetCommands._fee_mul(world))
		if not prob.is_empty():
			return SimResult.failure(prob["key"], prob["args"])
		var t: FleetTruck = FleetState.truck_from_listing(item, world.rng.stream(&"dealer"))
		items.remove_at(idx)
		return SimResult.success(world.fleet.acquire(world, cat, t, price, true, down_paise, tenure_months,
			FleetCommands._apr_add(world), FleetCommands._fee_mul(world)))


## Sells a truck to the dealer at the trade-in price; the loan is paid off
## from the proceeds (and cash, if the proceeds do not cover it).
class SellTruck extends SimCommand:
	var truck_id: StringName

	func _init(p_truck: StringName) -> void:
		truck_id = p_truck

	func command_name() -> StringName:
		return &"SellTruck"

	func apply(world: SimWorld) -> SimResult:
		var bad: SimResult = FleetCommands._fail_truck(world, truck_id)
		if bad != null:
			return bad
		if world.fleet.trucks.size() <= 1:
			return SimResult.failure(&"ERR_FLEET_LAST_TRUCK")
		if world.business.trip_for_truck(truck_id) != null:
			return SimResult.failure(&"ERR_BIZ_TRUCK_BUSY")
		var cat: TruckCatalog = FleetCommands._cat()
		var t: FleetTruck = world.fleet.truck(truck_id)
		var proceeds: int = FleetPricing.trade_in_price(cat, t.market_value(cat, FleetPricing.year_at_day(world.clock.day())))
		var l: TruckLoan = world.fleet.loan_for(truck_id)
		var owed: int = l.payoff_paise() if l != null else 0
		if proceeds + world.credit.available(world) < owed:    # selling to get out of debt
			return SimResult.failure(&"ERR_FLEET_SALE_DOES_NOT_CLEAR_LOAN", {"amount": {"money": owed}})
		world.fleet.dispose(world, t, proceeds, false)
		return SimResult.success([SimEvent.new(&"truck_sold", world.clock.game_seconds,
			{"truck": String(truck_id), "proceeds": proceeds, "loan_cleared": owed})])


class SetActiveTruck extends SimCommand:
	var truck_id: StringName

	func _init(p_truck: StringName) -> void:
		truck_id = p_truck

	func command_name() -> StringName:
		return &"SetActiveTruck"

	func apply(world: SimWorld) -> SimResult:
		var bad: SimResult = FleetCommands._fail_truck(world, truck_id)
		if bad != null:
			return bad
		world.fleet.active_truck = truck_id
		return SimResult.success([SimEvent.new(&"active_truck_changed", world.clock.game_seconds, {"truck": String(truck_id)})])


## Free inspection (vehicles-physics §5): reports each component's condition
## with the tier's measurement noise; at the tier's misdiagnosis rate one
## healthy component is reported as worn (a phantom fault).
class InspectTruck extends SimCommand:
	var truck_id: StringName
	var tier: int

	func _init(p_truck: StringName, p_tier: int) -> void:
		truck_id = p_truck
		tier = p_tier

	func command_name() -> StringName:
		return &"InspectTruck"

	func apply(world: SimWorld) -> SimResult:
		var bad: SimResult = FleetCommands._fail_truck(world, truck_id)
		if bad == null:
			bad = FleetCommands._tier_ok(tier)
		if bad != null:
			return bad
		var shop: Dictionary = FleetCommands._cat().workshop_tier(tier)
		var rng: SimRng = world.rng.stream(&"workshop")
		var t: FleetTruck = world.fleet.truck(truck_id)
		var reported: Dictionary = {}
		var noise: float = float(shop["noise"])
		for c: StringName in VehicleCondition.COMPONENTS:
			var n: float = (rng.next_float() + rng.next_float() - 1.0) * noise
			reported[String(c)] = snappedf(clampf(t.condition.get_c(c) + n, 0.0, 1.0), 0.01)
		var phantom: String = ""
		if rng.next_float() < FleetCommands.misdiagnosis(world, shop):
			var c2: StringName = VehicleCondition.COMPONENTS[rng.pick_index(VehicleCondition.COMPONENTS.size())]
			phantom = String(c2)
			reported[phantom] = snappedf(clampf(t.condition.get_c(c2) - 0.4, 0.05, 1.0), 0.01)
		var fails: Array[String] = []
		for f: StringName in t.condition.failures:
			fails.append(String(f))
		# Troubleshooting: the player spots the phantom fault the shop reported.
		var suspect: String = phantom if RpgRules.has_flag(world.profile, "aid_detect_misdiagnosis") else ""
		t.last_inspection = {"tier": tier, "day": world.clock.day(), "reported": reported, "failures": fails, "phantom": phantom, "suspect": suspect}
		return SimResult.success([SimEvent.new(&"truck_inspected", world.clock.game_seconds, {"truck": String(truck_id), "tier": tier})])


## Repairs or replaces one component at a workshop tier. Priced on the last
## inspection report; at the tier's misdiagnosis rate the job only half-fixes
## the part (the mechanic chased the wrong fault), and the bill is the same.
class RepairComponent extends SimCommand:
	var truck_id: StringName
	var component: StringName
	var tier: int
	var replace: bool

	func _init(p_truck: StringName, p_component: StringName, p_tier: int, p_replace: bool = false) -> void:
		truck_id = p_truck
		component = p_component
		tier = p_tier
		replace = p_replace

	func command_name() -> StringName:
		return &"RepairComponent"

	func apply(world: SimWorld) -> SimResult:
		var bad: SimResult = FleetCommands._fail_truck(world, truck_id)
		if bad == null:
			bad = FleetCommands._tier_ok(tier)
		if bad != null:
			return bad
		if not VehicleCondition.COMPONENTS.has(component):
			return SimResult.failure(&"ERR_WORKSHOP_UNKNOWN_COMPONENT", {"component": String(component)})
		var cat: TruckCatalog = FleetCommands._cat()
		var t: FleetTruck = world.fleet.truck(truck_id)
		if t.last_inspection.is_empty():
			return SimResult.failure(&"ERR_WORKSHOP_INSPECT_FIRST")
		var believed: float = float((t.last_inspection["reported"] as Dictionary).get(String(component), t.condition.get_c(component)))
		var cost: int = FleetPricing.component_quote(cat, t.model, component, tier, believed, replace)
		bad = FleetCommands._need_funds(world, cost)
		if bad != null:
			return bad
		var shop: Dictionary = cat.workshop_tier(tier)
		var m: Dictionary = cat.maintenance()
		var amount: float = float(m["replace_restore"]) if replace else float(m["repair_restore"])
		var misdiagnosed: bool = world.rng.stream(&"workshop").next_float() < FleetCommands.misdiagnosis(world, shop)
		if misdiagnosed:
			amount *= 0.5
		var before: float = t.condition.get_c(component)
		t.condition.restore(component, amount, float(shop["parts_quality"]), t.condition.odometer_km,
			("replace" if replace else "repair") + ("_misdiagnosed" if misdiagnosed else ""))
		(t.last_inspection["reported"] as Dictionary)[String(component)] = snappedf(t.condition.get_c(component), 0.01)
		FleetState.post(world, &"maintenance", &"cash", cost, truck_id, &"FIN_MEMO_REPAIR", truck_id)
		return SimResult.success([SimEvent.new(&"truck_repaired", world.clock.game_seconds,
			{"truck": String(truck_id), "component": String(component), "cost": cost, "before": before,
			"after": t.condition.get_c(component), "replace": replace})])


## Full-service price after Maintenance Planning.
## Khalasi background (mentor_known): Anwar, the mentor, services your
## truck at a discount.
const MENTOR_SERVICE_MUL: float = 0.9


static func full_service_cost(world: SimWorld, cat: TruckCatalog, tier: int) -> int:
	var mul: float = RpgRules.effect(world.profile, "service_cost_mul")
	if RpgRules.has_flag(world.profile, "mentor_known"):
		mul *= MENTOR_SERVICE_MUL
	return int(roundf(float(FleetPricing.full_service_quote(cat, tier)) * mul / 100.0)) * 100


## One-click full service: resets every service interval and freshens the
## serviced components (+10 % of the gap, at the tier's parts quality).
class FullService extends SimCommand:
	var truck_id: StringName
	var tier: int

	func _init(p_truck: StringName, p_tier: int) -> void:
		truck_id = p_truck
		tier = p_tier

	func command_name() -> StringName:
		return &"FullService"

	func apply(world: SimWorld) -> SimResult:
		var bad: SimResult = FleetCommands._fail_truck(world, truck_id)
		if bad == null:
			bad = FleetCommands._tier_ok(tier)
		if bad != null:
			return bad
		var cat: TruckCatalog = FleetCommands._cat()
		var cost: int = FleetCommands.full_service_cost(world, cat, tier)
		bad = FleetCommands._need_funds(world, cost)
		if bad != null:
			return bad
		var t: FleetTruck = world.fleet.truck(truck_id)
		var q: float = float(cat.workshop_tier(tier)["parts_quality"])
		for comp: Dictionary in cat.components():
			if float(comp.get("service_km", 0.0)) > 0.0:
				var c: StringName = StringName(comp["id"])
				var before: float = t.condition.get_c(c)
				t.condition.condition[c] = clampf(maxf(before, lerpf(before, 1.0, 0.1) * q), 0.0, 1.0)
				t.condition.km_since_service[c] = 0.0
		t.condition.history.append({"km": t.condition.odometer_km, "event": "full_service", "component": "", "before": 0.0, "after": 0.0})
		FleetState.post(world, &"maintenance", &"cash", cost, truck_id, &"FIN_MEMO_FULL_SERVICE", truck_id)
		return SimResult.success([SimEvent.new(&"truck_serviced", world.clock.game_seconds, {"truck": String(truck_id), "cost": cost})])


## Fits an upgrade (capitalised into the truck's book value), or performs a
## one-shot restoration upgrade such as an engine overhaul (maintenance).
class InstallUpgrade extends SimCommand:
	var truck_id: StringName
	var upgrade_id: StringName

	func _init(p_truck: StringName, p_upgrade: StringName) -> void:
		truck_id = p_truck
		upgrade_id = p_upgrade

	func command_name() -> StringName:
		return &"InstallUpgrade"

	func apply(world: SimWorld) -> SimResult:
		var bad: SimResult = FleetCommands._fail_truck(world, truck_id)
		if bad != null:
			return bad
		var cat: TruckCatalog = FleetCommands._cat()
		var t: FleetTruck = world.fleet.truck(truck_id)
		var problem: StringName = t.upgrade_problem(cat, upgrade_id)
		if problem != &"":
			return SimResult.failure(problem, {"upgrade": String(upgrade_id)})
		var cost: int = FleetPricing.upgrade_cost(cat, t.model, upgrade_id)
		bad = FleetCommands._need_cash(world, cost)
		if bad != null:
			return bad
		var u: Dictionary = cat.upgrade(upgrade_id)
		var e: Dictionary = u.get("effect", {})
		if e.has("restore"):
			var c: StringName = StringName(e["restore"])
			t.condition.restore(c, 1.0, 1.0, t.condition.odometer_km, "overhaul")
			FleetState.post(world, &"maintenance", &"cash", cost, truck_id, &"FIN_MEMO_REPAIR", truck_id)
		else:
			t.upgrades.append(upgrade_id)
			FleetTruck.apply_upgrade_to_condition(t.condition, u)
			t.book_value_paise += cost
			FleetState.post(world, &"vehicles", &"cash", cost, truck_id, &"FIN_MEMO_UPGRADE", truck_id)
		return SimResult.success([SimEvent.new(&"upgrade_installed", world.clock.game_seconds,
			{"truck": String(truck_id), "upgrade": String(upgrade_id), "cost": cost})])


## Body builder: swaps the load body (capitalised; the old body is scrapped).
class ChangeBody extends SimCommand:
	var truck_id: StringName
	var body_id: StringName

	func _init(p_truck: StringName, p_body: StringName) -> void:
		truck_id = p_truck
		body_id = p_body

	func command_name() -> StringName:
		return &"ChangeBody"

	func apply(world: SimWorld) -> SimResult:
		var bad: SimResult = FleetCommands._fail_truck(world, truck_id)
		if bad != null:
			return bad
		var cat: TruckCatalog = FleetCommands._cat()
		var t: FleetTruck = world.fleet.truck(truck_id)
		if t.body_id == body_id or not (cat.truck_data(t.model).get("bodies", []) as Array).has(String(body_id)):
			return SimResult.failure(&"ERR_FLEET_BODY_NOT_OFFERED", {"body": String(body_id)})
		var cost: int = FleetPricing.body_cost(cat, t.model, body_id)
		bad = FleetCommands._need_cash(world, cost)
		if bad != null:
			return bad
		t.body_id = body_id
		t.book_value_paise += cost
		FleetState.post(world, &"vehicles", &"cash", cost, truck_id, &"FIN_MEMO_BODY_CHANGE", truck_id)
		return SimResult.success([SimEvent.new(&"body_changed", world.clock.game_seconds, {"truck": String(truck_id), "body": String(body_id), "cost": cost})])


## Paint, truck-art decal or an accessory (expensed to "customisation").
class Customise extends SimCommand:
	var truck_id: StringName
	var kind: StringName      # paint | decal | accessory
	var item_id: StringName

	func _init(p_truck: StringName, p_kind: StringName, p_item: StringName) -> void:
		truck_id = p_truck
		kind = p_kind
		item_id = p_item

	func command_name() -> StringName:
		return &"Customise"

	func apply(world: SimWorld) -> SimResult:
		var bad: SimResult = FleetCommands._fail_truck(world, truck_id)
		if bad != null:
			return bad
		var cat: TruckCatalog = FleetCommands._cat()
		var t: FleetTruck = world.fleet.truck(truck_id)
		var group: String = {&"paint": "paints", &"decal": "decals", &"accessory": "accessories"}.get(kind, "")
		if group == "" or FleetPricing.cosmetic_entry(cat, group, item_id).is_empty():
			return SimResult.failure(&"ERR_CUSTOMISE_UNKNOWN", {"item": String(item_id)})
		var cost: int
		var memo: StringName
		match kind:
			&"paint":
				if t.paint == item_id:
					return SimResult.failure(&"ERR_CUSTOMISE_ALREADY")
				cost = FleetPricing.paint_cost(cat, t.model)
				memo = &"FIN_MEMO_PAINT"
			&"decal":
				if t.decal == item_id:
					return SimResult.failure(&"ERR_CUSTOMISE_ALREADY")
				cost = int(FleetPricing.cosmetic_entry(cat, group, item_id).get("cost_inr", 0)) * 100
				memo = &"FIN_MEMO_DECAL"
			_:
				if t.accessories.has(item_id):
					return SimResult.failure(&"ERR_CUSTOMISE_ALREADY")
				cost = int(FleetPricing.cosmetic_entry(cat, group, item_id).get("cost_inr", 0)) * 100
				memo = &"FIN_MEMO_ACCESSORY"
		bad = FleetCommands._need_cash(world, cost)
		if bad != null:
			return bad
		match kind:
			&"paint":
				t.paint = item_id
			&"decal":
				t.decal = item_id
			_:
				t.accessories.append(item_id)
		FleetState.post(world, &"customisation", &"cash", cost, truck_id, memo, truck_id)
		return SimResult.success([SimEvent.new(&"truck_customised", world.clock.game_seconds,
			{"truck": String(truck_id), "kind": String(kind), "item": String(item_id), "cost": cost})])


## Writes wear, fuel and driving time from a drive back into the sim. The
## physics only ever wears a truck: the odometer cannot go back, no component
## can improve and the tank cannot gain diesel (a repair or refuel is its own
## command), so a stale or tampered snapshot is refused.
## Skill effects apply to the reported deltas here, in the Sim: Component
## Longevity / Tyre Care / Brake Master / Rough Roads / Multi-Axle scale the
## wear, Eco Driving scales the diesel burned. `use` keys (all optional):
## fuel_l (tank level), drive_s (seconds driven, for fatigue), rough_frac
## (share of km on rough roads), lifted_frac (share with a lifted axle).
class RecordTruckUse extends SimCommand:
	var truck_id: StringName
	var condition_data: Dictionary
	var use: Dictionary

	func _init(p_truck: StringName, p_condition: Dictionary, p_use: Dictionary = {}) -> void:
		truck_id = p_truck
		condition_data = p_condition
		use = p_use

	func command_name() -> StringName:
		return &"RecordTruckUse"

	func apply(world: SimWorld) -> SimResult:
		var bad: SimResult = FleetCommands._fail_truck(world, truck_id)
		if bad != null:
			return bad
		var t: FleetTruck = world.fleet.truck(truck_id)
		var c: VehicleCondition = VehicleCondition.deserialize(condition_data)
		if c.odometer_km + 0.001 < t.condition.odometer_km:
			return SimResult.failure(&"ERR_FLEET_USE_INVALID")
		for comp: StringName in VehicleCondition.COMPONENTS:
			if c.get_c(comp) > t.condition.get_c(comp) + 0.0001:
				return SimResult.failure(&"ERR_FLEET_USE_INVALID")
		var has_fuel: bool = use.has("fuel_l")
		var reported_fuel: float = float(use.get("fuel_l", t.fuel_l))
		if has_fuel and reported_fuel > t.fuel_l + 0.01:
			return SimResult.failure(&"ERR_FLEET_USE_INVALID")
		var km: float = c.odometer_km - t.condition.odometer_km
		var p: RpgProfile = world.profile
		var rough: float = clampf(float(use.get("rough_frac", 0.0)), 0.0, 1.0)
		var lifted: float = clampf(float(use.get("lifted_frac", 0.0)), 0.0, 1.0)
		for comp: StringName in VehicleCondition.COMPONENTS:
			var before: float = t.condition.get_c(comp)
			var m: float = FleetCommands.wear_skill_mul(p, comp, rough, lifted)
			c.condition[comp] = clampf(before - (before - c.get_c(comp)) * m, 0.0, 1.0)
		c.wear_mul = t.condition.wear_mul.duplicate()
		c.cooling_mul = t.condition.cooling_mul
		c.history = t.condition.history.duplicate(true)
		t.condition = c
		var burned: float = 0.0
		if has_fuel:
			burned = (t.fuel_l - reported_fuel) * RpgRules.effect(p, "fuel_mul")
			t.fuel_l = snappedf(maxf(t.fuel_l - burned, 0.0), 0.001)
		var events: Array[SimEvent] = [SimEvent.new(&"truck_used", world.clock.game_seconds,
			{"truck": String(truck_id), "km": km, "fuel_used_l": snappedf(burned, 0.01)})]
		events.append_array(RpgRules.drive(world, int(use.get("drive_s", 0))))
		return SimResult.success(events)


## Combined skill multiplier on one component's wear.
static func wear_skill_mul(p: RpgProfile, comp: StringName, rough_frac: float = 0.0, lifted_frac: float = 0.0) -> float:
	var m: float = RpgRules.effect(p, "wear_mul")
	match comp:
		&"tyres":
			m *= RpgRules.effect(p, "tyre_wear_mul")
			m *= lerpf(1.0, RpgRules.effect(p, "lift_tyre_wear_mul"), lifted_frac)
			m *= lerpf(1.0, RpgRules.effect(p, "rough_wear_mul"), rough_frac)
		&"brakes":
			m *= RpgRules.effect(p, "brake_wear_mul")
		&"suspension", &"chassis":
			m *= lerpf(1.0, RpgRules.effect(p, "rough_wear_mul"), rough_frac)
	return m


## Buys diesel at a fuel station (business-economy: regional diesel price x
## the economy's fuel index). Litres are capped at the free tank space.
class BuyFuel extends SimCommand:
	var truck_id: StringName
	var litres: float
	var region: StringName

	func _init(p_truck: StringName, p_litres: float, p_region: StringName) -> void:
		truck_id = p_truck
		litres = p_litres
		region = p_region

	func command_name() -> StringName:
		return &"BuyFuel"

	func apply(world: SimWorld) -> SimResult:
		var bad: SimResult = FleetCommands._fail_truck(world, truck_id)
		if bad != null:
			return bad
		var t: FleetTruck = world.fleet.truck(truck_id)
		var space: float = maxf(t.tank_l(FleetCommands._cat()) - t.fuel_l, 0.0)
		var l: float = snappedf(minf(litres, space), 0.01)
		if l < 0.5:
			return SimResult.failure(&"ERR_FUEL_TANK_FULL")
		var price: int = world.economy.diesel_paise(region)
		var cost: int = int(roundf(l * float(price)))
		var funds: int = world.credit.available(world)
		if funds < cost:
			# Fill what the cash and the credit line allow (at least one litre).
			l = floorf(float(funds) / float(price))
			if l < 1.0:
				return SimResult.failure(&"ERR_LEDGER_INSUFFICIENT_FUNDS", {"amount": {"money": cost}})
			cost = int(roundf(l * float(price)))
		t.fuel_l = snappedf(t.fuel_l + l, 0.001)
		FleetState.post(world, &"fuel", &"cash", cost, truck_id, &"FIN_MEMO_DIESEL", truck_id)
		world.profile.add_stat("fuel_l", l)
		return SimResult.success([SimEvent.new(&"fuel_bought", world.clock.game_seconds,
			{"truck": String(truck_id), "litres": l, "cost": cost, "price": price, "fuel_l": t.fuel_l})])


## Pays a toll plaza (FASTag) at the tariff for the truck's axle class.
class PayToll extends SimCommand:
	var truck_id: StringName
	var poi_id: int

	func _init(p_truck: StringName, p_poi: int) -> void:
		truck_id = p_truck
		poi_id = p_poi

	func command_name() -> StringName:
		return &"PayToll"

	func apply(world: SimWorld) -> SimResult:
		var bad: SimResult = FleetCommands._fail_truck(world, truck_id)
		if bad != null:
			return bad
		var net: RoadNetwork = RoadNetwork.shared()
		if poi_id < 0 or poi_id >= net.pois.size() or net.pois[poi_id].kind != RoadPoi.KIND_TOLL:
			return SimResult.failure(&"ERR_TOLL_UNKNOWN_PLAZA")
		var poi: RoadPoi = net.pois[poi_id]
		var t: FleetTruck = world.fleet.truck(truck_id)
		var axles: int = t.build_spec(FleetCommands._cat()).axles.size()
		var amount: int = TollTariff.charge_paise(WorldData.shared().poi_rules(), poi, TollTariff.axle_class_for(axles), true)
		if amount <= 0:
			return SimResult.success([])
		# FASTag debits even into overdraft; the ledger records the true cost.
		FleetState.post(world, &"tolls", &"cash", amount, truck_id, &"FIN_MEMO_TOLL", truck_id)
		world.profile.add_stat("tolls_paid", float(amount))
		return SimResult.success([SimEvent.new(&"toll_paid", world.clock.game_seconds,
			{"truck": String(truck_id), "poi": poi_id, "amount": amount, "name_key": String(poi.name_key)})])


# --- DIY maintenance (Mechanic tree) ------------------------------------------------

## DIY parts price: the part only, no labour or shop multiplier.
static func diy_quote(cat: TruckCatalog, model: StringName, component: StringName, cond: float, replace: bool) -> int:
	var comp: Dictionary = cat.component(component)
	var parts: float = float(FleetPricing.new_price_paise(cat, model)) * float(comp.get("part_share", 0.0))
	if not replace:
		parts *= 0.5 * (1.0 - clampf(cond, 0.0, 1.0))
	return maxi(int(roundf(parts / 100.0)) * 100, 100)


## Hours a DIY job takes: shop labour x 1.5 (amateur) x Repair Proficiency.
static func diy_hours(world: SimWorld, cat: TruckCatalog, component: StringName) -> float:
	return float(cat.component(component).get("labour_h", 2.0)) * 1.5 * RpgRules.effect(world.profile, "diy_time_mul")


## Why a DIY job on `component` is not possible ({} = it is).
static func diy_problem(world: SimWorld, component: StringName) -> Dictionary:
	var p: RpgProfile = world.profile
	if p.rank(&"repair_proficiency") <= 0:
		return {"key": &"ERR_DIY_LOCKED", "args": {"skill": {"key": &"RPG_SKILL_REPAIR_PROFICIENCY"}}}
	var need: int = int(FleetCommands._cat().component(component).get("diy_skill", 99))
	var have: int = RpgRules.diy_level(p)
	if have < need:
		return {"key": &"ERR_DIY_SKILL_TOO_LOW", "args": {"need": need, "have": have}}
	return {}


## Repairs or replaces a component yourself (Repair Proficiency): parts
## only, quality capped by your DIY level, takes your own time (returned as
## "minutes" for the caller to advance the clock). No misdiagnosis, but a
## low DIY level leaves the part below a workshop job.
class DiyRepair extends SimCommand:
	var truck_id: StringName
	var component: StringName
	var replace: bool

	func _init(p_truck: StringName, p_component: StringName, p_replace: bool = false) -> void:
		truck_id = p_truck
		component = p_component
		replace = p_replace

	func command_name() -> StringName:
		return &"DiyRepair"

	func apply(world: SimWorld) -> SimResult:
		var bad: SimResult = FleetCommands._fail_truck(world, truck_id)
		if bad != null:
			return bad
		if not VehicleCondition.COMPONENTS.has(component):
			return SimResult.failure(&"ERR_WORKSHOP_UNKNOWN_COMPONENT", {"component": String(component)})
		var prob: Dictionary = FleetCommands.diy_problem(world, component)
		if not prob.is_empty():
			return SimResult.failure(prob["key"], prob["args"])
		var cat: TruckCatalog = FleetCommands._cat()
		var t: FleetTruck = world.fleet.truck(truck_id)
		var cost: int = FleetCommands.diy_quote(cat, t.model, component, t.condition.get_c(component), replace)
		bad = FleetCommands._need_funds(world, cost)
		if bad != null:
			return bad
		var m: Dictionary = cat.maintenance()
		var amount: float = float(m["replace_restore"]) if replace else float(m["repair_restore"])
		var before: float = t.condition.get_c(component)
		t.condition.restore(component, amount, RpgRules.diy_quality(world.profile), t.condition.odometer_km,
			"diy_replace" if replace else "diy_repair")
		if not t.last_inspection.is_empty():
			(t.last_inspection["reported"] as Dictionary)[String(component)] = snappedf(t.condition.get_c(component), 0.01)
		FleetState.post(world, &"maintenance", &"cash", cost, truck_id, &"FIN_MEMO_DIY_PARTS", truck_id)
		world.profile.add_stat("diy_repairs", 1.0)
		var minutes: int = int(FleetCommands.diy_hours(world, cat, component) * 60.0)
		var events: Array[SimEvent] = [SimEvent.new(&"truck_repaired", world.clock.game_seconds,
			{"truck": String(truck_id), "component": String(component), "cost": cost, "before": before,
			"after": t.condition.get_c(component), "replace": replace, "diy": true, "minutes": minutes})]
		events.append_array(RpgRules.add_xp(world, int(CareerData.shared().progression["xp"]["diy_repair"]), &"diy"))
		return SimResult.success(events)


## DIY oil service (Engine Knowledge 2): resets the service intervals of the
## serviced components for the parts price of a full service.
class DiyService extends SimCommand:
	var truck_id: StringName

	func _init(p_truck: StringName) -> void:
		truck_id = p_truck

	func command_name() -> StringName:
		return &"DiyService"

	func apply(world: SimWorld) -> SimResult:
		var bad: SimResult = FleetCommands._fail_truck(world, truck_id)
		if bad != null:
			return bad
		if not RpgRules.has_flag(world.profile, "unlock_diy_service"):
			return SimResult.failure(&"ERR_DIY_LOCKED", {"skill": {"key": &"RPG_SKILL_ENGINE_KNOWLEDGE"}})
		var cat: TruckCatalog = FleetCommands._cat()
		var cost: int = int(cat.maintenance()["full_service_parts_inr"]) * 100
		bad = FleetCommands._need_funds(world, cost)
		if bad != null:
			return bad
		var t: FleetTruck = world.fleet.truck(truck_id)
		var q: float = RpgRules.diy_quality(world.profile)
		for comp: Dictionary in cat.components():
			if float(comp.get("service_km", 0.0)) > 0.0:
				var c: StringName = StringName(comp["id"])
				var before: float = t.condition.get_c(c)
				t.condition.condition[c] = clampf(maxf(before, lerpf(before, 1.0, 0.1) * q), 0.0, 1.0)
				t.condition.km_since_service[c] = 0.0
		t.condition.history.append({"km": t.condition.odometer_km, "event": "diy_service", "component": "", "before": 0.0, "after": 0.0})
		FleetState.post(world, &"maintenance", &"cash", cost, truck_id, &"FIN_MEMO_DIY_PARTS", truck_id)
		world.profile.add_stat("diy_repairs", 1.0)
		var minutes: int = int(float(cat.maintenance()["full_service_labour_h"]) * 1.5 * RpgRules.effect(world.profile, "diy_time_mul") * 60.0)
		return SimResult.success([SimEvent.new(&"truck_serviced", world.clock.game_seconds,
			{"truck": String(truck_id), "cost": cost, "diy": true, "minutes": minutes})])


## DIY inspection (Engine Knowledge): free, exact engine and cooling readings
## (no shop noise, no misdiagnosis); other components at Garage-tier noise.
class DiyInspect extends SimCommand:
	var truck_id: StringName

	func _init(p_truck: StringName) -> void:
		truck_id = p_truck

	func command_name() -> StringName:
		return &"DiyInspect"

	func apply(world: SimWorld) -> SimResult:
		var bad: SimResult = FleetCommands._fail_truck(world, truck_id)
		if bad != null:
			return bad
		if not RpgRules.has_flag(world.profile, "aid_engine_diag"):
			return SimResult.failure(&"ERR_DIY_LOCKED", {"skill": {"key": &"RPG_SKILL_ENGINE_KNOWLEDGE"}})
		var t: FleetTruck = world.fleet.truck(truck_id)
		var rng: SimRng = world.rng.stream(&"workshop")
		var noise: float = float(FleetCommands._cat().workshop_tier(2)["noise"])
		var reported: Dictionary = {}
		for c: StringName in VehicleCondition.COMPONENTS:
			var n: float = 0.0
			if c != &"engine" and c != &"cooling":
				n = (rng.next_float() + rng.next_float() - 1.0) * noise
			reported[String(c)] = snappedf(clampf(t.condition.get_c(c) + n, 0.0, 1.0), 0.01)
		var fails: Array[String] = []
		for f: StringName in t.condition.failures:
			fails.append(String(f))
		t.last_inspection = {"tier": 0, "day": world.clock.day(), "reported": reported, "failures": fails, "phantom": "", "suspect": ""}
		return SimResult.success([SimEvent.new(&"truck_inspected", world.clock.game_seconds, {"truck": String(truck_id), "tier": 0})])


## Roadside temporary fix (Roadside Rescue): clears an active failure so the
## truck can limp to a workshop; the part stays worn and capped at 35 %.
class RoadsideFix extends SimCommand:
	var truck_id: StringName
	var component: StringName

	func _init(p_truck: StringName, p_component: StringName) -> void:
		truck_id = p_truck
		component = p_component

	func command_name() -> StringName:
		return &"RoadsideFix"

	func apply(world: SimWorld) -> SimResult:
		var bad: SimResult = FleetCommands._fail_truck(world, truck_id)
		if bad != null:
			return bad
		if not RpgRules.has_flag(world.profile, "unlock_roadside_fix"):
			return SimResult.failure(&"ERR_DIY_LOCKED", {"skill": {"key": &"RPG_SKILL_ROADSIDE_RESCUE"}})
		var t: FleetTruck = world.fleet.truck(truck_id)
		if not t.condition.failures.has(component):
			return SimResult.failure(&"ERR_DIY_NO_FAILURE")
		t.condition.failures.erase(component)
		t.condition.condition[component] = minf(t.condition.get_c(component), 0.35)
		t.condition.history.append({"km": t.condition.odometer_km, "event": "roadside_fix", "component": String(component),
			"before": t.condition.get_c(component), "after": t.condition.get_c(component)})
		return SimResult.success([SimEvent.new(&"roadside_fixed", world.clock.game_seconds,
			{"truck": String(truck_id), "component": String(component), "minutes": 45})])


## Fits the spare wheel after a puncture (anyone can; Tyre Care and the
## Khalasi background make it faster). Tyre condition is unchanged.
class ChangeSpareWheel extends SimCommand:
	const BASE_MINUTES: int = 40

	var truck_id: StringName

	func _init(p_truck: StringName) -> void:
		truck_id = p_truck

	func command_name() -> StringName:
		return &"ChangeSpareWheel"

	func apply(world: SimWorld) -> SimResult:
		var bad: SimResult = FleetCommands._fail_truck(world, truck_id)
		if bad != null:
			return bad
		var t: FleetTruck = world.fleet.truck(truck_id)
		if not t.condition.failures.has(&"tyres"):
			return SimResult.failure(&"ERR_DIY_NO_FAILURE")
		t.condition.failures.erase(&"tyres")
		t.condition.history.append({"km": t.condition.odometer_km, "event": "spare_wheel", "component": "tyres",
			"before": t.condition.get_c(&"tyres"), "after": t.condition.get_c(&"tyres")})
		var minutes: int = int(roundf(float(BASE_MINUTES) * RpgRules.effect(world.profile, "puncture_time_mul")))
		return SimResult.success([SimEvent.new(&"spare_wheel_fitted", world.clock.game_seconds,
			{"truck": String(truck_id), "minutes": minutes})])


## The truck reached a town (open-world arrival or the autopilot): updates
## its location and awards first-visit exploration XP.
## Pays a missed instalment now (business-economy §11: a warning, then a
## way out before repossession). Clears the arrears and the missed count, so
## the bank's three-strikes clock starts again; the regular instalment is
## still billed at month end.
class PayArrears extends SimCommand:
	var loan_id: StringName

	func _init(p_loan: StringName) -> void:
		loan_id = p_loan

	func command_name() -> StringName:
		return &"PayArrears"

	func apply(world: SimWorld) -> SimResult:
		var l: TruckLoan = world.fleet.loans.get(loan_id)
		if l == null:
			return SimResult.failure(&"ERR_BIZ_UNKNOWN_LOAN")
		if l.arrears_paise <= 0:
			return SimResult.failure(&"ERR_FLEET_NO_ARREARS")
		var amount: int = mini(l.arrears_paise, l.outstanding_paise)
		var bad: SimResult = FleetCommands._need_funds(world, amount)
		if bad != null:
			return bad
		return SimResult.success(world.fleet.pay_arrears(world, l))


## Restructuring (business-economy §11 "refinance at worse terms"): a loan in
## arrears is rescheduled. The arrears stay in the balance (they were never
## paid off it), the term grows by restructure.tenure_add_months on top of
## the months left, the APR rises by restructure.apr_add_bp, the EMI is
## recomputed and the missed count is cleared. Always available for a loan in
## arrears, so the owner always has a way out that keeps the truck.
class RestructureLoan extends SimCommand:
	var loan_id: StringName

	func _init(p_loan: StringName) -> void:
		loan_id = p_loan

	func command_name() -> StringName:
		return &"RestructureLoan"

	func apply(world: SimWorld) -> SimResult:
		var l: TruckLoan = world.fleet.loans.get(loan_id)
		if l == null:
			return SimResult.failure(&"ERR_BIZ_UNKNOWN_LOAN")
		if l.missed <= 0:
			return SimResult.failure(&"ERR_FLEET_NO_ARREARS")
		var q: Dictionary = FleetCommands.restructure_quote(world, l)
		var old_emi: int = l.emi_paise
		l.apr_bp = int(q["apr_bp"])
		l.tenure_months = int(q["months"])
		l.emi_paise = int(q["emi"])
		l.start_day = world.clock.day()
		l.arrears_paise = 0
		l.missed = 0
		l.restructures += 1
		return SimResult.success([SimEvent.new(&"loan_restructured", world.clock.game_seconds,
			{"loan": String(l.id), "truck": String(l.truck_id), "kind": String(l.kind), "old_emi": old_emi, "emi": l.emi_paise,
			"months": l.tenure_months, "apr_bp": l.apr_bp})])


## New terms if `l` were restructured today: {apr_bp, months, emi}.
static func restructure_quote(world: SimWorld, l: TruckLoan) -> Dictionary:
	var r: Dictionary = BusinessData.shared().finance().get("restructure", {})
	var months_used: int = (world.clock.day() - l.start_day) / SimClock.DAYS_PER_MONTH
	var left: int = maxi(l.tenure_months - months_used, 1)
	var months: int = left + int(r.get("tenure_add_months", 6))
	var apr: int = l.apr_bp + int(r.get("apr_add_bp", 200))
	return {"apr_bp": apr, "months": months, "emi": FleetPricing.emi(l.outstanding_paise, apr, months)}


## Hands a truck in arrears to the bank, with the owner's explicit consent
## (business-economy §11: the original truck is never taken without it).
## The bank takes the truck in full settlement of its loan, as a
## repossession would.
class SurrenderTruck extends SimCommand:
	var truck_id: StringName

	func _init(p_truck: StringName) -> void:
		truck_id = p_truck

	func command_name() -> StringName:
		return &"SurrenderTruck"

	func apply(world: SimWorld) -> SimResult:
		var bad: SimResult = FleetCommands._fail_truck(world, truck_id)
		if bad != null:
			return bad
		var l: TruckLoan = world.fleet.loan_for(truck_id)
		if l == null or l.missed <= 0:
			return SimResult.failure(&"ERR_FLEET_NO_ARREARS")
		var t: FleetTruck = world.fleet.truck(truck_id)
		var plate: String = t.plate
		world.fleet.dispose(world, t, 0, true)
		return SimResult.success([SimEvent.new(&"truck_repossessed", world.clock.game_seconds,
			{"truck": String(truck_id), "plate": plate, "surrendered": true})])


class ArriveAt extends SimCommand:
	var truck_id: StringName
	var place: StringName

	func _init(p_truck: StringName, p_place: StringName) -> void:
		truck_id = p_truck
		place = p_place

	func command_name() -> StringName:
		return &"ArriveAt"

	func apply(world: SimWorld) -> SimResult:
		var bad: SimResult = FleetCommands._fail_truck(world, truck_id)
		if bad != null:
			return bad
		if not WorldData.shared().places.has(place):
			return SimResult.failure(&"ERR_CON_UNKNOWN_PLACE")
		var t: FleetTruck = world.fleet.truck(truck_id)
		if t.location == place:
			return SimResult.success([])
		t.location = place
		var ev: Array[SimEvent] = [SimEvent.new(&"truck_arrived", world.clock.game_seconds, {"truck": String(truck_id), "place": String(place)})]
		ev.append_array(RpgRules.visit(world, place))
		return SimResult.success(ev)
