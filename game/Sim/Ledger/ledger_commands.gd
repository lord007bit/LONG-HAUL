class_name LedgerCommands
extends RefCounted
## Typed commands that change money. Presentation sends these through SimHost;
## it never calls Ledger.post() directly.


class RecordExpense extends SimCommand:
	var account: StringName
	var amount_paise: int
	var cause_id: StringName
	var memo_key: StringName
	var dims: Dictionary
	var pay_from: StringName

	func _init(p_account: StringName, p_amount: int, p_cause: StringName, p_memo: StringName = &"",
			p_dims: Dictionary = {}, p_pay_from: StringName = &"cash") -> void:
		account = p_account
		amount_paise = p_amount
		cause_id = p_cause
		memo_key = p_memo
		dims = p_dims
		pay_from = p_pay_from

	func command_name() -> StringName:
		return &"RecordExpense"

	func apply(world: SimWorld) -> SimResult:
		if not world.ledger.has_account(account) or world.ledger.account_type(account) != Ledger.AccountType.EXPENSE:
			return SimResult.failure(&"ERR_LEDGER_NOT_EXPENSE_ACCOUNT", {"account": String(account)})
		if world.ledger.balance(pay_from) < amount_paise:
			return SimResult.failure(&"ERR_LEDGER_INSUFFICIENT_FUNDS", {"amount": {"money": amount_paise}})
		return world.ledger.post(account, pay_from, amount_paise, cause_id, world.clock.game_seconds, memo_key, dims)


class RecordIncome extends SimCommand:
	var account: StringName
	var amount_paise: int
	var cause_id: StringName
	var memo_key: StringName
	var dims: Dictionary
	var receive_to: StringName

	func _init(p_account: StringName, p_amount: int, p_cause: StringName, p_memo: StringName = &"",
			p_dims: Dictionary = {}, p_receive_to: StringName = &"cash") -> void:
		account = p_account
		amount_paise = p_amount
		cause_id = p_cause
		memo_key = p_memo
		dims = p_dims
		receive_to = p_receive_to

	func command_name() -> StringName:
		return &"RecordIncome"

	func apply(world: SimWorld) -> SimResult:
		if not world.ledger.has_account(account) or world.ledger.account_type(account) != Ledger.AccountType.INCOME:
			return SimResult.failure(&"ERR_LEDGER_NOT_INCOME_ACCOUNT", {"account": String(account)})
		return world.ledger.post(receive_to, account, amount_paise, cause_id, world.clock.game_seconds, memo_key, dims)


## Owner capital injection (career start money).
class InjectCapital extends SimCommand:
	var amount_paise: int

	func _init(p_amount: int) -> void:
		amount_paise = p_amount

	func command_name() -> StringName:
		return &"InjectCapital"

	func apply(world: SimWorld) -> SimResult:
		return world.ledger.post(&"cash", &"owner_equity", amount_paise, &"career_start", world.clock.game_seconds, &"FIN_MEMO_STARTING_CAPITAL")
