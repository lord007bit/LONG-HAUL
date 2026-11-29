class_name TransactionRow
extends PanelContainer
## One ledger posting for compact lists (LedgerCard). Scene: transaction_row.tscn.
## View-model keys: {day:int, memo_key:StringName, account_key:StringName, amount:int(paise, signed)}

const SCENE: String = "res://UI/Components/Data/transaction_row.tscn"

@export var day_label: LocLabel
@export var memo_label: LocLabel
@export var account_label: LocLabel
@export var amount_label: LocLabel


static func create(vm: Dictionary = {}) -> TransactionRow:
	var r: TransactionRow = Kit.instantiate(SCENE) as TransactionRow
	if not vm.is_empty():
		r.bind(vm)
	return r


func bind(vm: Dictionary) -> void:
	day_label.set_key(&"UI_COMMON_DAY_N", {"day": int(vm.get("day", 0))})
	memo_label.set_key(StringName(vm.get("memo_key", &"FIN_MEMO_UNSPECIFIED")))
	account_label.set_key(StringName(vm.get("account_key", &"FIN_ACCOUNT_CASH")))
	Kit.set_money(amount_label, int(vm.get("amount", 0)))
