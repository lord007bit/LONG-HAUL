class_name RevenueExpenseSummary
extends PanelContainer
## Breakdown of income and expense by account with proportional bars.
## VM: {income:int, expense:int, lines:Array[{account_key, amount:int (signed)}]}

var title: LocLabel
var lines_box: VBoxContainer
var ratio_meter: ProgressMeter


func _init(vm: Dictionary = {}) -> void:
	theme_type_variation = &"PanelCard"
	var v: VBoxContainer = Kit.vbox()
	add_child(v)
	title = LocLabel.new(&"FIN_BREAKDOWN_TITLE", {}, &"LabelHeading")
	v.add_child(title)
	ratio_meter = ProgressMeter.new(&"FIN_BREAKDOWN_EXPENSE_RATIO")
	ratio_meter.set_thresholds(80.0, 100.0, true)
	v.add_child(ratio_meter)
	lines_box = Kit.vbox(4)
	v.add_child(lines_box)
	if not vm.is_empty():
		bind(vm)


func bind(vm: Dictionary) -> void:
	var income: int = int(vm.get("income", 0))
	var expense: int = int(vm.get("expense", 0))
	var pct: float = 0.0 if income <= 0 else float(expense) * 100.0 / float(income)
	ratio_meter.set_value(minf(pct, 100.0), &"UI_COMMON_PERCENT_VALUE", {"value": int(round(pct))})
	for c: Node in lines_box.get_children():
		lines_box.remove_child(c)
		c.queue_free()
	for line: Dictionary in vm.get("lines", []):
		var row: KeyValueRow = KeyValueRow.new(StringName(line["account_key"]))
		row.set_money(int(line["amount"]))
		lines_box.add_child(row)


func line_count() -> int:
	return lines_box.get_child_count()
