extends GutTest
## Stage 6 follow-up: the bank's cash-credit (overdraft) line and bank
## recovery (business-economy §3, §11).
##  * Roadside and accident repairs (and every other cost the owner cannot
##    stop mid-trip) never leave cash below zero: the line pays them and
##    income sweeps it back.
##  * Essentials may use the unused limit; discretionary spending needs cash.
##  * Interest, the over-limit clock and conversion into a term loan.
##  * The original truck is never repossessed without consent: other trucks
##    are sold first, then the bank holds; restructuring keeps the truck.
## Every test checks the ledger invariants.

const SEED: int = 20261130


func _world() -> SimWorld:
	var w: SimWorld = SimWorld.new(SEED, 6 * SimClock.SECONDS_PER_HOUR)
	assert_true(w.execute(FleetCommands.SetupStarterCareer.new()).ok)
	return w


func _invariants(w: SimWorld, label: String = "") -> void:
	assert_eq(w.ledger.trial_balance_difference(), 0, "%s trial balance" % label)
	assert_eq(w.ledger.reconcile().size(), 0, "%s reconcile" % label)
	assert_eq(w.ledger.balance(&"vehicles"), w.fleet.total_book_value(), "%s vehicles == Σ book value" % label)
	assert_eq(w.ledger.balance(&"loans"), w.fleet.total_outstanding(), "%s loans == Σ outstanding" % label)
	assert_true(w.ledger.balance(&"cash") >= 0, "%s cash is never negative" % label)
	assert_true(CreditLine.drawn(w) >= 0, "%s overdraft is never negative" % label)


func _days(w: SimWorld, n: int) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	for i: int in n:
		out.append_array(w.tick(SimClock.SECONDS_PER_DAY))
	return out


func _types(events: Array[SimEvent]) -> Array[StringName]:
	var t: Array[StringName] = []
	for e: SimEvent in events:
		t.append(e.type)
	return t


## Spends all cash, then posts an unavoidable cost of `extra` on the road.
func _spend(w: SimWorld, extra: int) -> void:
	var cash: int = w.ledger.balance(&"cash")
	if cash > 0:
		assert_true(w.execute(LedgerCommands.RecordExpense.new(&"food_rest", cash, &"test_drain")).ok)
	if extra > 0:
		assert_true(w.ledger.post(&"maintenance", &"cash", extra, &"test_drain", w.clock.game_seconds).ok)
	w.credit.settle(w)


func _truck_misses(events: Array[SimEvent]) -> int:
	var n: int = 0
	for e: SimEvent in events:
		if e.type == &"emi_missed" and String(e.payload.get("kind", "truck")) == "truck":
			n += 1
	return n


# --- the line ---------------------------------------------------------------------

func test_new_career_has_the_base_limit_and_nothing_drawn() -> void:
	var w: SimWorld = _world()
	var s: Dictionary = CreditLine.spec()
	assert_eq(w.credit.limit_paise, int(s["base_limit_inr"]) * 100)
	assert_eq(CreditLine.drawn(w), 0)
	assert_eq(w.credit.available(w), w.ledger.balance(&"cash") + w.credit.limit_paise)
	assert_true(w.ledger.has_account(&"overdraft"))
	assert_eq(w.ledger.account_type(&"overdraft"), Ledger.AccountType.LIABILITY)


func test_a_shortfall_is_drawn_and_income_sweeps_it_back() -> void:
	var w: SimWorld = _world()
	_spend(w, 0)
	var out: Array[SimEvent] = []
	# A repair bill with no cash in hand (through the tick, as the fleet posts).
	w.ledger.post(&"maintenance", &"cash", 1_200_000, &"test_repair", w.clock.game_seconds)
	out.append_array(w.tick(SimClock.SECONDS_PER_HOUR))
	assert_eq(w.ledger.balance(&"cash"), 0, "cash stays at zero")
	assert_eq(CreditLine.drawn(w), 1_200_000, "the bill is on the line")
	assert_true(_types(out).has(&"overdraft_drawn"))
	assert_eq(BusinessViews.balance_sheet(w)["overdraft"], 1_200_000, "the balance sheet shows the overdraft")
	# Income repays the line before it shows as cash.
	w.ledger.post(&"cash", &"freight_income", 2_000_000, &"test_income", w.clock.game_seconds, &"FIN_MEMO_FREIGHT_PAYMENT")
	out = w.tick(SimClock.SECONDS_PER_HOUR)
	assert_eq(CreditLine.drawn(w), 0)
	assert_eq(w.ledger.balance(&"cash"), 800_000)
	assert_true(_types(out).has(&"overdraft_cleared"))
	_invariants(w, "after the sweep")


func test_fleet_roadside_repairs_with_no_cash_use_the_line() -> void:
	var w: SimWorld = FleetFixture.company(4242, 0)
	var t: FleetTruck = FleetFixture.add_truck(w, &"lp1109", &"dharashiv")
	for c: StringName in t.condition.condition.keys():
		t.condition.condition[c] = 0.04
		t.condition.km_since_service[c] = 5.0e6    # long overdue: breakdowns are near certain
	var d: Driver = FleetFixture.add_driver(w, t, 4)
	FleetFixture.start(w, t, d, FleetFixture.contract(w, &"dharashiv", &"nagpur", 6000, 200.0))
	_spend(w, 0)
	var types: Array[StringName] = []
	var lowest: int = 0
	for h: int in 30:
		types.append_array(_types(w.tick(SimClock.SECONDS_PER_HOUR)))
		lowest = mini(lowest, w.ledger.balance(&"cash"))
	assert_true(types.has(&"fleet_breakdown") or types.has(&"fleet_puncture"), "the worn truck broke down on the road")
	assert_gt(w.ledger.balance(&"maintenance"), 0, "the roadside repair was paid")
	assert_eq(lowest, 0, "cash never went below zero")
	assert_gt(CreditLine.drawn(w), 0, "the line paid for it")
	assert_eq(w.ledger.trial_balance_difference(), 0)
	assert_eq(w.ledger.reconcile().size(), 0)


func test_limit_grows_with_turnover_and_is_capped() -> void:
	var w: SimWorld = _world()
	var s: Dictionary = CreditLine.spec()
	# ₹10 lakh of income in 30 days -> 20 % of ₹1.22 crore a year ≈ ₹24 lakh.
	w.ledger.post(&"cash", &"freight_income", 100_000_000, &"test_income", w.clock.game_seconds, &"FIN_MEMO_FREIGHT_PAYMENT")
	_days(w, 1)
	var expect: int = int(100_000_000.0 * 365.0 / 30.0 * float(s["turnover_share"]))
	assert_almost_eq(float(w.credit.limit_paise), float(expect), float(int(s["step_inr"]) * 100))
	w.ledger.post(&"cash", &"freight_income", 2_000_000_000, &"test_income", w.clock.game_seconds, &"FIN_MEMO_FREIGHT_PAYMENT")
	_days(w, 1)
	assert_eq(w.credit.limit_paise, int(s["max_limit_inr"]) * 100, "capped")


func test_interest_accrues_daily_with_a_penal_rate_over_the_limit() -> void:
	var w: SimWorld = _world()
	var s: Dictionary = CreditLine.spec()
	var lim: int = w.credit.limit_paise
	_spend(w, lim)
	var i0: int = w.ledger.balance(&"interest")
	_days(w, 5)
	var within: int = w.ledger.balance(&"interest") - i0
	var expect: float = float(lim) * float(s["apr_bp"]) / 10000.0 * 5.0 / 365.0
	assert_almost_eq(float(within), expect, expect * 0.05 + 100.0, "five days of interest at the line rate")
	# A second world twice over the limit pays more than the line rate.
	var w2: SimWorld = _world()
	_spend(w2, lim * 2)
	var j0: int = w2.ledger.balance(&"interest")
	_days(w2, 3)
	var over: int = w2.ledger.balance(&"interest") - j0
	var flat: float = float(lim * 2) * float(s["apr_bp"]) / 10000.0 * 3.0 / 365.0
	assert_gt(float(over), flat, "the part over the limit pays the penal rate")
	_invariants(w, "interest")


func test_over_the_limit_too_long_becomes_a_term_loan() -> void:
	var w: SimWorld = _world()
	var s: Dictionary = CreditLine.spec()
	var lim: int = w.credit.limit_paise
	_spend(w, lim + 3_000_000)
	var loans_before: int = w.fleet.loans.size()
	var events: Array[SimEvent] = _days(w, int(s["grace_days"]))
	var types: Array[StringName] = _types(events)
	assert_true(types.has(&"overdraft_over_limit"), "the bank warns while over the limit")
	assert_true(types.has(&"overdraft_converted"), "after the grace days the excess becomes a term loan")
	assert_eq(w.fleet.loans.size(), loans_before + 1)
	assert_true(CreditLine.drawn(w) <= w.credit.limit_paise, "back within the limit")
	var conv: TruckLoan = null
	for l: TruckLoan in w.fleet.loans.values():
		if l.kind == &"working_capital":
			conv = l
	assert_not_null(conv)
	assert_gt(conv.principal_paise, 3_000_000, "the excess plus its penal interest")
	assert_eq(conv.tenure_months, int(s["term_months"]))
	assert_eq(conv.apr_bp, int(s["apr_bp"]) + int(s["conversion_add_bp"]))
	assert_eq(w.fleet.trucks.size(), 1, "no asset was touched")
	_invariants(w, "after conversion")


# --- essentials vs discretionary ----------------------------------------------------

func test_essentials_may_use_the_line_but_purchases_need_cash() -> void:
	var w: SimWorld = _world()
	var t: FleetTruck = w.fleet.active()
	t.fuel_l = 10.0
	_spend(w, 0)
	assert_eq(w.ledger.balance(&"cash"), 0)
	var r: SimResult = w.execute(FleetCommands.BuyFuel.new(t.id, 50.0, &"marathwada"))
	assert_true(r.ok, "diesel on the line: %s" % r.error_key)
	assert_gt(CreditLine.drawn(w), 0)
	assert_true(w.execute(RpgCommands.Rest.new(&"meal", &"marathwada")).ok, "a meal on the line")
	assert_true(w.execute(FleetCommands.FullService.new(t.id, 1)).ok, "servicing on the line (no breakdown spiral)")
	var cat: TruckCatalog = TruckCatalog.shared()
	var up: StringName = &""
	for u: StringName in cat.upgrade_ids():
		if t.upgrade_problem(cat, u) == &"":
			up = u
			break
	var r2: SimResult = w.execute(FleetCommands.InstallUpgrade.new(t.id, up))
	assert_false(r2.ok, "an upgrade is discretionary: real cash only")
	assert_eq(r2.error_key, &"ERR_LEDGER_INSUFFICIENT_FUNDS")
	_invariants(w, "essentials")


func test_emi_is_auto_debited_from_the_line() -> void:
	var w: SimWorld = _world()
	_spend(w, 0)
	var events: Array[SimEvent] = _days(w, SimClock.DAYS_PER_MONTH + 1)
	var types: Array[StringName] = _types(events)
	assert_true(types.has(&"emi_paid"), "the EMI is paid from the line's headroom")
	assert_false(types.has(&"emi_missed"))
	assert_gt(CreditLine.drawn(w), 0)
	_invariants(w, "emi on the line")


# --- bank recovery and the original truck -----------------------------------------------

func test_the_bank_sells_another_truck_before_touching_the_original() -> void:
	var w: SimWorld = _world()
	var original: StringName = w.fleet.original_truck
	var spare: FleetTruck = FleetFixture.add_truck(w, &"lp1613", &"dharashiv")
	w.ledger.post(&"vehicles", &"owner_equity", spare.book_value_paise, &"test_gift", w.clock.game_seconds)
	_spend(w, w.credit.limit_paise)
	var events: Array[SimEvent] = _days(w, SimClock.DAYS_PER_MONTH * 3 + 1)
	var types: Array[StringName] = _types(events)
	assert_eq(_truck_misses(events), 3)
	assert_eq(types.count(&"truck_sold_by_bank"), 1, "the bank sold the other truck")
	assert_false(w.fleet.trucks.has(spare.id))
	assert_true(w.fleet.trucks.has(original), "the original truck is kept")
	assert_false(types.has(&"truck_repossessed"))
	assert_eq(w.fleet.loan_for(original).missed, 0, "the sale cleared the arrears")
	_invariants(w, "after the bank sale")


func test_a_financed_second_truck_is_repossessed_but_the_original_is_held() -> void:
	var w: SimWorld = _world()
	var original: StringName = w.fleet.original_truck
	w.ledger.post(&"cash", &"owner_equity", 200_000_000, &"test", w.clock.game_seconds, &"FIN_MEMO_STARTING_CAPITAL")
	var listing: Dictionary = w.fleet.dealer_listings(&"dharashiv")[0]
	var cat: TruckCatalog = TruckCatalog.shared()
	var price: int = int(listing["price"])
	var down: int = FleetPricing.min_down_paise(cat, price, true)
	var r: SimResult = w.execute(FleetCommands.BuyUsedTruck.new(&"dharashiv", int(listing["listing"]), down, int(cat.finance()["tenures_months"][0])))
	assert_true(r.ok, str(r.error_key))
	assert_eq(w.fleet.trucks.size(), 2)
	var second: StringName = w.fleet.truck_ids()[1]
	_spend(w, w.credit.limit_paise)
	var events: Array[SimEvent] = _days(w, SimClock.DAYS_PER_MONTH * 3 + 1)
	var types: Array[StringName] = _types(events)
	assert_eq(types.count(&"truck_repossessed"), 1, "the financed second truck is its loan's collateral")
	assert_false(w.fleet.trucks.has(second))
	assert_true(w.fleet.trucks.has(original))
	assert_true(types.has(&"repossession_held"))
	_invariants(w, "after one repossession")


func test_restructuring_keeps_the_truck_on_worse_terms() -> void:
	var w: SimWorld = _world()
	var t: StringName = w.fleet.original_truck
	var l: TruckLoan = w.fleet.loan_for(t)
	assert_false(w.execute(FleetCommands.RestructureLoan.new(l.id)).ok, "nothing to restructure yet")
	_spend(w, w.credit.limit_paise)
	_days(w, SimClock.DAYS_PER_MONTH * 3 + 1)
	assert_true(w.fleet.repossession_held(l))
	var rs: Dictionary = BusinessData.shared().finance()["restructure"]
	var apr0: int = l.apr_bp
	var q: Dictionary = FleetCommands.restructure_quote(w, l)
	var r: SimResult = w.execute(FleetCommands.RestructureLoan.new(l.id))
	assert_true(r.ok, str(r.error_key))
	assert_eq(l.missed, 0)
	assert_eq(l.arrears_paise, 0)
	assert_eq(l.apr_bp, apr0 + int(rs["apr_add_bp"]))
	assert_eq(l.tenure_months, int(q["months"]))
	assert_eq(l.emi_paise, int(q["emi"]))
	assert_eq(l.restructures, 1)
	assert_false(w.fleet.repossession_held(l))
	assert_true(w.fleet.trucks.has(t))
	_invariants(w, "after restructuring")


func test_the_last_truck_is_protected_even_if_it_is_not_the_original() -> void:
	var w: SimWorld = _world()
	w.ledger.post(&"cash", &"owner_equity", 500_000_000, &"test", w.clock.game_seconds, &"FIN_MEMO_STARTING_CAPITAL")
	var cat: TruckCatalog = TruckCatalog.shared()
	var listing: Dictionary = w.fleet.dealer_listings(&"dharashiv")[0]
	var down: int = FleetPricing.min_down_paise(cat, int(listing["price"]), true)
	assert_true(w.execute(FleetCommands.BuyUsedTruck.new(&"dharashiv", int(listing["listing"]), down, int(cat.finance()["tenures_months"][0]))).ok)
	var second: StringName = w.fleet.truck_ids()[1]
	assert_true(w.execute(FleetCommands.SetActiveTruck.new(second)).ok)
	assert_true(w.execute(FleetCommands.SellTruck.new(w.fleet.original_truck)).ok, "the owner sells the original")
	assert_true(w.fleet.is_protected(second), "the only truck left is protected")
	_spend(w, w.credit.limit_paise)
	var types: Array[StringName] = _types(_days(w, SimClock.DAYS_PER_MONTH * 3 + 1))
	assert_false(types.has(&"truck_repossessed"))
	assert_true(w.fleet.trucks.has(second))
	_invariants(w, "last truck")


# --- save -----------------------------------------------------------------------------

func test_line_survives_save_and_v5_saves_migrate() -> void:
	var w: SimWorld = _world()
	_spend(w, 1_000_000)
	_days(w, 2)
	var codec: SaveCodec = SaveCodec.new()
	var r: Dictionary = codec.decode(codec.encode(w.serialize()))
	assert_true(bool(r["ok"]))
	var w2: SimWorld = SimWorld.deserialize(r["payload"])
	assert_eq(w2.state_hash(), w.state_hash(), "the line survives a save/load")
	_days(w, 5)
	_days(w2, 5)
	assert_eq(w2.state_hash(), w.state_hash(), "and continues identically")
	# A v5 save: no credit section, no original truck, cash below zero.
	var v: SimWorld = _world()
	var cash: int = v.ledger.balance(&"cash")
	v.ledger.post(&"maintenance", &"cash", cash + 700_000, &"test_v5", v.clock.game_seconds)
	var old: Dictionary = v.serialize()
	old.erase("credit")
	(old["fleet"] as Dictionary).erase("original")
	old["version"] = 5
	var r2: Dictionary = codec.decode(codec.encode(old))
	assert_true(bool(r2["ok"]), str(r2.get("error_key", "")))
	var m: SimWorld = SimWorld.deserialize(r2["payload"])
	assert_eq(m.ledger.balance(&"cash"), 0, "the v5 deficit moved onto the line")
	assert_eq(CreditLine.drawn(m), 700_000)
	assert_eq(m.fleet.original_truck, StringName("veh.000001"), "the first truck becomes the original")
	assert_eq(m.credit.limit_paise, int(CreditLine.spec()["base_limit_inr"]) * 100)
	_invariants(m, "migrated")


# --- notices ------------------------------------------------------------------------------

func test_every_bank_notice_has_text_with_filled_placeholders() -> void:
	var w: SimWorld = _world()
	var spare: FleetTruck = FleetFixture.add_truck(w, &"lp1613", &"dharashiv")
	w.ledger.post(&"vehicles", &"owner_equity", spare.book_value_paise, &"test_gift", w.clock.game_seconds)
	_spend(w, 0)
	w.ledger.post(&"maintenance", &"cash", w.credit.limit_paise + 2_000_000, &"test_drain", w.clock.game_seconds)
	var events: Array[SimEvent] = w.credit.settle(w)
	events.append_array(_days(w, SimClock.DAYS_PER_MONTH * 6 + 1))
	var l: TruckLoan = w.fleet.loan_for(w.fleet.original_truck)
	if l != null and l.missed > 0:
		events.append_array(w.execute(FleetCommands.RestructureLoan.new(l.id)).events)
	w.ledger.post(&"cash", &"freight_income", 900_000_000, &"test_income", w.clock.game_seconds, &"FIN_MEMO_FREIGHT_PAYMENT")
	events.append_array(w.tick(SimClock.SECONDS_PER_HOUR))
	var seen: Dictionary = {}
	for e: SimEvent in events:
		for t: Array in FinanceNotices.toasts(w, e):
			seen[e.type] = true
			var txt: String = LocaleService.text(StringName(t[0]), t[1])
			assert_ne(txt, String(t[0]), "toast text exists: %s" % t[0])
			assert_eq(txt.find("{"), -1, "placeholders filled: %s" % txt)
	for a: Dictionary in BusinessViews.dashboard(w)["alerts"]:
		var txt2: String = LocaleService.text(StringName(a["key"]), a["args"])
		assert_ne(txt2, String(a["key"]))
		assert_eq(txt2.find("{"), -1, "alert placeholders filled: %s" % txt2)
	for k: StringName in [&"overdraft_drawn", &"overdraft_over_limit", &"overdraft_converted", &"emi_missed",
			&"truck_sold_by_bank", &"overdraft_cleared"]:
		assert_true(seen.has(k), "notice raised: %s" % k)


func test_a_term_loan_can_always_refinance_the_overdraft() -> void:
	var w: SimWorld = FleetFixture.company(4242, 50_000_000)
	w.ledger.post(&"cash", &"freight_income", 100_000_000, &"test_income", w.clock.game_seconds, &"FIN_MEMO_FREIGHT_PAYMENT")
	_days(w, 1)
	_spend(w, 0)
	# Debt far beyond the debt cap: the company has nothing but its truck.
	var od: int = 6_000_000
	w.ledger.post(&"maintenance", &"cash", od, &"test_drain", w.clock.game_seconds)
	w.credit.settle(w)
	var kind_cap: int = BusinessLoans.kind_limit(w, &"working_capital")
	assert_gt(kind_cap, od, "revenue supports a loan")
	var offer: int = BusinessLoans.limit(w, &"working_capital")
	assert_gte(offer + BusinessLoans.step_paise(&"working_capital"), mini(BusinessLoans.debt_room(w) + od, kind_cap), "the overdraft part adds no debt")
	var liabilities: int = int(BusinessViews.balance_sheet(w)["liabilities"])
	assert_true(w.execute(BusinessCommands.TakeLoan.new(&"working_capital", offer, 12)).ok)
	assert_eq(CreditLine.drawn(w), maxi(od - offer, 0), "the loan repaid the line first")
	assert_eq(int(BusinessViews.balance_sheet(w)["liabilities"]), liabilities + maxi(offer - od, 0), "refinancing moved debt, it did not add it")
	_invariants(w, "refinanced")
