class_name FinancialSummaryCard
extends PanelContainer
## Income / expense / profit for a period. Scene: financial_summary_card.tscn.
## VM: {period_key, income, expense, profit} (paise).

const SCENE: String = "res://UI/Components/Data/financial_summary_card.tscn"

@export var title: LocLabel
@export var income_row: KeyValueRow
@export var expense_row: KeyValueRow
@export var profit_row: KeyValueRow
@export var margin_badge: StatusBadge


static func create(vm: Dictionary = {}) -> FinancialSummaryCard:
	var c: FinancialSummaryCard = Kit.instantiate(SCENE) as FinancialSummaryCard
	if not vm.is_empty():
		c.bind(vm)
	return c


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
