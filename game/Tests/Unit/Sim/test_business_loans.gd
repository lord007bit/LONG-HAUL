extends GutTest
## Stage 6 loan rules behind the loan picker: clean steps between a minimum
## and the limit, term-scaled APR, the company debt cap, quotes equal to what
## TakeLoan books, and early payoff that waives future interest.


func _company_with_revenue(revenue_paise: int = 100_000_000) -> SimWorld:
	var w: SimWorld = FleetFixture.company()
	for i: int in 5:
		w.ledger.post(&"cash", &"freight_income", revenue_paise, &"test", w.clock.game_seconds, &"FIN_MEMO_DELIVERY_PAYMENT")
	return w


func test_terms_and_apr_rise_with_term() -> void:
	var w: SimWorld = FleetFixture.company()
	var terms: Array[int] = BusinessLoans.tenures(&"working_capital")
	assert_eq(terms, [6, 12, 18, 24] as Array[int], "four working-capital terms")
	var last: int = -1
	for m: int in terms:
		var apr: int = BusinessLoans.apr_bp(w, &"working_capital", m)
		assert_gt(apr, last, "%d months costs more than the shorter term" % m)
		last = apr
	assert_lt(BusinessLoans.apr_bp(w, &"working_capital", 24) - BusinessLoans.apr_bp(w, &"working_capital", 6), 300,
		"the premium is slight (under 3 points)")


func test_limit_is_stepped_and_snap_stays_inside() -> void:
	var w: SimWorld = _company_with_revenue()
	var lim: int = BusinessLoans.limit(w, &"working_capital")
	var step: int = BusinessLoans.step_paise(&"working_capital")
	var mn: int = BusinessLoans.min_paise(&"working_capital")
	assert_gt(lim, mn)
	assert_eq(lim % step, 0, "limit in whole steps")
	assert_eq(BusinessLoans.snap(w, &"working_capital", 1), mn, "below the floor snaps to the minimum")
	assert_eq(BusinessLoans.snap(w, &"working_capital", lim * 3), lim, "above the limit snaps to it")
	var mid: int = BusinessLoans.snap(w, &"working_capital", lim / 2 + step / 3)
	assert_eq(mid % step, 0, "snapped to a step")


func test_quote_validation_and_take_loan_books_the_quote() -> void:
	var w: SimWorld = _company_with_revenue()
	var lim: int = BusinessLoans.limit(w, &"working_capital")
	var step: int = BusinessLoans.step_paise(&"working_capital")
	assert_eq(StringName(BusinessLoans.quote(w, &"working_capital", lim, 9)["error_key"]), &"ERR_BIZ_BAD_TENURE")
	assert_eq(StringName(BusinessLoans.quote(w, &"working_capital", step, 12)["error_key"]), &"ERR_BIZ_LOAN_MIN")
	assert_eq(StringName(BusinessLoans.quote(w, &"working_capital", lim + step, 12)["error_key"]), &"ERR_BIZ_LOAN_LIMIT")
	assert_eq(StringName(BusinessLoans.quote(w, &"working_capital", lim - step / 2, 12)["error_key"]), &"ERR_BIZ_LOAN_STEP")
	var amount: int = BusinessLoans.snap(w, &"working_capital", lim / 2)
	var q: Dictionary = BusinessLoans.quote(w, &"working_capital", amount, 18)
	assert_true(bool(q["ok"]))
	assert_eq(int(q["emi"]), FleetPricing.emi(amount, int(q["apr_bp"]), 18), "EMI from the amortisation formula")
	assert_eq(int(q["total_repayment"]), int(q["emi"]) * 18)
	assert_eq(int(q["total_interest"]), int(q["total_repayment"]) - amount)
	var r: SimResult = w.execute(BusinessCommands.TakeLoan.new(&"working_capital", amount, 18))
	assert_true(r.ok, str(r.error_key))
	var l: TruckLoan = w.fleet.loans[StringName(r.events[0].payload["loan"])]
	assert_eq(l.apr_bp, int(q["apr_bp"]), "booked APR = quoted APR")
	assert_eq(l.emi_paise, int(q["emi"]), "booked EMI = quoted EMI")
	var mn: int = BusinessLoans.min_paise(&"working_capital")
	assert_eq(w.execute(BusinessCommands.TakeLoan.new(&"working_capital", mn + step / 2, 12)).error_key, &"ERR_BIZ_LOAN_STEP",
		"the command enforces steps too")


func test_debt_cap_bounds_every_loan() -> void:
	var w: SimWorld = _company_with_revenue(400_000_000)
	var free_limit: int = BusinessLoans.kind_limit(w, &"working_capital")
	assert_gt(free_limit, 0)
	# Debt with no matching asset (e.g. money already spent) until the 70 %
	# cap is nearly reached: room = (0.7 A - L) / 0.3 drops below the limit.
	var bs: Dictionary = BusinessViews.balance_sheet(w)
	var big: int = int(float(bs["assets"]) * 0.7) - int(bs["loans"]) - free_limit / 10
	w.ledger.post(&"interest", &"loans", big, &"test", w.clock.game_seconds, &"FIN_MEMO_LOAN_INTEREST")
	var bs2: Dictionary = BusinessViews.balance_sheet(w)
	var room: int = BusinessLoans.debt_room(w)
	assert_lt(room, free_limit, "the cap now binds")
	assert_true(BusinessLoans.capped_by_debt(w, &"working_capital"))
	var lim: int = BusinessLoans.limit(w, &"working_capital")
	assert_lte(lim, room)
	if lim > 0:
		var after_loans: float = float(bs2["loans"]) + float(lim)
		var after_assets: float = float(bs2["assets"]) + float(lim)
		assert_lte(after_loans / after_assets, 0.7 + 1e-6, "debt stays within 70 % of assets after the loan")
	var over: Dictionary = BusinessLoans.quote(w, &"working_capital", BusinessLoans.snap(w, &"working_capital", free_limit) + BusinessLoans.step_paise(&"working_capital") * 50, 12)
	assert_eq(StringName(over["error_key"]), &"ERR_BIZ_DEBT_CAP", "over the cap names the debt cap")


func test_early_payoff_waives_future_interest() -> void:
	var w: SimWorld = _company_with_revenue()
	var amount: int = BusinessLoans.snap(w, &"working_capital", BusinessLoans.limit(w, &"working_capital"))
	var r: SimResult = w.execute(BusinessCommands.TakeLoan.new(&"working_capital", amount, 24))
	var id: StringName = StringName(r.events[0].payload["loan"])
	var l: TruckLoan = w.fleet.loans[id]
	for h: int in (SimClock.DAYS_PER_MONTH * 3 + 1) * 24:
		w.tick(SimClock.SECONDS_PER_HOUR)
	var pq: Dictionary = BusinessLoans.payoff_quote(l)
	# Finance runs on a 365-day year and bills every compressed month, so a
	# few bills in, most of the 24-month term is still ahead.
	assert_lt(l.outstanding_paise, amount, "instalments were paid")
	assert_between(int(pq["months_left"]), 18, 24, "most of the 24-month term is left")
	assert_gt(int(pq["interest_saved"]), 0, "paying early saves interest")
	assert_eq(int(pq["payoff"]), l.outstanding_paise + l.accrued_interest_paise, "payoff = balance + interest to date only")
	var cash0: int = w.ledger.balance(&"cash")
	assert_true(w.execute(BusinessCommands.RepayLoan.new(id)).ok)
	assert_eq(cash0 - w.ledger.balance(&"cash"), int(pq["payoff"]), "exactly the quoted payoff is paid")
	assert_lt(int(pq["payoff"]), int(pq["remaining_scheduled"]), "less than the rest of the schedule")
	assert_eq(w.ledger.trial_balance_difference(), 0)
