class_name LedgerCard
extends PanelContainer
## Account balance + most recent postings. VM:
##   {account_key, balance:int, recent:Array[Dictionary(TransactionRow VM)]}

signal open_requested

var title: LocLabel
var balance_label: LocLabel
var recent_box: VBoxContainer
var open_button: LocButton
var empty: EmptyState
var max_recent: int = 5


func _init(vm: Dictionary = {}) -> void:
	theme_type_variation = &"PanelCard"
	var v: VBoxContainer = Kit.vbox()
	add_child(v)
	var head: HBoxContainer = Kit.hbox()
	v.add_child(head)
	title = LocLabel.new(&"FIN_ACCOUNT_CASH", {}, &"LabelHeading")
	Kit.expand(title)
	head.add_child(title)
	balance_label = Kit.money_label(0)
	balance_label.theme_type_variation = &"LabelTitle"
	head.add_child(balance_label)
	recent_box = Kit.vbox(4)
	v.add_child(recent_box)
	empty = EmptyState.new(&"FIN_LEDGER_EMPTY_TITLE", &"FIN_LEDGER_EMPTY_BODY")
	v.add_child(empty)
	open_button = LocButton.new(&"FIN_LEDGER_VIEW_ALL", &"ButtonSecondary")
	open_button.pressed.connect(func() -> void: open_requested.emit())
	v.add_child(open_button)
	if not vm.is_empty():
		bind(vm)


func bind(vm: Dictionary) -> void:
	title.set_key(StringName(vm.get("account_key", &"FIN_ACCOUNT_CASH")))
	Kit.set_money(balance_label, int(vm.get("balance", 0)))
	balance_label.theme_type_variation = &"LabelTitle"
	for c: Node in recent_box.get_children():
		recent_box.remove_child(c)
		c.queue_free()
	var recent: Array = vm.get("recent", [])
	for i: int in mini(recent.size(), max_recent):
		recent_box.add_child(TransactionRow.new(recent[i]))
	empty.visible = recent.is_empty()


func recent_count() -> int:
	return recent_box.get_child_count()
