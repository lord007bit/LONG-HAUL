class_name LedgerScreen
extends ScreenBase
## Ledger prototype (ui-ux-plan §5.3), driven by the real Sim/Ledger through
## SimHost. If no career is active, a seeded fixture career is created so the
## screen always shows real ledger data (never mock numbers).
## Scene: ledger_screen.tscn (layout, captions, cards, button wiring); table
## columns, filter chips and all values are runtime content.

const FIXTURE_SEED: int = 20261129
const SCENE: String = "res://UI/Screens/ledger_screen.tscn"
const COLUMNS: Array[Dictionary] = [
	{"id": &"day", "title_key": &"FIN_COL_DAY", "kind": &"int", "ratio": 0.5},
	{"id": &"memo_key", "title_key": &"FIN_COL_DESCRIPTION", "kind": &"key", "ratio": 2.0},
	{"id": &"account_key", "title_key": &"FIN_COL_ACCOUNT", "kind": &"key", "ratio": 1.3},
	{"id": &"amount", "title_key": &"FIN_COL_AMOUNT", "kind": &"money", "ratio": 1.0},
]

@export var summary: FinancialSummaryCard
@export var cash_card: LedgerCard
@export var breakdown: RevenueExpenseSummary
@export var chart: ReportChart
@export var filters: FilterBar
@export var table: DataTable
@export var fuel_button: LocButton
@export var income_button: LocButton
@export var back_button: LocButton
@export var reconcile_badge: StatusBadge
@export var clock_label: LocLabel


static func create() -> LedgerScreen:
	return Kit.instantiate(SCENE) as LedgerScreen


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		filters.add_chip(&"income", &"FIN_FILTER_INCOME")
		filters.add_chip(&"expense", &"FIN_FILTER_EXPENSE")
		table.set_columns(COLUMNS)


func _ready() -> void:
	if not SimHost.has_world():
		var w: SimWorld = SimWorld.new(FIXTURE_SEED, 6 * SimClock.SECONDS_PER_HOUR)
		LedgerFixture.populate(w, 30)
		SimHost.replace_world(w)
	SimHost.sim_event.connect(_on_sim_event)
	SimHost.command_failed.connect(_on_command_failed)
	refresh()


func _exit_tree() -> void:
	if SimHost.sim_event.is_connected(_on_sim_event):
		SimHost.sim_event.disconnect(_on_sim_event)
	if SimHost.command_failed.is_connected(_on_command_failed):
		SimHost.command_failed.disconnect(_on_command_failed)


func refresh() -> void:
	var w: SimWorld = SimHost.world
	var l: Ledger = w.ledger
	var end_ts: int = w.clock.game_seconds + 1
	clock_label.set_key(&"FMT_DAY_TIME", GameTimeFormat.day_time_args(w.clock.game_seconds))
	var start_ts: int = maxi(0, end_ts - 30 * SimClock.SECONDS_PER_DAY)
	summary.bind(LedgerViews.summary(l, start_ts, end_ts, &"FIN_SUMMARY_LAST_30_DAYS"))
	cash_card.bind(LedgerViews.account_card(l, &"cash"))
	breakdown.bind(LedgerViews.breakdown(l, start_ts, end_ts))
	chart.set_series(LedgerViews.daily_profit(l, start_ts / SimClock.SECONDS_PER_DAY, w.clock.day()))
	table.set_rows(LedgerViews.posting_rows(l))
	_on_filters_changed(filters.state())
	var ok: bool = l.trial_balance_difference() == 0 and l.reconcile().is_empty()
	reconcile_badge.set_status(StatusBadge.Status.OK if ok else StatusBadge.Status.ERROR, &"FIN_RECONCILED" if ok else &"FIN_NOT_RECONCILED")


func _on_filters_changed(state: Dictionary) -> void:
	var chips: Array = state.get("chips", [])
	var q: String = String(state.get("query", "")).to_lower()
	var want_income: bool = chips.has(&"income")
	var want_expense: bool = chips.has(&"expense")
	table.set_filter(func(row: Dictionary) -> bool:
		var t: int = int(row["account_type"])
		if want_income != want_expense:
			if want_income and t != Ledger.AccountType.INCOME:
				return false
			if want_expense and t != Ledger.AccountType.EXPENSE:
				return false
		if q.is_empty():
			return true
		return LocaleService.text(StringName(row["memo_key"])).to_lower().contains(q) \
			or LocaleService.text(StringName(row["account_key"])).to_lower().contains(q))


func _on_fuel_pressed() -> void:
	# 100 L at ₹97.83/L (research-log fact) as a real ledger command.
	SimHost.execute(LedgerCommands.RecordExpense.new(&"fuel", Money.mul_ratio(Money.rupees(100), 9783, 100), &"manual_fuel", &"FIN_MEMO_DIESEL", {"truck": &"veh_0001"}))


func _on_income_pressed() -> void:
	SimHost.execute(LedgerCommands.RecordIncome.new(&"freight_income", Money.rupees(18500), &"manual_freight", &"FIN_MEMO_FREIGHT_PAYMENT", {"truck": &"veh_0001"}))


func _on_sim_event(e: SimEvent) -> void:
	if e.type == &"ledger_posted":
		refresh()
		notify.emit(&"FIN_TOAST_POSTED", {"amount": {"money": int(e.payload["amount"])}}, StatusBadge.Status.OK)


func _on_command_failed(key: StringName, args: Dictionary) -> void:
	notify.emit(key, args, StatusBadge.Status.ERROR)
