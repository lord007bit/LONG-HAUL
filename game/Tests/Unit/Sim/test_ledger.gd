extends GutTest
## Double-entry INR ledger: postings, validation, P&L, reconciliation, save.

var world: SimWorld


func before_each() -> void:
	world = SimWorld.new(1)
	assert_true(world.execute(LedgerCommands.InjectCapital.new(Money.rupees(500000))).ok)


func test_default_accounts() -> void:
	assert_eq(world.ledger.account_ids().size(), 26, "Stage 5 added the business accounts, Stage 6 the overdraft")
	assert_eq(world.ledger.account_type(&"insurance"), Ledger.AccountType.EXPENSE)
	assert_eq(world.ledger.account_type(&"fuel"), Ledger.AccountType.EXPENSE)
	assert_eq(world.ledger.account_name_key(&"cash"), &"FIN_ACCOUNT_CASH")


func test_capital_injection_balances() -> void:
	assert_eq(world.ledger.balance(&"cash"), Money.rupees(500000))
	assert_eq(world.ledger.balance(&"owner_equity"), Money.rupees(500000))
	assert_eq(world.ledger.trial_balance_difference(), 0)


func test_expense_and_income_flow() -> void:
	var r1: SimResult = world.execute(LedgerCommands.RecordExpense.new(&"fuel", Money.rupees(9783), &"trip_1", &"FIN_MEMO_DIESEL", {"truck": &"veh_0001"}))
	var r2: SimResult = world.execute(LedgerCommands.RecordIncome.new(&"freight_income", Money.rupees(26400), &"trip_1", &"FIN_MEMO_FREIGHT_PAYMENT", {"truck": &"veh_0001"}))
	assert_true(r1.ok and r2.ok)
	assert_eq(world.ledger.balance(&"cash"), Money.rupees(500000 - 9783 + 26400))
	var pl: Dictionary = world.ledger.profit_and_loss(0, 1 << 40)
	assert_eq(pl["income"], Money.rupees(26400))
	assert_eq(pl["expense"], Money.rupees(9783))
	assert_eq(pl["profit"], Money.rupees(26400 - 9783))
	assert_eq(world.ledger.trial_balance_difference(), 0)
	assert_eq(r1.events[0].type, &"ledger_posted")


func test_pl_filter_by_dimension() -> void:
	world.execute(LedgerCommands.RecordExpense.new(&"fuel", 1000, &"a", &"", {"truck": &"veh_0001"}))
	world.execute(LedgerCommands.RecordExpense.new(&"fuel", 2500, &"b", &"", {"truck": &"veh_0002"}))
	assert_eq(world.ledger.profit_and_loss(0, 1 << 40, {"truck": &"veh_0002"})["expense"], 2500)


func test_insufficient_funds_rejected_without_side_effects() -> void:
	var before: int = world.ledger.posting_count()
	var r: SimResult = world.execute(LedgerCommands.RecordExpense.new(&"maintenance", Money.rupees(600000), &"engine_rebuild"))
	assert_false(r.ok)
	assert_eq(r.error_key, &"ERR_LEDGER_INSUFFICIENT_FUNDS")
	assert_eq(world.ledger.posting_count(), before)
	assert_eq(world.ledger.balance(&"cash"), Money.rupees(500000))


func test_validation_errors() -> void:
	var l: Ledger = world.ledger
	assert_eq(l.post(&"fuel", &"cash", 0, &"c", 0).error_key, &"ERR_LEDGER_AMOUNT_NOT_POSITIVE")
	assert_eq(l.post(&"fuel", &"cash", -5, &"c", 0).error_key, &"ERR_LEDGER_AMOUNT_NOT_POSITIVE")
	assert_eq(l.post(&"nope", &"cash", 5, &"c", 0).error_key, &"ERR_LEDGER_UNKNOWN_ACCOUNT")
	assert_eq(l.post(&"cash", &"cash", 5, &"c", 0).error_key, &"ERR_LEDGER_SAME_ACCOUNT")
	assert_eq(l.post(&"fuel", &"cash", 5, &"", 0).error_key, &"ERR_LEDGER_MISSING_CAUSE")
	assert_eq(l.post(&"fuel", &"cash", 5, &"c", 0, &"", {"colour": &"red"}).error_key, &"ERR_LEDGER_UNKNOWN_DIMENSION")
	assert_eq(world.execute(LedgerCommands.RecordExpense.new(&"cash", 5, &"c")).error_key, &"ERR_LEDGER_NOT_EXPENSE_ACCOUNT")
	assert_eq(world.execute(LedgerCommands.RecordIncome.new(&"fuel", 5, &"c")).error_key, &"ERR_LEDGER_NOT_INCOME_ACCOUNT")


func test_reconcile_detects_tampering() -> void:
	assert_true(world.ledger.reconcile().is_empty())
	world.ledger._balances[&"cash"] = int(world.ledger._balances[&"cash"]) + 1
	assert_has(world.ledger.reconcile(), &"cash")


func test_serialize_replays_journal_and_ignores_tampered_balances() -> void:
	LedgerFixture.populate(world, 5)
	var data: Dictionary = world.ledger.serialize()
	var restored: Ledger = Ledger.deserialize(data)
	assert_eq(restored.balance(&"cash"), world.ledger.balance(&"cash"))
	assert_eq(restored.posting_count(), world.ledger.posting_count())
	assert_true(restored.reconcile().is_empty())
	assert_eq(restored.trial_balance_difference(), 0)


func test_fixture_reconciles_and_has_activity() -> void:
	LedgerFixture.populate(world, 30)
	assert_gt(world.ledger.posting_count(), 30)
	assert_eq(world.ledger.trial_balance_difference(), 0)
	assert_true(world.ledger.reconcile().is_empty())


func test_views_match_ledger() -> void:
	LedgerFixture.populate(world, 10)
	var rows: Array[Dictionary] = LedgerViews.posting_rows(world.ledger)
	assert_eq(rows.size(), world.ledger.posting_count())
	var cash_sum: int = 0
	for r: Dictionary in rows:
		cash_sum += int(r["amount"])
	assert_eq(cash_sum, world.ledger.balance(&"cash"), "signed cash rows sum to the cash balance")
	var card: Dictionary = LedgerViews.account_card(world.ledger, &"cash", 5)
	assert_eq(card["balance"], world.ledger.balance(&"cash"))
	assert_lte((card["recent"] as Array).size(), 5)
	var end_ts: int = world.clock.game_seconds + 1
	var bd: Dictionary = LedgerViews.breakdown(world.ledger, 0, end_ts)
	var line_sum: int = 0
	for l: Dictionary in bd["lines"]:
		line_sum += int(l["amount"])
	assert_eq(line_sum, int(bd["income"]) - int(bd["expense"]))
	var series: PackedInt64Array = LedgerViews.daily_profit(world.ledger, 0, world.clock.day())
	var series_sum: int = 0
	for v: int in series:
		series_sum += v
	assert_eq(series_sum, int(world.ledger.profit_and_loss(0, (world.clock.day() + 1) * SimClock.SECONDS_PER_DAY)["profit"]))
