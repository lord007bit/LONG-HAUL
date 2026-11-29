class_name RevenueExpenseSummary
extends PanelContainer
## Breakdown of income and expense by account with proportional bars.
## VM: {income:int, expense:int, lines:Array[{account_key, amount:int (signed)}]}

const SCENE: String = "res://UI/Components/Business/revenue_expense_summary.tscn"

@export var title: LocLabel
@export var lines_box: VBoxContainer
@export var ratio_meter: ProgressMeter


static func create(vm: Dictionary = {}) -> RevenueExpenseSummary:
	var c: RevenueExpenseSummary = Kit.instantiate(SCENE) as RevenueExpenseSummary
	if not vm.is_empty():
		c.bind(vm)
	return c


func bind(vm: Dictionary) -> void:
	var income: int = int(vm.get("income", 0))
	var expense: int = int(vm.get("expense", 0))
	var pct: float = 0.0 if income <= 0 else float(expense) * 100.0 / float(income)
	ratio_meter.set_value(minf(pct, 100.0), &"UI_COMMON_PERCENT_VALUE", {"value": int(round(pct))})
	for c: Node in lines_box.get_children():
		lines_box.remove_child(c)
		c.queue_free()
	for line: Dictionary in vm.get("lines", []):
		var row: KeyValueRow = KeyValueRow.create(StringName(line["account_key"]))
		row.set_money(int(line["amount"]))
		lines_box.add_child(row)


func line_count() -> int:
	return lines_box.get_child_count()
