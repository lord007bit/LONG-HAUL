class_name BusinessScreen
extends ScreenBase
## Transport company screens (Stage 5, business-economy §9): dashboard,
## fleet, drivers/HR, dispatch, depots and finance, all built from the UI kit and bound to
## BusinessViews over SimHost. Every action is a BusinessCommand sent through
## SimHost.execute; nothing here edits Sim state.
## Scene: business_screen.tscn (layout, captions, buttons, table slots); the
## tab strip, table columns and all values are runtime content.

const SCENE: String = "res://UI/Screens/business_screen.tscn"
const TABS: Array[Dictionary] = [
	{"id": &"dashboard", "key": &"BIZ_TAB_DASHBOARD"}, {"id": &"fleet", "key": &"BIZ_TAB_FLEET"},
	{"id": &"drivers", "key": &"BIZ_TAB_DRIVERS"}, {"id": &"dispatch", "key": &"BIZ_TAB_DISPATCH"},
	{"id": &"depots", "key": &"BIZ_TAB_DEPOTS"},
	{"id": &"finance", "key": &"BIZ_TAB_FINANCE"},
]
const ALERT_COLUMNS: Array[Dictionary] = [
	{"id": &"day", "title_key": &"BIZ_COL_DAY", "kind": &"int", "ratio": 0.4},
	{"id": &"text", "title_key": &"BIZ_COL_EVENT", "kind": &"raw", "ratio": 3.0},
]
const FLEET_COLUMNS: Array[Dictionary] = [
	{"id": &"plate", "title_key": &"BIZ_COL_PLATE", "kind": &"raw", "ratio": 1.0},
	{"id": &"model_key", "title_key": &"BIZ_COL_MODEL", "kind": &"key", "ratio": 1.2},
	{"id": &"driver", "title_key": &"BIZ_COL_DRIVER", "kind": &"person", "ratio": 1.0},
	{"id": &"status_key", "title_key": &"BIZ_COL_STATUS", "kind": &"key", "ratio": 1.1},
	{"id": &"location_key", "title_key": &"BIZ_COL_LOCATION", "kind": &"key", "ratio": 0.9},
	{"id": &"condition", "title_key": &"BIZ_COL_CONDITION", "kind": &"int", "ratio": 0.6},
	{"id": &"progress", "title_key": &"BIZ_COL_PROGRESS", "kind": &"int", "ratio": 0.6},
	{"id": &"profit_30", "title_key": &"BIZ_COL_PROFIT_30", "kind": &"money", "ratio": 1.0},
]
const TRIP_COLUMNS: Array[Dictionary] = [
	{"id": &"plate", "title_key": &"BIZ_COL_PLATE", "kind": &"raw", "ratio": 1.0},
	{"id": &"driver", "title_key": &"BIZ_COL_DRIVER", "kind": &"person", "ratio": 1.0},
	{"id": &"from_key", "title_key": &"BIZ_COL_FROM", "kind": &"key", "ratio": 0.9},
	{"id": &"to_key", "title_key": &"BIZ_COL_TO", "kind": &"key", "ratio": 0.9},
	{"id": &"cargo_key", "title_key": &"BIZ_COL_CARGO", "kind": &"key", "ratio": 1.0},
	{"id": &"status_key", "title_key": &"BIZ_COL_STATUS", "kind": &"key", "ratio": 1.1},
	{"id": &"km", "title_key": &"BIZ_COL_KM", "kind": &"int", "ratio": 0.6},
	{"id": &"profit_est", "title_key": &"BIZ_COL_PROFIT_EST", "kind": &"money", "ratio": 1.0},
]
const DRIVER_COLUMNS: Array[Dictionary] = [
	{"id": &"name", "title_key": &"BIZ_COL_NAME", "kind": &"person", "ratio": 1.3},
	{"id": &"level", "title_key": &"BIZ_COL_LEVEL", "kind": &"int", "ratio": 0.5},
	{"id": &"stars", "title_key": &"BIZ_COL_STARS", "kind": &"int", "ratio": 0.5},
	{"id": &"morale", "title_key": &"BIZ_COL_MORALE", "kind": &"int", "ratio": 0.6},
	{"id": &"fatigue", "title_key": &"BIZ_COL_FATIGUE", "kind": &"int", "ratio": 0.6},
	{"id": &"status_key", "title_key": &"BIZ_COL_STATUS", "kind": &"key", "ratio": 0.9},
	{"id": &"truck", "title_key": &"BIZ_COL_PLATE", "kind": &"raw", "ratio": 1.0},
	{"id": &"salary", "title_key": &"BIZ_COL_SALARY", "kind": &"money", "ratio": 1.0},
]
const CANDIDATE_COLUMNS: Array[Dictionary] = [
	{"id": &"name", "title_key": &"BIZ_COL_NAME", "kind": &"person", "ratio": 1.3},
	{"id": &"age", "title_key": &"BIZ_COL_AGE", "kind": &"int", "ratio": 0.5},
	{"id": &"level", "title_key": &"BIZ_COL_LEVEL", "kind": &"int", "ratio": 0.5},
	{"id": &"stars", "title_key": &"BIZ_COL_STARS", "kind": &"int", "ratio": 0.5},
	{"id": &"expectation", "title_key": &"BIZ_COL_SALARY", "kind": &"money", "ratio": 1.0},
]
const IDLE_COLUMNS: Array[Dictionary] = [
	{"id": &"plate", "title_key": &"BIZ_COL_PLATE", "kind": &"raw", "ratio": 1.0},
	{"id": &"driver_name", "title_key": &"BIZ_COL_DRIVER", "kind": &"person", "ratio": 1.2},
	{"id": &"place_key", "title_key": &"BIZ_COL_LOCATION", "kind": &"key", "ratio": 1.0},
]
const OFFER_COLUMNS: Array[Dictionary] = [
	{"id": &"cargo_key", "title_key": &"BIZ_COL_CARGO", "kind": &"key", "ratio": 1.1},
	{"id": &"to_key", "title_key": &"BIZ_COL_TO", "kind": &"key", "ratio": 0.9},
	{"id": &"km", "title_key": &"BIZ_COL_KM", "kind": &"int", "ratio": 0.5},
	{"id": &"deadline_h", "title_key": &"BIZ_COL_DEADLINE_H", "kind": &"int", "ratio": 0.6},
	{"id": &"reward", "title_key": &"BIZ_COL_REWARD", "kind": &"money", "ratio": 0.9},
	{"id": &"profit", "title_key": &"BIZ_COL_PROFIT_EST", "kind": &"money", "ratio": 0.9},
	{"id": &"verdict", "title_key": &"BIZ_COL_VERDICT", "kind": &"raw", "ratio": 1.6},
]
const FREE_TRUCK_COLUMNS: Array[Dictionary] = [
	{"id": &"plate", "title_key": &"BIZ_COL_PLATE", "kind": &"raw", "ratio": 1.0},
	{"id": &"model_key", "title_key": &"BIZ_COL_MODEL", "kind": &"key", "ratio": 1.2},
	{"id": &"location_key", "title_key": &"BIZ_COL_LOCATION", "kind": &"key", "ratio": 1.0},
]
const COURSE_COLUMNS: Array[Dictionary] = [
	{"id": &"name_key", "title_key": &"BIZ_COL_COURSE", "kind": &"key", "ratio": 1.6},
	{"id": &"cost", "title_key": &"BIZ_COL_PRICE", "kind": &"money", "ratio": 1.0},
	{"id": &"days", "title_key": &"BIZ_COL_DAYS", "kind": &"int", "ratio": 0.5},
]
const DEPOT_COLUMNS: Array[Dictionary] = [
	{"id": &"name_key", "title_key": &"BIZ_COL_DEPOT", "kind": &"key", "ratio": 1.4},
	{"id": &"place_key", "title_key": &"BIZ_COL_LOCATION", "kind": &"key", "ratio": 0.9},
	{"id": &"state_key", "title_key": &"BIZ_COL_STATUS", "kind": &"key", "ratio": 0.8},
	{"id": &"price", "title_key": &"BIZ_COL_PRICE", "kind": &"money", "ratio": 1.0},
	{"id": &"lease_month", "title_key": &"BIZ_COL_LEASE", "kind": &"money", "ratio": 0.9},
	{"id": &"daily_cost", "title_key": &"BIZ_COL_DAILY_COST", "kind": &"money", "ratio": 0.9},
	{"id": &"profit_30", "title_key": &"BIZ_COL_PROFIT_30", "kind": &"money", "ratio": 1.0},
]
const PL_COLUMNS: Array[Dictionary] = [
	{"id": &"key", "title_key": &"BIZ_COL_ACCOUNT", "kind": &"key", "ratio": 2.0},
	{"id": &"amount", "title_key": &"BIZ_COL_AMOUNT", "kind": &"money", "ratio": 1.0},
]
const LOAN_COLUMNS: Array[Dictionary] = [
	{"id": &"label_text", "title_key": &"BIZ_COL_LOAN", "kind": &"raw", "ratio": 1.4},
	{"id": &"outstanding", "title_key": &"BIZ_COL_OUTSTANDING", "kind": &"money", "ratio": 1.0},
	{"id": &"emi", "title_key": &"BIZ_COL_EMI", "kind": &"money", "ratio": 0.9},
	{"id": &"tenure", "title_key": &"BIZ_COL_TENURE", "kind": &"int", "ratio": 0.6},
]
const INSURANCE_COLUMNS: Array[Dictionary] = [
	{"id": &"name_key", "title_key": &"BIZ_COL_POLICY", "kind": &"key", "ratio": 1.4},
	{"id": &"premium_year", "title_key": &"BIZ_COL_PREMIUM", "kind": &"money", "ratio": 1.0},
	{"id": &"deductible_pct", "title_key": &"BIZ_COL_DEDUCTIBLE", "kind": &"int", "ratio": 0.7},
	{"id": &"current_text", "title_key": &"BIZ_COL_CURRENT", "kind": &"raw", "ratio": 0.6},
]

@export var stage_label: LocLabel
@export var clock_label: LocLabel
@export var register_card: Control
@export var register_label: LocLabel
@export var register_button: LocButton
@export var tabs: TabNav
@export var loan_picker: LoanPicker
@export var dash_panel: Control
@export var stat_cash: StatCard
@export var stat_profit7: StatCard
@export var stat_profit30: StatCard
@export var stat_trucks: StatCard
@export var stat_drivers: StatCard
@export var stat_empty: StatCard
@export var stat_ontime: StatCard
@export var stat_utilisation: StatCard
@export var auto_button: LocButton
@export var policy_button: LocButton
@export var chart: ReportChart
@export var breakdown: RevenueExpenseSummary
@export var alerts_table: DataTable
@export var fleet_panel: Control
@export var fleet_table: DataTable
@export var trip_table: DataTable
@export var send_home_button: LocButton
@export var sell_button: LocButton
@export var drivers_panel: Control
@export var driver_table: DataTable
@export var candidates_label: LocLabel
@export var candidate_table: DataTable
@export var recruit_button: LocButton
@export var hire_button: LocButton
@export var raise_button: LocButton
@export var warn_button: LocButton
@export var fire_button: LocButton
@export var free_truck_table: DataTable
@export var assign_button: LocButton
@export var course_table: DataTable
@export var train_button: LocButton
@export var dispatch_panel: Control
@export var idle_table: DataTable
@export var offers_label: LocLabel
@export var offer_table: DataTable
@export var dispatch_selected_button: LocButton
@export var depots_panel: Control
@export var depot_table: DataTable
@export var lease_button: LocButton
@export var buy_button: LocButton
@export var dispatch_button: LocButton
@export var mortgage_button: LocButton
@export var close_depot_button: LocButton
@export var finance_panel: Control
@export var stat_assets: StatCard
@export var stat_loans: StatCard
@export var stat_equity: StatCard
@export var stat_tax: StatCard
@export var pl_table: DataTable
@export var loan_table: DataTable
@export var take_loan_button: LocButton
@export var repay_button: LocButton
@export var arrears_button: LocButton
@export var repay_info_label: LocLabel
@export var insurance_table: DataTable
@export var insurance_button: LocButton
## Stage 6 follow-up: the bank's cash-credit line and the way out of arrears
## (business-economy §11).
@export var stat_overdraft: StatCard
@export var restructure_button: LocButton
@export var surrender_button: LocButton
@export var confirm: ConfirmPanel
var _pending: StringName = &""
var _pending_id: StringName = &""

var tab: StringName = &"dashboard"
## Row lists of the tables whose rows carry actions (also read by tests).
var _candidates: Array[Dictionary] = []
var _depots: Array[Dictionary] = []
var _insurance: Array[Dictionary] = []
var _idle: Array[Dictionary] = []
var _offers: Array[Dictionary] = []
## Selected row id per table. Selections are kept by id, so a live refresh
## (every Sim event) does not lose what the player picked.
var _sel: Dictionary = {}


static func create() -> BusinessScreen:
	return Kit.instantiate(SCENE) as BusinessScreen


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		tabs.set_tabs(TABS)
		alerts_table.set_columns(ALERT_COLUMNS)
		fleet_table.set_columns(FLEET_COLUMNS)
		trip_table.set_columns(TRIP_COLUMNS)
		driver_table.set_columns(DRIVER_COLUMNS)
		candidate_table.set_columns(CANDIDATE_COLUMNS)
		free_truck_table.set_columns(FREE_TRUCK_COLUMNS)
		course_table.set_columns(COURSE_COLUMNS)
		depot_table.set_columns(DEPOT_COLUMNS)
		idle_table.set_columns(IDLE_COLUMNS)
		offer_table.set_columns(OFFER_COLUMNS)
		pl_table.set_columns(PL_COLUMNS)
		loan_table.set_columns(LOAN_COLUMNS)
		insurance_table.set_columns(INSURANCE_COLUMNS)
		for pair: Array in [[fleet_table, &"truck", "id"], [driver_table, &"driver", "id"], [candidate_table, &"candidate", "id"],
				[free_truck_table, &"free_truck", "id"], [course_table, &"course", "id"], [depot_table, &"depot", "id"],
				[offer_table, &"offer", "id"], [loan_table, &"loan", "id"], [insurance_table, &"insurance", "id"]]:
			(pair[0] as DataTable).row_selected.connect(_remember.bind(pair[1], pair[2]))
		idle_table.row_selected.connect(_on_idle_selected)
		loan_table.row_selected.connect(func(_i: int, _r: Dictionary) -> void: _show_payoff(SimHost.world))
		loan_picker.confirmed.connect(_on_loan_confirmed)


func _remember(_i: int, row: Dictionary, key: StringName, field: String) -> void:
	_sel[key] = StringName(row.get(field, ""))


## Fills a table and re-marks the remembered row (by id); forgets a row that
## has gone (sold truck, fired driver, repaid loan...).
func _fill(table: DataTable, key: StringName, rows: Array[Dictionary], field: String = "id") -> void:
	table.set_rows(rows)
	var want: StringName = _sel.get(key, &"")
	if want == &"":
		return
	for i: int in rows.size():
		if StringName(rows[i].get(field, "")) == want:
			table.mark_selected(i)
			return
	_sel.erase(key)


## The selected id for `key`, or &"" after asking the player to pick one.
func _picked(key: StringName) -> StringName:
	var id: StringName = _sel.get(key, &"")
	if id == &"":
		notify.emit(&"BIZ_SELECT_FIRST", {}, StatusBadge.Status.WARN)
	return id


## params.tab: open on that tab (e.g. "depots" from a depot yard).
func apply_params(params: Dictionary) -> void:
	var want: StringName = StringName(params.get("tab", ""))
	for i: int in TABS.size():
		if TABS[i]["id"] == want:
			tabs.select(i)


func _ready() -> void:
	FleetUi.ensure_career()
	SimHost.sim_event.connect(_on_sim_event)
	SimHost.command_failed.connect(_on_command_failed)
	refresh()


func _exit_tree() -> void:
	if SimHost.sim_event.is_connected(_on_sim_event):
		SimHost.sim_event.disconnect(_on_sim_event)
	if SimHost.command_failed.is_connected(_on_command_failed):
		SimHost.command_failed.disconnect(_on_command_failed)


## Where recruitment and the candidate list are: the active truck's town.
func _place() -> StringName:
	return FleetUi.truck_place()


func refresh() -> void:
	var w: SimWorld = SimHost.world
	var dash: Dictionary = BusinessViews.dashboard(w)
	clock_label.set_key(&"FMT_DAY_TIME", GameTimeFormat.day_time_args(w.clock.game_seconds))
	stage_label.set_key(StringName(dash["stage_key"]))
	var registered: bool = bool(dash["registered"])
	register_card.visible = not registered
	if not registered:
		var fee: int = int(BusinessData.shared().company()["registration_fee_inr"]) * 100
		register_label.set_key(&"BIZ_REGISTER_BODY", {"fee": {"money": fee},
			"level": int(BusinessData.shared().company()["registration_min_level"])})
	_show_tab()
	match tab:
		&"dashboard":
			_refresh_dashboard(w, dash)
		&"fleet":
			_fill(fleet_table, &"truck", BusinessViews.fleet_rows(w))
			trip_table.set_rows(BusinessViews.trip_rows(w))
		&"drivers":
			_refresh_drivers(w)
		&"dispatch":
			_refresh_dispatch(w)
		&"depots":
			_depots = BusinessViews.depot_rows(w)
			_fill(depot_table, &"depot", _depots)
		&"finance":
			_refresh_finance(w)


func _show_tab() -> void:
	dash_panel.visible = tab == &"dashboard"
	fleet_panel.visible = tab == &"fleet"
	drivers_panel.visible = tab == &"drivers"
	dispatch_panel.visible = tab == &"dispatch"
	depots_panel.visible = tab == &"depots"
	finance_panel.visible = tab == &"finance"


func _refresh_dashboard(w: SimWorld, dash: Dictionary) -> void:
	var k: Dictionary = dash["kpi"]
	stat_cash.set_stat(&"FMT_MONEY_VALUE", {"amount": {"money_compact": int(dash["cash"])}}, 0, true, false)
	stat_profit7.set_stat(&"FMT_MONEY_VALUE", {"amount": {"money_compact": int(dash["profit_7"])}}, 0, true, false)
	stat_profit30.set_stat(&"FMT_MONEY_VALUE", {"amount": {"money_compact": int(dash["profit_30"])}}, 0, true, false)
	stat_trucks.set_stat(&"BIZ_VALUE_OF", {"a": {"int": int(dash["on_trip"])}, "b": {"int": int(dash["trucks"])}}, 0, true, false)
	stat_drivers.set_stat(&"BIZ_VALUE_OF", {"a": {"int": int(dash["drivers"])}, "b": {"int": int(dash["capacity"])}}, 0, true, false)
	stat_empty.set_stat(&"UI_COMMON_PERCENT_VALUE", {"value": {"int": int(k["empty_pct"])}}, 0, false, false)
	stat_ontime.set_stat(&"UI_COMMON_PERCENT_VALUE", {"value": {"int": int(k["on_time_pct"])}}, 0, true, false)
	stat_utilisation.set_stat(&"UI_COMMON_PERCENT_VALUE", {"value": {"int": int(k["utilisation_pct"])}}, 0, true, false)
	auto_button.set_key(&"BIZ_AUTO_DISPATCH_ON" if bool(dash["auto_dispatch"]) else &"BIZ_AUTO_DISPATCH_OFF")
	policy_button.set_key(&"BIZ_HOURS_POLICY", {"policy": StringName(dash["policy_key"])})
	chart.set_series(BusinessViews.profit_series(w, 30))
	var end_ts: int = w.clock.game_seconds + 1
	breakdown.bind(LedgerViews.breakdown(w.ledger, maxi(0, end_ts - 30 * SimClock.SECONDS_PER_DAY), end_ts))
	var rows: Array[Dictionary] = []
	for a: Variant in dash["alerts"]:
		var al: Dictionary = a
		rows.append({"day": int(al["at"]) / SimClock.SECONDS_PER_DAY + 1, "text": LocaleService.text(StringName(al["key"]), al["args"])})
	alerts_table.set_rows(rows)


func _refresh_drivers(w: SimWorld) -> void:
	_fill(driver_table, &"driver", BusinessViews.driver_rows(w))
	_candidates = BusinessViews.candidate_rows(w, _place())
	_fill(candidate_table, &"candidate", _candidates)
	candidates_label.set_key(&"BIZ_CAPTION_CANDIDATES", {"place": BusinessViews.place_key(_place())})
	# Trucks a driver can be assigned to: company trucks without a driver
	# (the owner's own truck is driven by the player).
	var free: Array[Dictionary] = []
	for r: Dictionary in BusinessViews.fleet_rows(w):
		if StringName(r["driver_id"]) == &"" and not bool(r["owner"]):
			free.append(r)
	_fill(free_truck_table, &"free_truck", free)
	_fill(course_table, &"course", BusinessViews.course_rows(w))


## Manual dispatch (business-economy §6): an idle truck + driver, the
## offers on its town's board with the dispatch estimate, and the verdict
## (or the reason it cannot take the job).
func _refresh_dispatch(w: SimWorld) -> void:
	_idle = BusinessViews.dispatchable(w)
	_fill(idle_table, &"idle", _idle, "truck")
	var row: Dictionary = {}
	for r: Dictionary in _idle:
		if StringName(r["truck"]) == _sel.get(&"idle", &""):
			row = r
	_offers = []
	if row.is_empty():
		_sel.erase(&"offer")
		offers_label.set_key(&"BIZ_CAPTION_OFFERS_PICK")
		offer_table.set_rows(_offers)
		return
	offers_label.set_key(&"BIZ_CAPTION_OFFERS", {"place": StringName(row["place_key"]), "truck": String(row["plate"])})
	for o: Dictionary in BusinessViews.dispatch_offers(w, StringName(row["place"]), StringName(row["truck"]), StringName(row["driver"])):
		var r2: Dictionary = o.duplicate()
		if bool(o["ok"]):
			r2["verdict"] = LocaleService.text(&"BIZ_DISPATCH_ON_TIME" if bool(o["on_time"]) else &"BIZ_DISPATCH_LATE",
				{"hours": {"int": roundi(float(o["hours"]))}})
		else:
			r2["verdict"] = LocaleService.text(StringName(o["reason_key"]), o["reason_args"])
		_offers.append(r2)
	_fill(offer_table, &"offer", _offers)


func _on_idle_selected(_i: int, row: Dictionary) -> void:
	_sel[&"idle"] = StringName(row["truck"])
	_sel.erase(&"offer")
	# The truck's town board is opened through the Sim (OpenJobBoard), then listed.
	SimHost.execute(ContractCommands.OpenJobBoard.new(StringName(row["place"])))
	_refresh_dispatch(SimHost.world)


func _on_dispatch_pressed() -> void:
	var truck: StringName = _sel.get(&"idle", &"")
	var offer: StringName = _sel.get(&"offer", &"")
	var driver: StringName = &""
	for r: Dictionary in _idle:
		if StringName(r["truck"]) == truck:
			driver = StringName(r["driver"])
	if driver == &"" or offer == &"":
		notify.emit(&"BIZ_SELECT_FIRST", {}, StatusBadge.Status.WARN)
		return
	SimHost.execute(BusinessCommands.DispatchContract.new(offer, truck, driver))


func _refresh_finance(w: SimWorld) -> void:
	var bs: Dictionary = BusinessViews.balance_sheet(w)
	stat_assets.set_stat(&"FMT_MONEY_VALUE", {"amount": {"money_compact": int(bs["assets"])}}, 0, true, false)
	stat_loans.set_stat(&"FMT_MONEY_VALUE", {"amount": {"money_compact": int(bs["loans"])}}, 0, false, false)
	stat_overdraft.set_stat(&"BIZ_OVERDRAFT_OF_LIMIT", {"drawn": {"money_compact": int(bs["overdraft"])},
		"limit": {"money_compact": w.credit.limit_paise}}, 0, false, false)
	stat_equity.set_stat(&"FMT_MONEY_VALUE", {"amount": {"money_compact": int(bs["equity"])}}, 0, true, false)
	stat_tax.set_stat(&"FMT_MONEY_VALUE", {"amount": {"money_compact": int(BusinessViews.tax_view(w)["estimate"])}}, 0, false, false)
	pl_table.set_rows((BusinessViews.pl_rows(w, 30)["rows"] as Array[Dictionary]))
	var loans: Array[Dictionary] = []
	for l: Dictionary in BusinessViews.loan_rows(w):
		var row: Dictionary = l.duplicate()
		var label: String = LocaleService.resolve_arg(l["label"])
		row["label_text"] = label + (" · " + String(l["truck"]) if String(l["truck"]) != "" else "")
		loans.append(row)
	_fill(loan_table, &"loan", loans)
	_show_payoff(w)
	_insurance = []
	for r: Dictionary in BusinessViews.insurance_rows(w):
		var row2: Dictionary = r.duplicate()
		row2["current_text"] = LocaleService.text(&"BIZ_CURRENT_MARK") if bool(r["current"]) else ""
		_insurance.append(row2)
	_fill(insurance_table, &"insurance", _insurance)


# --- actions (all through SimHost) ---------------------------------------------

func _on_tab_changed(_i: int, id: StringName) -> void:
	tab = id
	if is_inside_tree():   # set_tabs selects the first tab while instantiating
		refresh()


func _on_register_pressed() -> void:
	SimHost.execute(BusinessCommands.RegisterCompany.new())


func _on_auto_dispatch_pressed() -> void:
	SimHost.execute(BusinessCommands.SetDispatchRules.new(not SimHost.world.business.auto_dispatch))


## Cycles the company hours policy (legal -> extended -> push -> legal).
func _on_policy_pressed() -> void:
	var ids: Array[StringName] = BusinessData.shared().policy_ids()
	var i: int = ids.find(SimHost.world.business.hours_policy)
	SimHost.execute(BusinessCommands.SetHoursPolicy.new(ids[(i + 1) % ids.size()]))


func _on_recruit_pressed() -> void:
	SimHost.execute(BusinessCommands.OpenRecruitment.new(_place()))


func _on_hire_pressed() -> void:
	var id: StringName = _picked(&"candidate")
	if id != &"":
		SimHost.execute(BusinessCommands.HireDriver.new(_place(), id))


func _on_raise_pressed() -> void:
	var id: StringName = _picked(&"driver")
	if id != &"":
		SimHost.execute(BusinessCommands.GiveRaise.new(id))


func _on_warn_pressed() -> void:
	var id: StringName = _picked(&"driver")
	if id != &"":
		SimHost.execute(BusinessCommands.WarnDriver.new(id))


func _on_fire_pressed() -> void:
	var id: StringName = _picked(&"driver")
	if id != &"":
		SimHost.execute(BusinessCommands.FireDriver.new(id))


func _on_assign_pressed() -> void:
	var d: StringName = _picked(&"driver")
	var t: StringName = _picked(&"free_truck") if d != &"" else &""
	if t != &"":
		SimHost.execute(BusinessCommands.AssignDriver.new(d, t))


func _on_train_pressed() -> void:
	var d: StringName = _picked(&"driver")
	var c: StringName = _picked(&"course") if d != &"" else &""
	if c != &"":
		SimHost.execute(BusinessCommands.TrainDriver.new(d, c))


## Sends the selected truck (with its driver) to its home depot, or to the
## home yard when its driver has no depot.
func _on_send_home_pressed() -> void:
	var id: StringName = _picked(&"truck")
	if id == &"":
		return
	var w: SimWorld = SimHost.world
	var d: Driver = w.business.driver_for_truck(id)
	var home: StringName = FleetSim.home_place(w, d) if d != null else &""
	SimHost.execute(BusinessCommands.SendTruck.new(id, home if home != &"" else FleetState.DEALERS[0]))


func _on_sell_pressed() -> void:
	var id: StringName = _picked(&"truck")
	if id != &"":
		SimHost.execute(FleetCommands.SellTruck.new(id))


func _on_lease_pressed() -> void:
	var id: StringName = _picked(&"depot")
	if id != &"":
		SimHost.execute(BusinessCommands.AcquireDepot.new(id, false))


func _on_buy_pressed() -> void:
	var id: StringName = _picked(&"depot")
	if id != &"":
		SimHost.execute(BusinessCommands.AcquireDepot.new(id, true))


func _on_dispatch_module_pressed() -> void:
	var id: StringName = _picked(&"depot")
	if id != &"":
		SimHost.execute(BusinessCommands.BuildDepotModule.new(id, &"dispatch"))


func _on_close_depot_pressed() -> void:
	var id: StringName = _picked(&"depot")
	if id != &"":
		SimHost.execute(BusinessCommands.CloseDepot.new(id))


## Early payoff quote for the selected loan: today's payoff and the future
## interest it waives.
func _show_payoff(w: SimWorld) -> void:
	var l: TruckLoan = w.fleet.loans.get(_sel.get(&"loan", &""))
	arrears_button.visible = l != null and l.arrears_paise > 0
	restructure_button.visible = l != null and l.missed > 0
	surrender_button.visible = l != null and l.truck_id != &"" and w.fleet.repossession_held(l)
	if l != null and l.arrears_paise > 0:
		arrears_button.set_key(&"GAR_PAY_ARREARS", {"amount": {"money": l.arrears_paise}})
	if l == null:
		repay_info_label.set_key(&"BIZ_LOAN_SELECT_TO_REPAY")
		return
	var pq: Dictionary = BusinessLoans.payoff_quote(l)
	repay_info_label.set_key(&"BIZ_LOAN_PAYOFF_QUOTE", {"payoff": {"money": int(pq["payoff"])},
		"saved": {"money": int(pq["interest_saved"])}, "months": {"int": int(pq["months_left"])}})


func _on_take_loan_pressed() -> void:
	loan_picker.open(SimHost.world, &"working_capital")


func _on_mortgage_pressed() -> void:
	var id: StringName = _picked(&"depot")
	if id != &"":
		loan_picker.open(SimHost.world, &"depot", id)


func _on_loan_confirmed(kind: StringName, amount: int, tenure: int, depot_id: StringName) -> void:
	SimHost.execute(BusinessCommands.TakeLoan.new(kind, amount, tenure, depot_id))


func _on_repay_pressed() -> void:
	var id: StringName = _picked(&"loan")
	if id != &"":
		SimHost.execute(BusinessCommands.RepayLoan.new(id))


func _on_arrears_pressed() -> void:
	var id: StringName = _picked(&"loan")
	if id != &"":
		SimHost.execute(FleetCommands.PayArrears.new(id))


func _on_restructure_pressed() -> void:
	var w: SimWorld = SimHost.world
	var l: TruckLoan = w.fleet.loans.get(_picked(&"loan"))
	if l == null:
		return
	_pending = &"restructure"
	_pending_id = l.id
	confirm.title_key = &"GAR_CONFIRM_RESTRUCTURE_TITLE"
	confirm.body_key = &"GAR_CONFIRM_RESTRUCTURE_BODY"
	confirm.danger = false
	FleetUi.clear(confirm.consequence_box)
	FleetUi.add_rows(confirm.consequence_box, FleetViews.restructure_rows(w, l))
	confirm.open()


func _on_surrender_pressed() -> void:
	var w: SimWorld = SimHost.world
	var l: TruckLoan = w.fleet.loans.get(_picked(&"loan"))
	if l == null or l.truck_id == &"":
		return
	_pending = &"surrender"
	_pending_id = l.truck_id
	confirm.title_key = &"GAR_CONFIRM_SURRENDER_TITLE"
	confirm.body_key = &"GAR_CONFIRM_SURRENDER_BODY"
	confirm.danger = true
	FleetUi.clear(confirm.consequence_box)
	FleetUi.add_rows(confirm.consequence_box, [{"label_key": &"GAR_OWN_LOAN_OUTSTANDING", "money": l.payoff_paise()},
		{"label_key": &"GAR_SURRENDER_YOU_RECEIVE", "money": 0}])
	confirm.open()


func _on_confirmed() -> void:
	match _pending:
		&"restructure":
			SimHost.execute(FleetCommands.RestructureLoan.new(_pending_id))
		&"surrender":
			SimHost.execute(FleetCommands.SurrenderTruck.new(_pending_id))
	_pending = &""


func _on_insurance_pressed() -> void:
	var id: StringName = _picked(&"insurance")
	if id != &"":
		SimHost.execute(BusinessCommands.SetInsurance.new(id))


func _on_sim_event(_e: SimEvent) -> void:
	queue_refresh()


func _on_command_failed(key: StringName, args: Dictionary) -> void:
	notify.emit(key, args, StatusBadge.Status.ERROR)
