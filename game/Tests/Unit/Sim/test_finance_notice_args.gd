extends GutTest
## Stage 7 S7-G (carried from Stage L audit): the emi_missed notice's "limit"
## is the number of missed EMIs the bank allows, not money; the overdraft's
## "limit" stays money.


func test_emi_missed_limit_is_a_count() -> void:
	var w: SimWorld = SimHost.new_career(4242)
	SimHost.paused = true
	var a: Dictionary = FinanceNotices.display_args(w, {"truck": "", "count": 1, "limit": 3, "amount": 250000, "kind": "business"})
	assert_eq(a["limit"], 3, "a count")
	assert_eq(a["count"], 1)
	assert_eq(a["amount"], {"money": 250000}, "the bill is money")


func test_overdraft_limit_is_money() -> void:
	var w: SimWorld = SimHost.new_career(4242)
	SimHost.paused = true
	var a: Dictionary = FinanceNotices.display_args(w, {"limit": 5000000, "drawn": 120000, "days_left": 7})
	assert_eq(a["limit"], {"money": 5000000})
	assert_eq(a["drawn"], {"money": 120000})
	assert_eq(a["days_left"], 7)
