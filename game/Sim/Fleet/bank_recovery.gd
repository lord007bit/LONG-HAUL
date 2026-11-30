class_name BankRecovery
extends RefCounted
## Bank recovery (business-economy §11 "Failure and recovery"): when an
## instalment cannot be collected and the bank may not (or cannot) take the
## loan's own collateral, it liquidates *other* assets first: trucks are
## sold at a forced-sale price (finance.forced_sale_share of the dealer's
## trade-in price), each sale clearing that truck's own loan, until the
## amount is raised.
##
## Never sold: protected trucks (the original truck and the last truck, see
## FleetState.is_protected), the truck the owner is driving, the `keep`
## truck, and trucks whose sale would not cover their own loan.

static func forced_sale_price(world: SimWorld, t: FleetTruck) -> int:
	var cat: TruckCatalog = TruckCatalog.shared()
	var share: float = float(BusinessData.shared().finance().get("forced_sale_share", 0.85))
	var trade: int = FleetPricing.trade_in_price(cat, t.market_value(cat, FleetPricing.year_at_day(world.clock.day())))
	return int(float(trade) * share / 100.0) * 100


## Trucks the bank may sell, best equity first: [{truck, price, owed}].
static func candidates(world: SimWorld, keep: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: StringName in world.fleet.truck_ids():
		if id == keep or id == world.fleet.active_truck or id == world.fleet.original_truck:
			continue
		var t: FleetTruck = world.fleet.truck(id)
		var l: TruckLoan = world.fleet.loan_for(id)
		var owed: int = l.payoff_paise() if l != null else 0
		var price: int = forced_sale_price(world, t)
		if price > owed:
			out.append({"truck": id, "price": price, "owed": owed})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ea: int = int(a["price"]) - int(a["owed"])
		var eb: int = int(b["price"]) - int(b["owed"])
		if ea != eb:
			return ea > eb
		return String(a["truck"]) < String(b["truck"]))
	return out


## Sells trucks until `need` paise of cash is raised (net of their loans).
## Stops before the last truck. Returns the bank-sale events.
static func raise(world: SimWorld, need: int, keep: StringName) -> Array[SimEvent]:
	var events: Array[SimEvent] = []
	if need <= 0:
		return events
	var raised: int = 0
	for c: Dictionary in candidates(world, keep):
		if raised >= need or world.fleet.trucks.size() <= 1:
			break
		var t: FleetTruck = world.fleet.truck(StringName(c["truck"]))
		if t == null or world.fleet.is_protected(t.id):
			continue
		var price: int = int(c["price"])
		var owed: int = int(c["owed"])
		var plate: String = t.plate
		world.fleet.dispose(world, t, price, false)
		raised += price - owed
		events.append(SimEvent.new(&"truck_sold_by_bank", world.clock.game_seconds,
			{"truck": String(c["truck"]), "plate": plate, "proceeds": price, "loan_cleared": owed}))
	return events
