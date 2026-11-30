extends GutTest
## Stage 5 business screens: registration, the six tabs bound to real Sim
## data (dispatch included), actions sent as BusinessCommands through SimHost, and a full
## refresh of each tab within the 16 ms frame budget on a 120-truck company.

const SEED: int = 4242
var toasts: Array[StringName] = []


func before_each() -> void:
	SimHost.paused = true
	SimHost.new_career(SEED)
	toasts.clear()


func after_all() -> void:
	SimHost.paused = false


func _host(screen: ScreenBase) -> Control:
	var root: Control = Control.new()
	root.theme = ThemeFactory.build(UiTokens.Variant.DARK)
	root.size = Vector2(1600, 900)
	add_child_autofree(root)
	screen.notify.connect(func(key: StringName, _a: Dictionary, _s: StatusBadge.Status) -> void: toasts.append(key))
	root.add_child(screen)
	return root


func _select_tab(s: BusinessScreen, id: StringName) -> void:
	for i: int in BusinessScreen.TABS.size():
		if BusinessScreen.TABS[i]["id"] == id:
			s.tabs.select(i)
	s._on_tab_changed(0, id)


func test_registration_from_the_screen() -> void:
	var w: SimWorld = SimHost.world
	w.profile.level = 5
	w.ledger.post(&"cash", &"owner_equity", 10_000_000, &"test", w.clock.game_seconds, &"FIN_MEMO_STARTING_CAPITAL")
	var s: BusinessScreen = BusinessScreen.create()
	_host(s)
	await wait_process_frames(2)
	assert_true(s.register_card.visible, "unregistered: the registration card shows")
	s.register_button.pressed.emit()
	await wait_process_frames(3)
	assert_true(w.business.registered, "RegisterCompany ran through SimHost")
	assert_false(s.register_card.visible, "card hidden once registered")


func test_tabs_show_real_company_data_and_actions_run() -> void:
	var w: SimWorld = FleetFixture.busy_company(6)
	SimHost.replace_world(w)
	var s: BusinessScreen = BusinessScreen.create()
	_host(s)
	await wait_process_frames(2)
	assert_true(s.dash_panel.visible and not s.fleet_panel.visible, "dashboard first")
	# Auto-dispatch toggle and hours policy cycle.
	s.auto_button.pressed.emit()
	assert_false(w.business.auto_dispatch, "auto-dispatch needs Fleet Management")
	assert_true(toasts.has(&"ERR_BIZ_NEEDS_FLEET_MANAGEMENT"), "the refusal is shown")
	w.profile.skills[&"fleet_management"] = 1
	s.auto_button.pressed.emit()
	assert_true(w.business.auto_dispatch, "auto-dispatch toggled on")
	var pol0: StringName = w.business.hours_policy
	s.policy_button.pressed.emit()
	assert_ne(w.business.hours_policy, pol0, "hours policy cycled")
	_select_tab(s, &"fleet")
	assert_true(s.fleet_panel.visible and not s.dash_panel.visible)
	assert_eq(s.fleet_table.row_count(), w.fleet.trucks.size(), "one row per truck")
	assert_eq(s.trip_table.row_count(), w.business.trips.size(), "one row per trip")
	_select_tab(s, &"drivers")
	assert_eq(s.driver_table.row_count(), w.business.drivers.size())
	s._on_hire_pressed()
	assert_true(toasts.has(&"BIZ_SELECT_FIRST"), "hire needs a selected candidate")
	s.recruit_button.pressed.emit()
	await wait_process_frames(2)
	_select_tab(s, &"drivers")
	assert_gt(s.candidate_table.row_count(), 0, "recruitment lists candidates")
	var n0: int = w.business.drivers.size()
	s.candidate_table.select_view_index(0)
	s.hire_button.pressed.emit()
	assert_eq(w.business.drivers.size(), n0 + 1, "hired through SimHost")
	_select_tab(s, &"depots")
	assert_eq(s.depot_table.row_count(), BusinessData.shared().depot_ids().size())
	var i: int = -1
	for j: int in s._depots.size():
		if bool(s._depots[j]["allowed"]) and not bool(s._depots[j]["mine"]):
			i = j
			break
	assert_true(i >= 0, "a depot site the company may take")
	s.depot_table.row_selected.emit(i, s._depots[i])
	var id: StringName = StringName(s._depots[i]["id"])
	s.lease_button.pressed.emit()
	assert_true(w.business.depots.has_depot(id), "leased through SimHost")
	_select_tab(s, &"finance")
	assert_gt(s.pl_table.row_count(), 0, "P&L lines")
	assert_eq(s.insurance_table.row_count(), BusinessState.INSURANCE_TIERS.size())
	assert_eq(w.ledger.trial_balance_difference(), 0)


func test_each_tab_refreshes_within_a_frame() -> void:
	var w: SimWorld = FleetFixture.busy_company(120)
	SimHost.replace_world(w)
	var s: BusinessScreen = BusinessScreen.create()
	_host(s)
	await wait_process_frames(2)
	for t: Dictionary in BusinessScreen.TABS:
		s.tab = StringName(t["id"])
		s.refresh()   # warm
		var t0: int = Time.get_ticks_usec()
		s.refresh()
		var ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
		gut.p("business screen %s refresh: %.2f ms (120 trucks)" % [t["id"], ms])
		assert_lt(ms, 16.0, "%s tab refresh within a frame" % t["id"])
	# Dispatch with a truck selected: its board is estimated row by row.
	var idle: FleetTruck = FleetFixture.add_truck(w, &"lp1109", &"pune")
	FleetFixture.add_driver(w, idle, 5)
	_select_tab(s, &"dispatch")
	for i: int in s._idle.size():
		if StringName(s._idle[i]["truck"]) == idle.id:
			s.idle_table.row_selected.emit(i, s._idle[i])
	assert_gt(s._offers.size(), 0, "the selected truck's board is listed")
	var t1: int = Time.get_ticks_usec()
	s.refresh()
	var ms2: float = float(Time.get_ticks_usec() - t1) / 1000.0
	gut.p("business screen dispatch (truck selected, %d offers) refresh: %.2f ms" % [s._offers.size(), ms2])
	assert_lt(ms2, 16.0, "dispatch tab with estimates within a frame")


func test_dispatch_tab_sends_an_idle_truck_on_a_board_load() -> void:
	var w: SimWorld = FleetFixture.company()
	var t: FleetTruck = FleetFixture.add_truck(w, &"lp1109", &"dharashiv")
	var d: Driver = FleetFixture.add_driver(w, t, 6)
	SimHost.replace_world(w)
	var s: BusinessScreen = BusinessScreen.create()
	_host(s)
	await wait_process_frames(2)
	_select_tab(s, &"dispatch")
	assert_true(s.dispatch_panel.visible and not s.fleet_panel.visible, "dispatch tab shown")
	assert_eq(s._idle.size(), 1, "the idle truck with its driver is listed")
	assert_eq(s._offers.size(), 0, "no truck picked yet: no offers")
	s.dispatch_selected_button.pressed.emit()
	assert_true(toasts.has(&"BIZ_SELECT_FIRST"), "dispatch without a selection asks for one")
	s.idle_table.row_selected.emit(0, s._idle[0])
	assert_gt(s._offers.size(), 0, "selecting the truck opens its town board through the Sim")
	# A known-good load on the same board, so the dispatch itself is certain.
	var c: Contract = FleetFixture.contract(w, &"dharashiv", &"pune", 4000)
	((w.contracts.boards[&"dharashiv"] as Dictionary)["offers"] as Array).append(c)
	s.refresh()
	var at: int = -1
	for i: int in s._offers.size():
		assert_ne(String(s._offers[i]["verdict"]), "", "every offer has a verdict or reason")
		if StringName(s._offers[i]["id"]) == c.id:
			at = i
	assert_gt(at, -1, "the load is listed with its estimate")
	assert_true(bool(s._offers[at]["ok"]), "the truck can take it")
	s.offer_table.row_selected.emit(at, s._offers[at])
	s.dispatch_selected_button.pressed.emit()
	await wait_process_frames(2)
	var trip: FleetTrip = w.business.trip_for_truck(t.id)
	assert_not_null(trip, "DispatchContract ran through SimHost")
	assert_eq(trip.driver, d.id, "with the truck's driver")
	s.refresh()
	assert_eq(s._idle.size(), 0, "the truck left the idle list")


## Row id of the first row in `table` whose `field` equals `value`.
func _row_where(table: DataTable, field: String, value: Variant) -> int:
	for i: int in table.row_count():
		var src: int = table.source_index_at(i)
		if table._rows[src].get(field) == value:
			return src
	return -1


func test_staff_fleet_depot_and_loan_actions_run_through_simhost() -> void:
	var w: SimWorld = FleetFixture.company()
	var t1: FleetTruck = FleetFixture.add_truck(w, &"lp1109", &"dharashiv")
	var d1: Driver = FleetFixture.add_driver(w, t1, 6)
	var t2: FleetTruck = FleetFixture.add_truck(w, &"lp1109", &"dharashiv")   # no driver yet
	FleetFixture.staff_office(w, 10)
	SimHost.replace_world(w)
	var s: BusinessScreen = BusinessScreen.create()
	_host(s)
	await wait_process_frames(2)
	_select_tab(s, &"drivers")
	# Nothing selected: every staff action asks for a selection.
	toasts.clear()
	for b: LocButton in [s.raise_button, s.warn_button, s.fire_button, s.assign_button, s.train_button]:
		b.pressed.emit()
	assert_eq(toasts.count(&"BIZ_SELECT_FIRST"), 5, "staff actions need a selected driver")
	assert_eq(s.free_truck_table.row_count(), 1, "the driverless truck is offered for assignment")
	assert_gt(s.course_table.row_count(), 0, "training courses listed")
	var di: int = _row_where(s.driver_table, "id", d1.id)
	s.driver_table.row_selected.emit(di, s.driver_table._rows[di])
	var sal0: int = d1.salary_month_paise
	s.raise_button.pressed.emit()
	assert_gt(d1.salary_month_paise, sal0, "GiveRaise ran")
	s.warn_button.pressed.emit()
	assert_eq(d1.warnings, 1, "WarnDriver ran")
	# Selection survives a live refresh (kept by id, not row index).
	s.refresh()
	assert_eq(s.driver_table.selected_source_index, _row_where(s.driver_table, "id", d1.id), "driver still highlighted")
	s.free_truck_table.row_selected.emit(0, s.free_truck_table._rows[0])
	s.assign_button.pressed.emit()
	assert_eq(w.business.driver_for_truck(t2.id), d1, "AssignDriver moved the driver to the free truck")
	s.course_table.row_selected.emit(0, s.course_table._rows[0])
	s.train_button.pressed.emit()
	assert_ne(d1.training_course, &"", "TrainDriver started a course")
	# Fleet: sell the truck left without a driver.
	_select_tab(s, &"fleet")
	var ti: int = _row_where(s.fleet_table, "id", t1.id)
	s.fleet_table.row_selected.emit(ti, s.fleet_table._rows[ti])
	s.sell_button.pressed.emit()
	assert_null(w.fleet.truck(t1.id), "SellTruck ran")
	s.refresh()
	assert_eq(s.fleet_table.selected_source_index, -1, "a sold truck's selection is dropped")
	# Finance: a working-capital loan needs revenue history; with none the picker offers nothing.
	_select_tab(s, &"finance")
	s.take_loan_button.pressed.emit()
	assert_true(s.loan_picker.visible and s.loan_picker.confirm_button.disabled, "no revenue yet: no loan on offer")
	w.ledger.post(&"cash", &"freight_income", 300_000_000, &"test", w.clock.game_seconds, &"FIN_MEMO_STARTING_CAPITAL")
	s.take_loan_button.pressed.emit()
	s.loan_picker.max_button.pressed.emit()
	var loans0: int = w.fleet.loans.size()
	s.loan_picker.confirm_button.pressed.emit()
	assert_eq(w.fleet.loans.size(), loans0 + 1, "TakeLoan ran")
	s.refresh()
	var li: int = -1
	for i: int in s.loan_table._rows.size():
		if StringName(s.loan_table._rows[i]["kind"]) == &"working_capital":
			li = i
	s.loan_table.row_selected.emit(li, s.loan_table._rows[li])
	s.repay_button.pressed.emit()
	assert_eq(w.fleet.loans.size(), loans0, "RepayLoan ran")
	# Depots: lease, then close.
	_select_tab(s, &"depots")
	var pi: int = -1
	for j: int in s._depots.size():
		if bool(s._depots[j]["allowed"]) and not bool(s._depots[j]["mine"]):
			pi = j
			break
	var dep: StringName = StringName(s._depots[pi]["id"])
	s.depot_table.row_selected.emit(pi, s._depots[pi])
	s.lease_button.pressed.emit()
	assert_true(w.business.depots.has_depot(dep), "leased")
	s.close_depot_button.pressed.emit()
	assert_false(w.business.depots.has_depot(dep), "CloseDepot ran")
	assert_eq(w.ledger.trial_balance_difference(), 0, "books balance after every action")


# --- Stage 6 follow-up: overdraft card, alerts and the way out of arrears --------

func test_finance_tab_shows_the_overdraft_and_bank_notices() -> void:
	var w: SimWorld = SimHost.world
	w.ledger.post(&"cash", &"owner_equity", 50_000_000, &"test", w.clock.game_seconds, &"FIN_MEMO_STARTING_CAPITAL")
	w.profile.level = 10
	assert_true(w.execute(BusinessCommands.RegisterCompany.new()).ok)
	assert_true(w.execute(LedgerCommands.RecordExpense.new(&"food_rest", w.ledger.balance(&"cash"), &"test_drain")).ok)
	w.ledger.post(&"maintenance", &"cash", w.credit.limit_paise, &"test_drain", w.clock.game_seconds)
	w.credit.settle(w)
	for i: int in SimClock.DAYS_PER_MONTH * 3 + 1:
		w.tick(SimClock.SECONDS_PER_DAY)
	var l: TruckLoan = w.fleet.loan_for(w.fleet.original_truck)
	assert_true(w.fleet.repossession_held(l))
	var kinds: Array[String] = []
	for a: Dictionary in w.business.alerts:
		kinds.append(String(a["kind"]))
	assert_true(kinds.has("emi_missed") and kinds.has("repossession_held"), "the bank's notices are on the dashboard: %s" % [kinds])
	for a2: Dictionary in BusinessViews.dashboard(w)["alerts"]:
		var txt: String = LocaleService.text(StringName(a2["key"]), a2["args"])
		assert_ne(txt, String(a2["key"]), "alert text exists: %s" % a2["key"])
		assert_eq(txt.find("{"), -1, "every placeholder filled: %s" % txt)
	var s: BusinessScreen = BusinessScreen.create()
	_host(s)
	await wait_process_frames(2)
	_select_tab(s, &"finance")
	assert_gt(int(BusinessViews.balance_sheet(w)["overdraft"]), 0)
	var li: int = -1
	for i: int in s.loan_table._rows.size():
		if StringName(s.loan_table._rows[i]["id"]) == l.id:
			li = i
	s.loan_table.row_selected.emit(li, s.loan_table._rows[li])
	assert_true(s.restructure_button.visible and s.surrender_button.visible)
	s.restructure_button.pressed.emit()
	assert_true(s.confirm.visible)
	s.confirm.confirm_button.pressed.emit()
	assert_eq(l.missed, 0, "RestructureLoan ran")
	assert_eq(w.ledger.trial_balance_difference(), 0)
