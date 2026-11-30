class_name DealerScreen
extends ScreenBase
## Dealership (ui-ux-plan §2 "Dealership"): new and used inventory, a 3D
## turntable of the selected truck, specs compared with your active truck, a
## finance calculator (down payment, tenure, EMI, fee, total interest),
## purchase, and trade-in of the active truck. Purchases and sales are
## confirmed in a ConfirmPanel showing the money consequences.
## Scene: dealer_screen.tscn; inventory rows, comparison rows, finance
## rows and dropdown items are runtime content.

const SCENE: String = "res://UI/Screens/dealer_screen.tscn"
const DEALER: StringName = &"dharashiv"
const COLUMNS: Array[Dictionary] = [
	{"id": &"name_key", "title_key": &"DLR_COL_MODEL", "kind": &"key", "ratio": 2.0},
	{"id": &"year", "title_key": &"DLR_COL_YEAR", "kind": &"int", "ratio": 0.6},
	{"id": &"km", "title_key": &"DLR_COL_KM", "kind": &"int", "ratio": 0.9},
	{"id": &"condition", "title_key": &"DLR_COL_CONDITION", "kind": &"int", "ratio": 0.7},
	{"id": &"price", "title_key": &"DLR_COL_PRICE", "kind": &"money", "ratio": 1.1},
]

@export var cash_label: LocLabel
@export var back_button: LocButton
@export var garage_button: LocButton
@export var tabs: TabNav
@export var table: DataTable
@export var preview: TruckPreview
@export var name_label: LocLabel
@export var role_label: LocLabel
@export var compare_rows: VBoxContainer
@export var tenure_drop: Dropdown
@export var down_slider: HSlider
@export var down_label: LocLabel
@export var finance_rows: VBoxContainer
@export var buy_button: LocButton
@export var sell_label: LocLabel
@export var sell_button: LocButton
@export var confirm: ConfirmPanel
var mode: StringName = &"used"
var selected: Dictionary = {}
var _pending: StringName = &""


static func create() -> DealerScreen:
	return Kit.instantiate(SCENE) as DealerScreen


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		table.set_columns(COLUMNS)


func _ready() -> void:
	FleetUi.ensure_career()
	var items: Array[Dictionary] = [{"id": &"0", "key": &"DLR_TENURE_CASH"}]
	for m: Variant in TruckCatalog.shared().finance()["tenures_months"]:
		items.append({"id": StringName(str(int(m))), "key": StringName("DLR_TENURE_%d" % int(m))})
	tenure_drop.set_items(items)
	tenure_drop.select_id(&"36")
	tabs.set_tabs([{"id": &"used", "key": &"DLR_TAB_USED"}, {"id": &"new", "key": &"DLR_TAB_NEW"}])
	SimHost.sim_event.connect(_on_sim_event)
	SimHost.command_failed.connect(_on_command_failed)
	refresh()


func _exit_tree() -> void:
	if SimHost.sim_event.is_connected(_on_sim_event):
		SimHost.sim_event.disconnect(_on_sim_event)
	if SimHost.command_failed.is_connected(_on_command_failed):
		SimHost.command_failed.disconnect(_on_command_failed)


func rows() -> Array[Dictionary]:
	var w: SimWorld = SimHost.world
	var cat: TruckCatalog = TruckCatalog.shared()
	if mode == &"new":
		return FleetViews.dealer_new_rows(cat, FleetPricing.year_at_day(w.clock.day()), w)
	return FleetViews.dealer_used_rows(w, cat, DEALER)


func refresh() -> void:
	var w: SimWorld = SimHost.world
	var cat: TruckCatalog = TruckCatalog.shared()
	cash_label.set_key(&"GAR_CASH", {"amount": {"money": FleetUi.cash(w)}})
	var r: Array[Dictionary] = rows()
	table.set_rows(r)
	if selected.is_empty() or not _still_listed(r):
		selected = r[0] if not r.is_empty() else {}
	var active: FleetTruck = w.fleet.active()
	var can_sell: bool = active != null and w.fleet.trucks.size() > 1
	sell_button.disabled = not can_sell
	if active != null:
		var value: int = active.market_value(cat, FleetPricing.year_at_day(w.clock.day()))
		sell_label.set_key(&"DLR_TRADE_IN_VALUE", {"plate": active.plate, "amount": {"money": FleetPricing.trade_in_price(cat, value)}})
	else:
		sell_label.set_key(&"GAR_NO_TRUCK")
	_show_selected()


func _still_listed(r: Array[Dictionary]) -> bool:
	for row: Dictionary in r:
		if row["model"] == selected.get("model") and int(row["listing"]) == int(selected.get("listing", -2)):
			return true
	return false


func _price() -> int:
	return int(selected.get("price", 0))


func _tenure() -> int:
	return String(tenure_drop.selected_id()).to_int()


func _down() -> int:
	return int(float(_price()) * down_slider.value / 100.0)


func _show_selected() -> void:
	FleetUi.clear(compare_rows)
	FleetUi.clear(finance_rows)
	buy_button.disabled = selected.is_empty()
	if selected.is_empty():
		name_label.set_key(&"DLR_NOTHING_SELECTED")
		role_label.set_key(&"DLR_SELECT_HINT")
		preview.show_spec(null, Color.WHITE)
		return
	var cat: TruckCatalog = TruckCatalog.shared()
	var model: StringName = StringName(selected["model"])
	name_label.set_key(StringName(selected["name_key"]))
	role_label.set_key(&"DLR_ROLE_YEAR_HELD" if bool(selected.get("story", false)) else &"DLR_ROLE_YEAR",
		{"role": StringName(selected["role_key"]), "year": int(selected["year"])})
	var spec: TruckSpec = cat.spec(model, 0.0, StringName(selected.get("body", "")) if String(selected.get("body", "")) != "" else &"none")
	spec.has_abs = int(selected["year"]) >= spec.abs_from_year
	preview.show_spec(spec, Color("c4623a"))
	# Compare with the active truck.
	var active: FleetTruck = SimHost.world.fleet.active()
	var mine: TruckSpec = active.build_spec(cat) if active != null else null
	var ours: Array[Dictionary] = FleetViews.spec_rows(cat, model, spec)
	var theirs: Array[Dictionary] = []
	if mine != null:
		theirs = FleetViews.spec_rows(cat, active.model, mine)
	for i: int in ours.size():
		var kv: KeyValueRow = KeyValueRow.create(StringName(ours[i]["label_key"]))
		if not theirs.is_empty():
			kv.set_value(&"DLR_COMPARE_VALUE", {"this": {"key": ours[i]["value_key"], "args": ours[i]["args"]},
				"yours": {"key": theirs[i]["value_key"], "args": theirs[i]["args"]}})
		else:
			kv.set_value(StringName(ours[i]["value_key"]), ours[i]["args"])
		compare_rows.add_child(kv)
	_update_finance()


func _update_finance() -> void:
	FleetUi.clear(finance_rows)
	if selected.is_empty():
		return
	var cat: TruckCatalog = TruckCatalog.shared()
	var used: bool = mode == &"used"
	var tenure: int = _tenure()
	var min_pct: float = 100.0 * float(cat.finance()["min_down_used" if used else "min_down_new"])
	down_slider.min_value = min_pct
	down_slider.editable = tenure > 0
	var q: Dictionary = FleetViews.finance_quote(cat, _price(), used, _down() if tenure > 0 else _price(), tenure, SimHost.world)
	down_label.set_key(&"DLR_DOWN_PAYMENT", {"amount": {"money": int(q["down"])}, "percent": roundi(down_slider.value) if tenure > 0 else 100})
	var rows_: Array[Dictionary] = [{"label_key": &"DLR_FIN_PRICE", "money": _price()}]
	if tenure > 0:
		rows_.append_array([
			{"label_key": &"DLR_FIN_LOAN", "money": int(q["principal"])},
			{"label_key": &"DLR_FIN_APR", "value_key": &"DLR_VALUE_APR", "args": {"value": "%.1f" % (float(q["apr_bp"]) / 100.0)}},
			{"label_key": &"DLR_FIN_EMI", "money": int(q["emi"])},
			{"label_key": &"DLR_FIN_EMI_DAY", "money": int(float(q["emi"]) * 12.0 / 365.0)},
			{"label_key": &"DLR_FIN_FEE", "money": int(q["fee"])},
			{"label_key": &"DLR_FIN_TOTAL_INTEREST", "money": int(q["total_interest"])},
			{"label_key": &"DLR_FIN_CASH_TODAY", "money": int(q["down"]) + int(q["fee"])},
		])
	FleetUi.add_rows(finance_rows, rows_)


func _on_tab_changed(_index: int, tab_id: StringName) -> void:
	mode = tab_id
	selected = {}
	refresh()


func _on_row_selected(_source_index: int, row: Dictionary) -> void:
	selected = row
	_show_selected()


func _on_tenure_changed(_id: StringName) -> void:
	_update_finance()


func _on_down_changed(_value: float) -> void:
	_update_finance()


func _on_buy_pressed() -> void:
	if selected.is_empty():
		return
	_pending = &"buy"
	confirm.title_key = &"DLR_CONFIRM_BUY_TITLE"
	confirm.body_key = &"DLR_CONFIRM_BUY_BODY"
	confirm.danger = false
	_fill_consequences([{"label_key": &"DLR_FIN_PRICE", "money": _price()},
		{"label_key": &"DLR_FIN_CASH_TODAY", "money": (_down() + FleetPricing.processing_fee(TruckCatalog.shared(), _price() - _down())) if _tenure() > 0 else _price()}])
	confirm.open()


func _on_sell_pressed() -> void:
	var w: SimWorld = SimHost.world
	var active: FleetTruck = w.fleet.active()
	if active == null:
		return
	_pending = &"sell"
	var cat: TruckCatalog = TruckCatalog.shared()
	confirm.title_key = &"DLR_CONFIRM_SELL_TITLE"
	confirm.body_key = &"DLR_CONFIRM_SELL_BODY"
	confirm.danger = true
	var l: TruckLoan = w.fleet.loan_for(active.id)
	_fill_consequences([{"label_key": &"GAR_OWN_TRADE_IN", "money": FleetPricing.trade_in_price(cat, active.market_value(cat, FleetPricing.year_at_day(w.clock.day())))},
		{"label_key": &"GAR_OWN_LOAN_OUTSTANDING", "money": l.payoff_paise() if l != null else 0}])
	confirm.open()


func _fill_consequences(rows_: Array[Dictionary]) -> void:
	FleetUi.clear(confirm.consequence_box)
	FleetUi.add_rows(confirm.consequence_box, rows_)


func _on_confirmed() -> void:
	match _pending:
		&"buy":
			var tenure: int = _tenure()
			var down: int = _down() if tenure > 0 else 0
			if mode == &"new":
				SimHost.execute(FleetCommands.BuyNewTruck.new(DEALER, StringName(selected["model"]), &"", &"", down, tenure))
			else:
				SimHost.execute(FleetCommands.BuyUsedTruck.new(DEALER, int(selected["listing"]), down, tenure))
		&"sell":
			SimHost.execute(FleetCommands.SellTruck.new(SimHost.world.fleet.active_truck))
	_pending = &""


func _on_cancelled() -> void:
	_pending = &""


func _on_garage_pressed() -> void:
	go(&"garage")


func _on_sim_event(e: SimEvent) -> void:
	var toast: Array = FleetUi.toast_for(e)
	if toast.is_empty():
		return
	selected = {}
	refresh()
	notify.emit(toast[0], toast[1], StatusBadge.Status.OK)


func _on_command_failed(key: StringName, args: Dictionary) -> void:
	notify.emit(key, args, StatusBadge.Status.ERROR)
