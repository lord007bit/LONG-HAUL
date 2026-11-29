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
		for dealer: StringName in FleetState.DEALERS:
			world.fleet.refresh_listings(world, cat, dealer)
		return SimResult.success(events)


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
		var price: int = FleetPricing.new_price_paise(cat, model)
		var prob: Dictionary = world.fleet.purchase_problem(world, cat, price, false, down_paise, tenure_months)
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
		return SimResult.success(world.fleet.acquire(world, cat, t, price, false, down_paise, tenure_months))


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
		var prob: Dictionary = world.fleet.purchase_problem(world, cat, price, true, down_paise, tenure_months)
		if not prob.is_empty():
			return SimResult.failure(prob["key"], prob["args"])
		var t: FleetTruck = FleetState.truck_from_listing(item, world.rng.stream(&"dealer"))
		items.remove_at(idx)
		return SimResult.success(world.fleet.acquire(world, cat, t, price, true, down_paise, tenure_months))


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
		var cat: TruckCatalog = FleetCommands._cat()
		var t: FleetTruck = world.fleet.truck(truck_id)
		var proceeds: int = FleetPricing.trade_in_price(cat, t.market_value(cat, FleetPricing.year_at_day(world.clock.day())))
		var l: TruckLoan = world.fleet.loan_for(truck_id)
		var owed: int = l.payoff_paise() if l != null else 0
		if proceeds + world.ledger.balance(&"cash") < owed:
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
		if rng.next_float() < float(shop["misdiagnosis"]):
			var c2: StringName = VehicleCondition.COMPONENTS[rng.pick_index(VehicleCondition.COMPONENTS.size())]
			phantom = String(c2)
			reported[phantom] = snappedf(clampf(t.condition.get_c(c2) - 0.4, 0.05, 1.0), 0.01)
		var fails: Array[String] = []
		for f: StringName in t.condition.failures:
			fails.append(String(f))
		t.last_inspection = {"tier": tier, "day": world.clock.day(), "reported": reported, "failures": fails, "phantom": phantom}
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
		bad = FleetCommands._need_cash(world, cost)
		if bad != null:
			return bad
		var shop: Dictionary = cat.workshop_tier(tier)
		var m: Dictionary = cat.maintenance()
		var amount: float = float(m["replace_restore"]) if replace else float(m["repair_restore"])
		var misdiagnosed: bool = world.rng.stream(&"workshop").next_float() < float(shop["misdiagnosis"])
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
		var cost: int = FleetPricing.full_service_quote(cat, tier)
		bad = FleetCommands._need_cash(world, cost)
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


## Writes wear from driving back into the sim. The physics only ever wears a
## truck: odometer cannot go back and no component can improve (a repair is
## a workshop command), so a stale or tampered snapshot is refused.
class RecordTruckUse extends SimCommand:
	var truck_id: StringName
	var condition_data: Dictionary

	func _init(p_truck: StringName, p_condition: Dictionary) -> void:
		truck_id = p_truck
		condition_data = p_condition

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
		var km: float = c.odometer_km - t.condition.odometer_km
		c.wear_mul = t.condition.wear_mul.duplicate()
		c.cooling_mul = t.condition.cooling_mul
		c.history = t.condition.history.duplicate(true)
		t.condition = c
		return SimResult.success([SimEvent.new(&"truck_used", world.clock.game_seconds, {"truck": String(truck_id), "km": km})])
