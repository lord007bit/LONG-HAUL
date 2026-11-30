class_name FleetState
extends RefCounted
## The player's fleet (architecture §6 "Fleet"; Stage 3 scope: owned trucks,
## truck finance, dealer listings). Pure Sim: every change goes through
## FleetCommands and the double-entry Ledger, every random draw through a
## named SimRng stream, so the same seed + commands + ticks give the same
## state_hash().
##
## Invariants (tested): ledger "vehicles" == Σ book_value_paise;
## ledger "loans" == Σ outstanding_paise.

## Dealers with a showroom in Stage 3 (one per region opens in Stage 5).
const DEALERS: Array[StringName] = [&"dharashiv"]
const DEALER_NAME_KEYS: Dictionary = {&"dharashiv": &"MAP_CITY_DHARASHIV"}
const PLATE_PREFIX: String = "MH 25"            # Dharashiv (Osmanabad) RTO
const PLATE_LETTERS: String = "ABCDEFGHJKLMNPRSTUVWXYZ"
## Used-truck condition at generation (cal): 0.95 − 0.025 × age − U(0, 0.15).
const USED_COND_BASE: float = 0.95
const USED_COND_PER_YEAR: float = 0.025

var trucks: Dictionary = {}          # StringName id -> FleetTruck (insertion order = purchase order)
var loans: Dictionary = {}           # StringName id -> TruckLoan
var active_truck: StringName = &""
var listings: Dictionary = {}        # StringName dealer -> Array[Dictionary]
var listings_day: Dictionary = {}    # StringName dealer -> int day generated
## The career's first truck (business-economy §11: the emotional anchor).
## The bank never repossesses it without the owner's explicit consent.
var original_truck: StringName = &""


func truck(id: StringName) -> FleetTruck:
	return trucks.get(id, null)


func truck_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for k: StringName in trucks.keys():
		out.append(k)
	return out


func active() -> FleetTruck:
	return truck(active_truck)


## Trucks the bank will not take without the owner's consent: the original
## truck, and whichever truck is the last one left (losing it would leave
## the owner-driver with no way to earn).
func is_protected(truck_id: StringName) -> bool:
	return truck_id != &"" and trucks.has(truck_id) and (truck_id == original_truck or trucks.size() == 1)


## True while a protected truck's loan is past the repossession limit: the
## bank is waiting for the owner to pay, restructure or hand the truck over.
func repossession_held(l: TruckLoan) -> bool:
	return l != null and l.kind == &"truck" and l.missed >= int(TruckCatalog.shared().finance()["repossess_after_missed"]) \
		and is_protected(l.truck_id)


func loan_for(truck_id: StringName) -> TruckLoan:
	var t: FleetTruck = truck(truck_id)
	if t == null or t.loan_id == &"":
		return null
	return loans.get(t.loan_id, null)


func total_book_value() -> int:
	var s: int = 0
	for t: FleetTruck in trucks.values():
		s += t.book_value_paise
	return s


func total_outstanding() -> int:
	var s: int = 0
	for l: TruckLoan in loans.values():
		s += l.outstanding_paise
	return s


func dealer_listings(dealer: StringName) -> Array:
	return listings.get(dealer, [])


# --- ledger helper ------------------------------------------------------------

static func post(world: SimWorld, dr: StringName, cr: StringName, amount: int, cause: StringName,
		memo: StringName, truck_id: StringName = &"") -> bool:
	if amount <= 0:
		return true
	var dims: Dictionary = {"truck": truck_id} if truck_id != &"" else {}
	return world.ledger.post(dr, cr, amount, cause, world.clock.game_seconds, memo, dims).ok


# --- acquisition / disposal ----------------------------------------------------

## Validates a purchase. Returns {} when OK, else {"key", "args"}.
func purchase_problem(world: SimWorld, cat: TruckCatalog, price: int, used: bool, down: int, tenure: int, fee_mul: float = 1.0) -> Dictionary:
	if tenure == 0:
		if world.ledger.balance(&"cash") < price:
			return {"key": &"ERR_LEDGER_INSUFFICIENT_FUNDS", "args": {"amount": {"money": price}}}
		return {}
	var tenure_ok: bool = false
	for m: Variant in cat.finance()["tenures_months"]:
		tenure_ok = tenure_ok or int(m) == tenure
	if not tenure_ok:
		return {"key": &"ERR_FLEET_BAD_TENURE", "args": {"months": tenure}}
	var min_down: int = FleetPricing.min_down_paise(cat, price, used)
	if down < min_down or down > price:
		return {"key": &"ERR_FLEET_DOWN_PAYMENT", "args": {"amount": {"money": min_down}}}
	var fee: int = int(float(FleetPricing.processing_fee(cat, price - down)) * fee_mul)
	if world.ledger.balance(&"cash") < down + fee:
		return {"key": &"ERR_LEDGER_INSUFFICIENT_FUNDS", "args": {"amount": {"money": down + fee}}}
	return {}


## Adds a truck to the fleet with its postings (purchase from cash and/or a
## loan + processing fee). Call purchase_problem() first.
## `apr_add_bp` / `fee_mul` carry skill and background loan terms (Business
## Negotiation, Financial Planning, Commerce graduate); the career starter
## loan is fixed and passes the defaults.
func acquire(world: SimWorld, cat: TruckCatalog, t: FleetTruck, price: int, used: bool, down: int, tenure: int,
		apr_add_bp: int = 0, fee_mul: float = 1.0) -> Array[SimEvent]:
	t.id = world.ids.allocate(&"veh")
	t.plate = _plate(world.rng.stream(&"plates"))
	t.purchase_price_paise = price
	t.book_value_paise = price
	t.purchased_day = world.clock.day()
	if t.fuel_l < 0.0:
		var sp: TruckSpec = t.build_spec(cat)
		t.fuel_l = sp.fuel_tank_l if sp != null else 0.0
	trucks[t.id] = t
	if active_truck == &"":
		active_truck = t.id
	var events: Array[SimEvent] = []
	if tenure == 0:
		post(world, &"vehicles", &"cash", price, t.id, &"FIN_MEMO_TRUCK_PURCHASE", t.id)
	else:
		var principal: int = price - down
		post(world, &"vehicles", &"cash", down, t.id, &"FIN_MEMO_TRUCK_PURCHASE", t.id)
		post(world, &"vehicles", &"loans", principal, t.id, &"FIN_MEMO_TRUCK_LOAN_DRAWN", t.id)
		post(world, &"interest", &"cash", int(float(FleetPricing.processing_fee(cat, principal)) * fee_mul), t.id, &"FIN_MEMO_LOAN_PROCESSING_FEE", t.id)
		var l: TruckLoan = TruckLoan.new()
		l.id = world.ids.allocate(&"loan")
		l.truck_id = t.id
		l.principal_paise = principal
		l.outstanding_paise = principal
		l.apr_bp = maxi(FleetPricing.apr_bp(cat, used) + apr_add_bp, 0)
		l.tenure_months = tenure
		l.emi_paise = FleetPricing.emi(principal, l.apr_bp, tenure)
		l.start_day = world.clock.day()
		loans[l.id] = l
		t.loan_id = l.id
	events.append(SimEvent.new(&"truck_acquired", world.clock.game_seconds,
		{"truck": String(t.id), "model": String(t.model), "price": price, "financed": tenure > 0}))
	return events


## Removes a truck. `proceeds` is cash received (0 for repossession, where the
## lender takes the truck in full settlement of the loan).
func dispose(world: SimWorld, t: FleetTruck, proceeds: int, repossessed: bool) -> void:
	var book: int = t.book_value_paise
	var l: TruckLoan = loans.get(t.loan_id, null)
	if l != null:
		_post_accrued_interest(world, l)
	if repossessed:
		var owed: int = l.outstanding_paise if l != null else 0
		var settled: int = mini(owed, book)
		post(world, &"loans", &"vehicles", settled, t.id, &"FIN_MEMO_REPOSSESSION", t.id)
		if owed > book:
			post(world, &"loans", &"asset_disposal", owed - book, t.id, &"FIN_MEMO_DISPOSAL_GAIN", t.id)
		elif book > owed:
			post(world, &"asset_disposal", &"vehicles", book - owed, t.id, &"FIN_MEMO_DISPOSAL_LOSS", t.id)
	else:
		var sale: int = mini(proceeds, book)
		post(world, &"cash", &"vehicles", sale, t.id, &"FIN_MEMO_TRUCK_SALE", t.id)
		if proceeds > book:
			post(world, &"cash", &"asset_disposal", proceeds - book, t.id, &"FIN_MEMO_DISPOSAL_GAIN", t.id)
		elif book > proceeds:
			post(world, &"asset_disposal", &"vehicles", book - proceeds, t.id, &"FIN_MEMO_DISPOSAL_LOSS", t.id)
		if l != null:
			post(world, &"loans", &"cash", l.outstanding_paise, t.id, &"FIN_MEMO_LOAN_PAYOFF", t.id)
	if l != null:
		loans.erase(l.id)
	FleetSim.abort_for_truck(world, t.id)
	trucks.erase(t.id)
	if active_truck == t.id:
		active_truck = trucks.keys()[0] if not trucks.is_empty() else &""


func _plate(rng: SimRng) -> String:
	var a: String = PLATE_LETTERS[rng.pick_index(PLATE_LETTERS.length())]
	var b: String = PLATE_LETTERS[rng.pick_index(PLATE_LETTERS.length())]
	return "%s %s%s %04d" % [PLATE_PREFIX, a, b, rng.next_int(1, 9999)]


# --- daily processing -----------------------------------------------------------

## One game day: loan accrual, monthly billing, depreciation, listings.
func daily(world: SimWorld, cat: TruckCatalog, day: int) -> Array[SimEvent]:
	var events: Array[SimEvent] = []
	var month_end: bool = day % SimClock.DAYS_PER_MONTH == 0
	var f: Dictionary = cat.finance()
	var dep_bp: int = int(roundf(float(f["depreciation_per_year"]) * 10000.0))
	for t: FleetTruck in trucks.values():
		# Book value never drops below depreciation_floor × the price paid.
		var floor_v: int = int(float(t.purchase_price_paise) * float(f["depreciation_floor"]))
		var num: int = t.book_value_paise * dep_bp + t._dep_carry
		var den: int = 10000 * FleetPricing.DAYS_PER_YEAR
		var d: int = mini(num / den, maxi(t.book_value_paise - t._dep_pending - floor_v, 0))
		t._dep_carry = num % den
		t._dep_pending += d
		if month_end and t._dep_pending > 0:
			post(world, &"depreciation", &"vehicles", t._dep_pending, t.id, &"FIN_MEMO_DEPRECIATION", t.id)
			t.book_value_paise -= t._dep_pending
			t._dep_pending = 0
	var ids: Array = loans.keys()
	SimSort.by_text(ids)   # StringName sort() is pointer order
	for lid: StringName in ids:
		var l: TruckLoan = loans[lid]
		l.accrue_day()
		if month_end:
			events.append_array(_bill(world, cat, l))
	for dealer: StringName in DEALERS:
		if day - int(listings_day.get(dealer, -100000)) >= int(f["listing_refresh_days"]):
			refresh_listings(world, cat, dealer)
	return events


func _post_accrued_interest(world: SimWorld, l: TruckLoan) -> void:
	if l.accrued_interest_paise > 0:
		world.ledger.post(&"interest", &"loans", l.accrued_interest_paise, l.id if l.truck_id == &"" else l.truck_id, world.clock.game_seconds,
			&"FIN_MEMO_LOAN_INTEREST", l.dims())
		l.outstanding_paise += l.accrued_interest_paise
		l.interest_paid_paise += l.accrued_interest_paise
		l.accrued_interest_paise = 0


func _bill(world: SimWorld, cat: TruckCatalog, l: TruckLoan) -> Array[SimEvent]:
	var events: Array[SimEvent] = []
	var now: int = world.clock.game_seconds
	var bill: int = l.bill_amount()
	_post_accrued_interest(world, l)
	l.accrued_instalment_paise = 0
	if bill <= 0:
		return events
	# The EMI is auto-debited: cash first, then the cash-credit line's headroom.
	if world.credit.available(world) >= bill:
		world.ledger.post(&"loans", &"cash", bill, l.id if l.truck_id == &"" else l.truck_id, world.clock.game_seconds,
			&"FIN_MEMO_EMI_PAYMENT", l.dims())
		l.outstanding_paise -= bill
		l.paid_paise += bill
		l.arrears_paise = 0
		l.missed = 0
		events.append(SimEvent.new(&"emi_paid", now, {"truck": String(l.truck_id), "amount": bill}))
		if l.outstanding_paise <= 0:
			var t: FleetTruck = truck(l.truck_id)
			if t != null:
				t.loan_id = &""
			loans.erase(l.id)
			events.append(SimEvent.new(&"loan_closed", now, {"truck": String(l.truck_id)}))
		return events
	l.missed += 1
	l.arrears_paise = bill
	var penalty: int = int(cat.finance()["missed_emi_penalty_inr"]) * 100
	# Business loans have no truck: the loan itself is the cause.
	post(world, &"fines", &"loans", penalty, l.id if l.truck_id == &"" else l.truck_id, &"FIN_MEMO_EMI_PENALTY", l.truck_id)
	l.outstanding_paise += penalty
	var limit: int = int(cat.finance()["repossess_after_missed"])
	events.append(SimEvent.new(&"emi_missed", now, {"truck": String(l.truck_id), "count": l.missed, "limit": limit, "amount": bill,
		"kind": String(l.kind)}))
	if l.missed < limit:
		return events
	if l.kind == &"depot":
		# The bank seizes the mortgaged depot.
		events.append_array(DepotRules.seize(world, l))
		return events
	if l.kind != &"truck" or is_protected(l.truck_id):
		# No pledged asset the bank may take (a working-capital loan) or a
		# protected truck (business-economy §11): other trucks are sold first
		# to clear the arrears; a protected truck then waits for the owner's
		# decision (pay, restructure, or hand it over) instead of being taken.
		events.append_array(BankRecovery.raise(world, l.arrears_paise, l.truck_id))
		if world.credit.available(world) >= l.arrears_paise:
			events.append_array(pay_arrears(world, l))
		elif l.kind == &"truck":
			var tp: FleetTruck = truck(l.truck_id)
			events.append(SimEvent.new(&"repossession_held", now, {"truck": String(l.truck_id), "plate": tp.plate if tp != null else "",
				"loan": String(l.id), "amount": l.arrears_paise}))
		return events
	var t2: FleetTruck = truck(l.truck_id)
	if t2 != null:
		dispose(world, t2, 0, true)
		events.append(SimEvent.new(&"truck_repossessed", now, {"truck": String(t2.id), "plate": t2.plate}))
	return events


## Pays a loan's arrears (cash first, then the credit line's headroom; the
## caller checks the funds). Clears the missed count, so the bank's
## three-strikes clock starts again.
func pay_arrears(world: SimWorld, l: TruckLoan) -> Array[SimEvent]:
	var events: Array[SimEvent] = []
	var amount: int = mini(l.arrears_paise, l.outstanding_paise)
	if amount > 0:
		world.ledger.post(&"loans", &"cash", amount, l.id if l.truck_id == &"" else l.truck_id, world.clock.game_seconds,
			&"FIN_MEMO_EMI_PAYMENT", l.dims())
	l.outstanding_paise -= amount
	l.paid_paise += amount
	l.arrears_paise = 0
	l.missed = 0
	events.append(SimEvent.new(&"arrears_paid", world.clock.game_seconds,
		{"truck": String(l.truck_id), "loan": String(l.id), "amount": amount, "kind": String(l.kind)}))
	if l.outstanding_paise <= 0:
		var t: FleetTruck = truck(l.truck_id)
		if t != null:
			t.loan_id = &""
		loans.erase(l.id)
		events.append(SimEvent.new(&"loan_closed", world.clock.game_seconds, {"truck": String(l.truck_id)}))
	return events


# --- dealer listings ----------------------------------------------------------

## Seeded used-truck stock for a dealer (finance.used_listings_per_dealer).
func refresh_listings(world: SimWorld, cat: TruckCatalog, dealer: StringName) -> void:
	var rng: SimRng = world.rng.stream(&"dealer")
	var f: Dictionary = cat.finance()
	var year: int = FleetPricing.year_at_day(world.clock.day())
	var ages: Array = f["used_age_years"]
	var kmy: Array = f["km_per_year"]
	var out: Array[Dictionary] = []
	for kept: Variant in listings.get(dealer, []):
		if (kept as Dictionary).has("story"):
			out.append(kept as Dictionary)
	var models: Array[StringName] = cat.ids()
	for i: int in int(f["used_listings_per_dealer"]):
		var model: StringName = models[rng.pick_index(models.size())]
		var d: Dictionary = cat.truck_data(model)
		var age: int = rng.next_int(int(ages[0]), int(ages[1]))
		age = mini(age, year - int(d.get("year_intro", 2000)))
		if age < 1:
			age = 1
		var km: float = float(age) * float(rng.next_int(int(kmy[0]), int(kmy[1])))
		var cond: float = clampf(USED_COND_BASE - USED_COND_PER_YEAR * float(age) - 0.15 * rng.next_float(), 0.35, 0.95)
		var value: int = FleetPricing.market_value(cat, model, year - age, km, cond, year)
		var bodies: Array = d.get("bodies", [])
		var body: String = String(d.get("body", "")) if bodies.is_empty() or rng.next_float() < 0.6 else String(bodies[rng.pick_index(bodies.size())])
		var paints: Array = cat.cosmetics()["paints"]
		out.append({"listing": i, "model": String(model), "year": year - age, "odometer_km": snappedf(km, 1.0),
			"condition": snappedf(cond, 0.001), "body": body, "paint": String((paints[rng.pick_index(paints.size())] as Dictionary)["id"]),
			"value": value, "price": FleetPricing.dealer_price_used(cat, value)})
	listings[dealer] = out
	listings_day[dealer] = world.clock.day()


## Story listings (a truck the campaign sets aside for the player at a fixed
## price) use listing numbers from here up, so they never clash with the
## dealer's weekly stock, which keeps them through refreshes.
const STORY_LISTING_BASE: int = 100


## Adds a story listing once (by id). `d`: {dealer, model, age_years,
## odometer_km, condition, price_inr[, body]}. False if already offered or sold.
func add_story_listing(world: SimWorld, cat: TruckCatalog, id: String, d: Dictionary) -> bool:
	var dealer: StringName = StringName(d["dealer"])
	if not listings.has(dealer):
		refresh_listings(world, cat, dealer)
	var items: Array = listings[dealer]
	var top: int = STORY_LISTING_BASE - 1
	for it: Variant in items:
		if String((it as Dictionary).get("story", "")) == id:
			return false
		top = maxi(top, int((it as Dictionary)["listing"]))
	var model: StringName = StringName(d["model"])
	var td: Dictionary = cat.truck_data(model)
	var price: int = int(d["price_inr"]) * 100
	items.append({"listing": top + 1, "model": String(model), "year": FleetPricing.year_at_day(world.clock.day()) - int(d["age_years"]),
		"odometer_km": float(d["odometer_km"]), "condition": float(d["condition"]), "body": String(d.get("body", td.get("body", ""))),
		"paint": String((cat.cosmetics()["paints"] as Array)[0]["id"]), "value": price, "price": price, "story": id})
	return true


## A used truck built from a listing (condition spread across components).
static func truck_from_listing(item: Dictionary, rng: SimRng) -> FleetTruck:
	var t: FleetTruck = FleetTruck.new()
	t.model = StringName(item["model"])
	t.model_year = int(item["year"])
	t.body_id = StringName(item.get("body", ""))
	t.paint = StringName(item.get("paint", "sahyadri_orange"))
	t.condition = VehicleCondition.new(float(item["condition"]))
	for c: StringName in VehicleCondition.COMPONENTS:
		t.condition.condition[c] = clampf(float(item["condition"]) + (rng.next_float() - 0.5) * 0.2, 0.2, 1.0)
	t.condition.odometer_km = float(item["odometer_km"])
	return t


# --- save -----------------------------------------------------------------------

func serialize() -> Dictionary:
	var ts: Array[Dictionary] = []
	for t: FleetTruck in trucks.values():
		ts.append(t.serialize())
	var ls: Array[Dictionary] = []
	for l: TruckLoan in loans.values():
		ls.append(l.serialize())
	var lst: Dictionary = {}
	for k: StringName in listings.keys():
		lst[String(k)] = (listings[k] as Array).duplicate(true)
	var lday: Dictionary = {}
	for k: StringName in listings_day.keys():
		lday[String(k)] = int(listings_day[k])
	return {"trucks": ts, "loans": ls, "active": String(active_truck), "listings": lst, "listings_day": lday,
		"original": String(original_truck)}


static func deserialize(d: Dictionary) -> FleetState:
	var f: FleetState = FleetState.new()
	for td: Variant in d.get("trucks", []):
		var t: FleetTruck = FleetTruck.deserialize(td as Dictionary)
		f.trucks[t.id] = t
	for ld: Variant in d.get("loans", []):
		var l: TruckLoan = TruckLoan.deserialize(ld as Dictionary)
		f.loans[l.id] = l
	f.active_truck = StringName(d.get("active", ""))
	f.original_truck = StringName(d.get("original", ""))
	var lst: Dictionary = d.get("listings", {})
	for k: String in lst:
		var arr: Array[Dictionary] = []
		for item: Variant in lst[k]:
			arr.append(item as Dictionary)
		f.listings[StringName(k)] = arr
	var lday: Dictionary = d.get("listings_day", {})
	for k: String in lday:
		f.listings_day[StringName(k)] = int(lday[k])
	return f
