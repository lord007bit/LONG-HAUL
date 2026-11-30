extends GutTest
## Stage 6 loan picker: snapped amounts, step buttons and presets, term
## buttons with their APR, a live quote equal to BusinessLoans, the no-offer
## state, and confirmation that books exactly the quote through SimHost.


func before_each() -> void:
	SimHost.paused = true


func after_all() -> void:
	SimHost.paused = false


func _world(revenue: int = 100_000_000) -> SimWorld:
	var w: SimWorld = FleetFixture.company()
	for i: int in 5:
		w.ledger.post(&"cash", &"freight_income", revenue, &"test", w.clock.game_seconds, &"FIN_MEMO_DELIVERY_PAYMENT")
	return w


func _picker() -> LoanPicker:
	var root: Control = Control.new()
	root.theme = ThemeFactory.build(UiTokens.Variant.DARK)
	root.size = Vector2(1280, 720)
	add_child_autofree(root)
	var p: LoanPicker = LoanPicker.create()
	root.add_child(p)
	return p


func test_amounts_snap_and_presets_cover_the_range() -> void:
	var w: SimWorld = _world()
	var p: LoanPicker = _picker()
	p.open(w, &"working_capital")
	await wait_process_frames(1)
	var lim: int = BusinessLoans.limit(w, &"working_capital")
	var step: int = BusinessLoans.step_paise(&"working_capital")
	assert_true(p.visible)
	assert_eq(p.amount % step, 0, "opens on a clean step")
	p.max_button.pressed.emit()
	assert_eq(p.amount, lim, "Max = the limit")
	assert_true(p.plus_button.disabled, "cannot step past the limit")
	p.p25_button.pressed.emit()
	assert_eq(p.amount, BusinessLoans.snap(w, &"working_capital", lim / 4), "25 % of the limit, snapped")
	var a0: int = p.amount
	p.plus_button.pressed.emit()
	assert_eq(p.amount, a0 + step, "+ adds one step")
	p.minus_button.pressed.emit()
	p.minus_button.pressed.emit()
	assert_eq(p.amount, a0 - step, "− removes one step")
	p.slider.value = p.slider.min_value
	assert_eq(p.amount, BusinessLoans.min_paise(&"working_capital"), "slider floor = the minimum")
	assert_true(p.minus_button.disabled)
	p.slider.value = (p.slider.min_value + p.slider.max_value) / 2.0
	assert_eq(p.amount % step, 0, "slider positions are whole steps")


func test_terms_show_apr_and_the_quote_is_live() -> void:
	var w: SimWorld = _world()
	var p: LoanPicker = _picker()
	p.open(w, &"working_capital")
	assert_eq(p.terms_box.get_child_count(), BusinessLoans.tenures(&"working_capital").size(), "one button per term")
	p.p50_button.pressed.emit()
	var emis: Array[int] = []
	var interests: Array[int] = []
	for m: int in BusinessLoans.tenures(&"working_capital"):
		p.set_tenure(m)
		var q: Dictionary = BusinessLoans.quote(w, &"working_capital", p.amount, m)
		assert_eq(p.quote, q, "%d months: the shown quote is the rule's quote" % m)
		assert_true(p.emi_value.text.find(LocaleService.money(int(q["emi"]))) != -1, "EMI shown")
		assert_eq(p.total_value.text, LocaleService.text(&"FMT_MONEY_VALUE", {"amount": {"money": int(q["total_repayment"])}}), "total repayment shown")
		emis.append(int(q["emi"]))
		interests.append(int(q["total_interest"]))
	for i: int in range(1, emis.size()):
		assert_lt(emis[i], emis[i - 1], "longer term, smaller EMI")
		assert_gt(interests[i], interests[i - 1], "longer term, more total interest")
	assert_false(p.confirm_button.disabled)
	assert_false(p.error_label.visible)


func test_no_offer_disables_the_picker() -> void:
	var w: SimWorld = FleetFixture.company()   # registered, but no freight income yet
	var p: LoanPicker = _picker()
	p.open(w, &"working_capital")
	assert_true(p.confirm_button.disabled and p.max_button.disabled and p.plus_button.disabled, "nothing to take")
	assert_eq(p.limit_label.key, &"BIZ_LOAN_NO_OFFER", "explains why")


func test_confirm_books_the_quote_through_the_screen() -> void:
	var w: SimWorld = _world()
	SimHost.replace_world(w)
	var root: Control = Control.new()
	root.theme = ThemeFactory.build(UiTokens.Variant.DARK)
	root.size = Vector2(1600, 900)
	add_child_autofree(root)
	var s: BusinessScreen = BusinessScreen.create()
	root.add_child(s)
	await wait_process_frames(2)
	s.tabs.select(BusinessScreen.TABS.size() - 1)
	assert_eq(s.tab, &"finance")
	assert_false(s.loan_picker.visible, "closed until asked")
	s.take_loan_button.pressed.emit()
	assert_true(s.loan_picker.visible)
	var before: Array = w.fleet.loans.keys()
	s.loan_picker.p50_button.pressed.emit()
	s.loan_picker.set_tenure(18)
	var q: Dictionary = s.loan_picker.quote.duplicate()
	s.loan_picker.confirm_button.pressed.emit()
	assert_false(s.loan_picker.visible, "closes on confirm")
	assert_eq(w.fleet.loans.size(), before.size() + 1, "TakeLoan ran through SimHost")
	var l: TruckLoan = null
	for id: Variant in w.fleet.loans.keys():
		if not before.has(id):
			l = w.fleet.loans[id]
	assert_not_null(l)
	assert_eq(l.principal_paise, int(q["principal"]))
	assert_eq(l.tenure_months, 18)
	assert_eq(l.emi_paise, int(q["emi"]), "booked EMI = shown EMI")
	s.refresh()
	var li: int = -1
	for i: int in s.loan_table._rows.size():
		if StringName(s.loan_table._rows[i]["kind"]) == &"working_capital":
			li = i
	s.loan_table.row_selected.emit(li, s.loan_table._rows[li])
	assert_eq(s.repay_info_label.key, &"BIZ_LOAN_PAYOFF_QUOTE", "selecting a loan shows its payoff")
	s.repay_button.pressed.emit()
	assert_eq(w.fleet.loans.size(), before.size(), "paid off early")
