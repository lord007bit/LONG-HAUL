class_name FinancialSummaryCard
extends PanelContainer
## Income / expense / profit for a period. VM: {period_key, income, expense, profit} (paise).

var title: LocLabel
var income_row: KeyValueRow
var expense_row: KeyValueRow
var profit_row: KeyValueRow
var margin_badge: StatusBadge


func _init(vm: Dictionary = {}) -> void:
	theme_type_variation = &"PanelCard"
	var v: VBoxContainer = Kit.vbox()
	add_child(v)
	title = LocLabel.new(&"FIN_SUMMARY_TITLE", {}, &"LabelHeading")
	v.add_child(title)
	income_row = KeyValueRow.new(&"FIN_SUMMARY_INCOME")
	expense_row = KeyValueRow.new(&"FIN_SUMMARY_EXPENSE")
	profit_row = KeyValueRow.new(&"FIN_SUMMARY_PROFIT")
	for r: KeyValueRow in [income_row, expense_row, profit_row]:
		v.add_child(r)
	margin_badge = StatusBadge.new()
	v.add_child(margin_badge)
	if not vm.is_empty():
		bind(vm)


func bind(vm: Dictionary) -> void:
	title.set_key(StringName(vm.get("period_key", &"FIN_SUMMARY_TITLE")))
	var income: int = int(vm.get("income", 0))
	var profit: int = int(vm.get("profit", 0))
	income_row.set_money(income)
	expense_row.set_money(-int(vm.get("expense", 0)))
	profit_row.set_money(profit)
	if income <= 0:
		margin_badge.set_status(StatusBadge.Status.INFO, &"FIN_SUMMARY_NO_INCOME")
	else:
		var margin_bp: int = profit * 10000 / income
		var st: StatusBadge.Status = StatusBadge.Status.OK if margin_bp >= 1000 else (StatusBadge.Status.WARN if margin_bp >= 0 else StatusBadge.Status.ERROR)
		margin_badge.set_status(st, &"FIN_SUMMARY_MARGIN", {"percent": "%.1f" % (margin_bp / 100.0)})
