extends GutTest
## Stage 5 company rules: registration, drivers (recruitment, hiring,
## salaries, morale, training, dismissal), insurance, tax, business loans,
## reports and the money formatting used on the business screens.


func _days(w: SimWorld, n: int) -> void:
	for i: int in n * 24:
		w.tick(SimClock.SECONDS_PER_HOUR)


func _clean(w: SimWorld) -> void:
	assert_eq(w.ledger.reconcile(), [] as Array[StringName], "ledger reconciles")
	assert_eq(w.ledger.trial_balance_difference(), 0, "trial balance")


# --- registration --------------------------------------------------------------

func test_registration_needs_level_and_fee() -> void:
	var w: SimWorld = SimWorld.new(3, 6 * SimClock.SECONDS_PER_HOUR)
	w.execute(FleetCommands.SetupStarterCareer.new())
	var co: Dictionary = BusinessData.shared().company()
	w.profile.level = int(co["registration_min_level"]) - 1
	assert_eq(w.execute(BusinessCommands.RegisterCompany.new()).error_key, &"ERR_BIZ_LEVEL_TOO_LOW")
	w.profile.level = int(co["registration_min_level"])
	var cash: int = w.ledger.balance(&"cash")
	var r: SimResult = w.execute(BusinessCommands.RegisterCompany.new())
	assert_true(r.ok)
	assert_eq(cash - w.ledger.balance(&"cash"), int(co["registration_fee_inr"]) * 100)
	assert_eq(w.business.stage, 2, "a registered proprietorship is stage 2")
	assert_eq(w.execute(BusinessCommands.RegisterCompany.new()).error_key, &"ERR_BIZ_ALREADY_REGISTERED")
	_clean(w)


func test_registered_rate_applies_to_fleet_invoices() -> void:
	var w: SimWorld = FleetFixture.company()
	var c: Contract = FleetFixture.contract(w, &"dharashiv", &"pune", 4000)
	var co: Dictionary = BusinessData.shared().company()
	var mul: float = float(co["registered_rate_mul"]) * float(co["contract_rate_mul"])
	assert_almost_eq(float(FleetSim.fleet_reward(w, c)), float(c.reward) * mul, 100.0)


# --- drivers -----------------------------------------------------------------------

func test_recruitment_is_deterministic_and_hiring_works() -> void:
	var a: SimWorld = FleetFixture.company(11)
	var b: SimWorld = FleetFixture.company(11)
	assert_true(a.execute(BusinessCommands.OpenRecruitment.new(&"dharashiv")).ok)
	b.execute(BusinessCommands.OpenRecruitment.new(&"dharashiv"))
	var ca: Array[Dictionary] = BusinessViews.candidate_rows(a, &"dharashiv")
	var cb: Array[Dictionary] = BusinessViews.candidate_rows(b, &"dharashiv")
	assert_eq(ca.size(), int(BusinessData.shared().drivers()["candidates_per_place"]))
	assert_eq(str(ca), str(cb), "same seed, same candidates")
	for c: Dictionary in ca:
		assert_eq(int(c["potential"]), -1, "potential hidden without Recruitment 2")
		assert_eq((c["traits"] as Array).size(), 0, "traits hidden without Recruitment 2")
	var id: StringName = ca[0]["id"]
	var low: int = int(ca[0]["expectation"]) / 2
	assert_eq(a.execute(BusinessCommands.HireDriver.new(&"dharashiv", id, low)).error_key, &"ERR_BIZ_SALARY_TOO_LOW")
	assert_true(a.execute(BusinessCommands.HireDriver.new(&"dharashiv", id)).ok)
	assert_eq(a.business.drivers.size(), 1)
	assert_eq(BusinessViews.candidate_rows(a, &"dharashiv").size(), ca.size() - 1)
	assert_true(a.execute(BusinessCommands.AssignDriver.new(id, a.fleet.active_truck)).ok)
	assert_eq(a.business.driver_for_truck(a.fleet.active_truck).id, id)


func test_recruitment_reveals_traits_with_skill() -> void:
	var w: SimWorld = FleetFixture.company(12)
	w.profile.skills[&"recruitment"] = 2
	w.execute(BusinessCommands.OpenRecruitment.new(&"dharashiv"))
	for c: Dictionary in BusinessViews.candidate_rows(w, &"dharashiv"):
		assert_gte(int(c["potential"]), 0, "Recruitment 2 shows growth potential")


func test_salaries_are_paid_monthly_with_driver_dimension() -> void:
	var w: SimWorld = FleetFixture.company()
	var t: FleetTruck = FleetFixture.add_truck(w, &"lp1109", &"dharashiv")
	var d: Driver = FleetFixture.add_driver(w, t, 4)
	_days(w, SimClock.DAYS_PER_MONTH + 1)
	var paid: int = int((w.ledger.day_pl(0, w.clock.day(), &"driver", d.id)["by_account"] as Dictionary).get(&"salaries", 0))
	var month: int = d.salary_month_paise * 12 * SimClock.DAYS_PER_MONTH / FleetPricing.DAYS_PER_YEAR
	assert_almost_eq(float(paid), float(month), float(month) * 0.25, "about one game month of salary paid")
	_clean(w)


func test_underpaid_idle_driver_loses_morale_and_quits() -> void:
	var w: SimWorld = FleetFixture.company()
	var t: FleetTruck = FleetFixture.add_truck(w, &"lp1109", &"dharashiv")
	var d: Driver = FleetFixture.add_driver(w, t, 4)
	d.expectation_month_paise = d.salary_month_paise * 2
	d.morale = 30.0
	var quit: bool = false
	for i: int in 40 * 24:
		for e: SimEvent in w.tick(SimClock.SECONDS_PER_HOUR):
			if e.type == &"driver_left":
				quit = true
		if quit:
			break
	assert_true(quit, "an unhappy driver eventually quits")
	assert_eq(w.business.drivers.size(), 0)
	_clean(w)


func test_raise_lifts_morale_and_salary() -> void:
	var w: SimWorld = FleetFixture.company()
	var t: FleetTruck = FleetFixture.add_truck(w, &"lp1109", &"dharashiv")
	var d: Driver = FleetFixture.add_driver(w, t, 4)
	d.morale = 40.0
	var sal: int = d.salary_month_paise
	assert_true(w.execute(BusinessCommands.GiveRaise.new(d.id)).ok)
	assert_gt(d.salary_month_paise, sal)
	assert_gt(d.morale, 40.0)


func test_firing_pays_notice_after_probation() -> void:
	var w: SimWorld = FleetFixture.company()
	var t: FleetTruck = FleetFixture.add_truck(w, &"lp1109", &"dharashiv")
	var d: Driver = FleetFixture.add_driver(w, t, 4)
	d.probation_until = w.clock.day() - 1
	var cash: int = w.ledger.balance(&"cash")
	var rep: float = w.business.business_rep
	assert_true(w.execute(BusinessCommands.FireDriver.new(d.id)).ok)
	var notice: int = d.daily_salary_paise() * int(BusinessData.shared().drivers()["notice_days_pay"])
	assert_eq(cash - w.ledger.balance(&"cash"), notice + d.accrued_salary_paise)
	assert_lt(w.business.business_rep, rep + 0.0001)
	assert_null(w.business.driver(d.id))
	_clean(w)


func test_training_grants_certificate_after_course() -> void:
	var w: SimWorld = FleetFixture.company()
	var t: FleetTruck = FleetFixture.add_truck(w, &"lp1109", &"dharashiv")
	var d: Driver = FleetFixture.add_driver(w, t, 4)
	var course: StringName = &""
	for id: StringName in BusinessData.shared().course_ids():
		if (BusinessData.shared().course(id).get("effects", {}) as Dictionary).has("cert"):
			course = id
			break
	assert_ne(course, &"", "a certificate course exists")
	var cert: StringName = StringName(BusinessData.shared().course(course)["effects"]["cert"])
	assert_true(w.execute(BusinessCommands.TrainDriver.new(d.id, course)).ok)
	assert_eq(d.status, Driver.TRAINING)
	assert_eq(StringName(FleetSim.dispatch_problem(w, FleetFixture.contract(w, &"dharashiv", &"pune", 4000), t, d)["key"]), &"ERR_BIZ_DRIVER_BUSY")
	_days(w, int(BusinessData.shared().course(course)["days"]) + 1)
	assert_eq(d.status, Driver.IDLE)
	assert_true(d.certs.has(cert))
	assert_gt(int((w.ledger.day_pl(0, w.clock.day())["by_account"] as Dictionary).get(&"training", 0)), 0)


func test_cargo_certificates_gate_dispatch() -> void:
	var w: SimWorld = FleetFixture.company()
	var t: FleetTruck = FleetFixture.add_truck(w, &"signa_3523", &"pune")
	t.body_id = &"reefer"
	var d: Driver = FleetFixture.add_driver(w, t, 6)
	var c: Contract = FleetFixture.contract(w, &"pune", &"nashik", 8000)
	c.cargo = &"frozen_food"
	c.cargo_class = &"reefer"
	assert_eq(StringName(FleetSim.dispatch_problem(w, c, t, d)["key"]), &"ERR_BIZ_NEEDS_CERT")
	d.certs.append(&"reefer")
	assert_eq(FleetSim.dispatch_problem(w, c, t, d), {})


func test_management_capacity_limits_and_delays() -> void:
	var w: SimWorld = FleetFixture.company()
	var cap: int = BusinessRules.management_capacity(w)
	for i: int in cap + 2:
		var t: FleetTruck = FleetFixture.add_truck(w, &"lp1109", &"dharashiv")
		FleetFixture.add_driver(w, t, 4)
	assert_eq(BusinessRules.over_capacity(w), 2)
	var t2: FleetTruck = w.fleet.truck(w.fleet.truck_ids()[1])
	var trip: FleetTrip = FleetFixture.start(w, t2, w.business.driver_for_truck(t2.id), FleetFixture.contract(w, &"dharashiv", &"latur", 4000))
	assert_gt(trip.wait_s, 0, "an overstretched office delays dispatch")


# --- insurance -----------------------------------------------------------------------

func test_insurance_premiums_and_deductible() -> void:
	var w: SimWorld = FleetFixture.company()
	var t: FleetTruck = w.fleet.active()
	assert_true(w.execute(BusinessCommands.SetInsurance.new(&"comprehensive")).ok)
	var comp: int = BusinessRules.insurance_year(w, t)
	assert_almost_eq(float(comp), float(t.book_value_paise) * 0.025, float(t.book_value_paise) * 0.001)
	assert_lt(BusinessRules.deductible_share(w), 1.0)
	w.execute(BusinessCommands.SetInsurance.new(&"third_party"))
	assert_eq(BusinessRules.deductible_share(w), 1.0, "third party does not cover own damage")
	w.profile.skills[&"defensive_driving"] = 2
	assert_lt(BusinessRules.insurance_year(w, t, &"comprehensive"), comp, "Defensive Driving lowers premiums")
	_days(w, SimClock.DAYS_PER_MONTH + 1)
	assert_gt(int((w.ledger.day_pl(0, w.clock.day())["by_account"] as Dictionary).get(&"insurance", 0)), 0)
	_clean(w)


# --- tax -------------------------------------------------------------------------------

func test_quarterly_tax_on_profit_only() -> void:
	var w: SimWorld = FleetFixture.company()
	var period_days: int = BusinessRules.tax_period_s() / SimClock.SECONDS_PER_DAY
	w.ledger.post(&"cash", &"freight_income", 10_000_000, &"test", w.clock.game_seconds, &"FIN_MEMO_DELIVERY_PAYMENT")
	_days(w, period_days + 1)
	var last: Dictionary = w.business.last_tax
	assert_false(last.is_empty(), "a tax period was settled")
	var rate: float = float(BusinessData.shared().finance()["tax"]["rate"])
	if int(last["profit"]) > 0:
		assert_almost_eq(float(last["tax"]), float(last["profit"]) * rate, 100.0)
	else:
		assert_eq(int(last["tax"]), 0, "losses pay no tax")
	_clean(w)


func test_loss_making_quarter_pays_no_tax() -> void:
	var w: SimWorld = FleetFixture.company()
	var t: FleetTruck = FleetFixture.add_truck(w, &"lp1109", &"dharashiv")
	FleetFixture.add_driver(w, t, 6)
	_days(w, BusinessRules.tax_period_s() / SimClock.SECONDS_PER_DAY + 1)
	assert_eq(int(w.business.last_tax.get("tax", -1)), 0)
	assert_eq(w.business.tax_paid_total, 0)


# --- loans --------------------------------------------------------------------------------

func test_working_capital_loan_limit_take_and_repay() -> void:
	var w: SimWorld = FleetFixture.company()
	assert_eq(BusinessViews.loan_limit(w, &"working_capital"), 0, "no revenue history, no working capital")
	for i: int in 5:
		w.ledger.post(&"cash", &"freight_income", 20_000_000, &"test", w.clock.game_seconds, &"FIN_MEMO_DELIVERY_PAYMENT")
	var limit: int = BusinessViews.loan_limit(w, &"working_capital")
	assert_gt(limit, 0)
	var spec: Dictionary = BusinessData.shared().finance()["loans"]["working_capital"]
	var tenure: int = int((spec["tenures"] as Array)[0])
	assert_eq(w.execute(BusinessCommands.TakeLoan.new(&"working_capital", limit + 100, tenure)).error_key, &"ERR_BIZ_LOAN_LIMIT")
	var amount: int = BusinessLoans.snap(w, &"working_capital", limit / 2)
	var cash: int = w.ledger.balance(&"cash")
	var r: SimResult = w.execute(BusinessCommands.TakeLoan.new(&"working_capital", amount, tenure))
	assert_true(r.ok, str(r.error_key))
	assert_eq(w.ledger.balance(&"cash") - cash, amount)
	var loan_id: StringName = StringName(r.events[0].payload["loan"])
	_days(w, SimClock.DAYS_PER_MONTH + 1)
	var l: TruckLoan = w.fleet.loans[loan_id]
	assert_lt(l.outstanding_paise, amount, "an EMI was paid")
	assert_true(w.execute(BusinessCommands.RepayLoan.new(loan_id)).ok)
	assert_false(w.fleet.loans.has(loan_id))
	assert_gt(int((w.ledger.day_pl(0, w.clock.day())["by_account"] as Dictionary).get(&"interest", 0)), 0)
	_clean(w)


# --- reports -----------------------------------------------------------------------------

func test_balance_sheet_identity_and_reports() -> void:
	var w: SimWorld = FleetFixture.busy_company(8)
	_days(w, 4)
	var bs: Dictionary = BusinessViews.balance_sheet(w)
	assert_eq(int(bs["assets"]) - int(bs["liabilities"]), int(bs["equity"]))
	var pl: Dictionary = BusinessViews.pl_rows(w, 30)
	var sum: int = 0
	for row: Dictionary in pl["rows"]:
		sum += int(row["amount"]) if bool(row["income"]) else -int(row["amount"])
	assert_eq(sum, int(pl["profit"]), "P&L rows add up")
	var by_truck: Array[Dictionary] = BusinessViews.by_dimension(w, &"truck", 30)
	assert_gt(by_truck.size(), 0)
	for i: int in range(1, by_truck.size()):
		assert_gte(int(by_truck[i - 1]["profit"]), int(by_truck[i]["profit"]), "best truck first")
	var shares: Dictionary = BusinessViews.cost_shares(w, 30)
	assert_gt(int(shares["fuel"]), int(shares["tolls"]), "diesel is the largest trip cost")
	assert_eq(BusinessViews.profit_series(w, 7).size(), 7)
	var dash: Dictionary = BusinessViews.dashboard(w)
	assert_eq(int(dash["trucks"]), w.fleet.trucks.size())
	_clean(w)


func test_indian_money_formatting_for_business_amounts() -> void:
	assert_eq(InrFormat.full(12_34_56_789_00), "₹12,34,56,789")
	assert_eq(InrFormat.full(1_00_000_00), "₹1,00,000")
	assert_eq(InrFormat.full(-2_50_000_00), "-₹2,50,000")
	assert_eq(InrFormat.compact(1_50_000_00, "L", "Cr"), "₹1.50 L")
	assert_eq(InrFormat.compact(2_75_00_000_00, "L", "Cr"), "₹2.75 Cr")
	assert_eq(InrFormat.group_indian("100000000"), "10,00,00,000")


func test_business_state_survives_save() -> void:
	var w: SimWorld = FleetFixture.busy_company(5)
	w.execute(BusinessCommands.OpenRecruitment.new(&"pune"))
	w.execute(BusinessCommands.SetHoursPolicy.new(&"extended"))
	_days(w, 2)
	var codec: SaveCodec = SaveCodec.new()
	var r: Dictionary = codec.decode(codec.encode(w.serialize()))
	assert_true(r["ok"])
	var b: SimWorld = SimWorld.deserialize(r["payload"])
	assert_eq(b.state_hash(), w.state_hash())
	assert_eq(b.business.hours_policy, &"extended")
	assert_eq(b.business.drivers.size(), w.business.drivers.size())
	assert_eq(BusinessViews.candidate_rows(b, &"pune").size(), BusinessViews.candidate_rows(w, &"pune").size())


func test_v4_save_migrates_to_unregistered_company() -> void:
	var w: SimWorld = SimWorld.new(8, 6 * SimClock.SECONDS_PER_HOUR)
	w.execute(FleetCommands.SetupStarterCareer.new())
	var p: Dictionary = w.serialize()
	p.erase("business")
	p["version"] = 4
	var codec: SaveCodec = SaveCodec.new()
	var r: Dictionary = codec.decode(codec.encode(p))
	assert_true(r["ok"], str(r["error_key"]))
	var m: SimWorld = SimWorld.deserialize(r["payload"])
	assert_false(m.business.registered)
	assert_eq(m.business.stage, 1)
	assert_eq(m.ledger.reconcile(), [] as Array[StringName])
	for acc: StringName in [&"salaries", &"insurance", &"depot_property", &"business_tax"]:
		assert_true(m.ledger.has_account(acc), "account %s added on load" % acc)
