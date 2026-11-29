class_name LedgerCard
extends PanelContainer
## Account balance + most recent postings. VM:
##   {account_key, balance:int, recent:Array[Dictionary(TransactionRow VM)]}

signal open_requested

const SCENE: String = "res://UI/Components/Business/ledger_card.tscn"

@export var title: LocLabel
@export var balance_label: LocLabel
@export var recent_box: VBoxContainer
@export var open_button: LocButton
@export var empty: EmptyState
var max_recent: int = 5


static func create(vm: Dictionary = {}) -> LedgerCard:
	var c: LedgerCard = Kit.instantiate(SCENE) as LedgerCard
	if not vm.is_empty():
		c.bind(vm)
	return c


func bind(vm: Dictionary) -> void:
	title.set_key(StringName(vm.get("account_key", &"FIN_ACCOUNT_CASH")))
	Kit.set_money(balance_label, int(vm.get("balance", 0)), false, true)
	for c: Node in recent_box.get_children():
		recent_box.remove_child(c)
		c.queue_free()
	var recent: Array = vm.get("recent", [])
	for i: int in mini(recent.size(), max_recent):
		recent_box.add_child(TransactionRow.create(recent[i]))
	empty.visible = recent.is_empty()


func recent_count() -> int:
	return recent_box.get_child_count()


func _on_open_pressed() -> void:
	open_requested.emit()
