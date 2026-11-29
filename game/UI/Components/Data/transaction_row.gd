class_name TransactionRow
extends PanelContainer
## One ledger posting for compact lists (LedgerCard). View-model keys:
##   {day:int, memo_key:StringName, account_key:StringName, amount:int(paise, signed)}

var day_label: LocLabel
var memo_label: LocLabel
var account_label: LocLabel
var amount_label: LocLabel


func _init(vm: Dictionary = {}) -> void:
	theme_type_variation = &"PanelInset"
	var h: HBoxContainer = Kit.hbox()
	add_child(h)
	day_label = LocLabel.new(&"", {}, &"LabelCaption")
	day_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	h.add_child(day_label)
	var mid: VBoxContainer = Kit.vbox(0)
	Kit.expand(mid)
	h.add_child(mid)
	memo_label = LocLabel.new()
	mid.add_child(memo_label)
	account_label = LocLabel.new(&"", {}, &"LabelCaption")
	mid.add_child(account_label)
	amount_label = Kit.money_label(0)
	h.add_child(amount_label)
	if not vm.is_empty():
		bind(vm)


func bind(vm: Dictionary) -> void:
	day_label.set_key(&"UI_COMMON_DAY_N", {"day": int(vm.get("day", 0))})
	memo_label.set_key(StringName(vm.get("memo_key", &"FIN_MEMO_UNSPECIFIED")))
	account_label.set_key(StringName(vm.get("account_key", &"FIN_ACCOUNT_CASH")))
	Kit.set_money(amount_label, int(vm.get("amount", 0)))
