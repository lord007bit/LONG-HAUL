class_name LedgerPosting
extends RefCounted
## One immutable journal line: debit one account, credit another.

var id: int
var debit_account: StringName
var credit_account: StringName
var amount_paise: int
var cause_id: StringName
var timestamp: int
var memo_key: StringName
var dims: Dictionary


func _init(p_id: int = 0, p_debit: StringName = &"", p_credit: StringName = &"", p_amount: int = 0,
		p_cause: StringName = &"", p_ts: int = 0, p_memo: StringName = &"", p_dims: Dictionary = {}) -> void:
	id = p_id
	debit_account = p_debit
	credit_account = p_credit
	amount_paise = p_amount
	cause_id = p_cause
	timestamp = p_ts
	memo_key = p_memo
	dims = {}
	for k: Variant in p_dims.keys():
		dims[StringName(k)] = StringName(p_dims[k])


func matches(filter: Dictionary) -> bool:
	for k: Variant in filter.keys():
		if dims.get(StringName(k), &"") != StringName(filter[k]):
			return false
	return true


func serialize() -> Dictionary:
	var d: Dictionary = {}
	for k: StringName in dims.keys():
		d[String(k)] = String(dims[k])
	return {"id": id, "dr": String(debit_account), "cr": String(credit_account), "amt": amount_paise,
		"cause": String(cause_id), "ts": timestamp, "memo": String(memo_key), "dims": d}


static func deserialize(d: Dictionary) -> LedgerPosting:
	return LedgerPosting.new(int(d["id"]), StringName(d["dr"]), StringName(d["cr"]), int(d["amt"]),
		StringName(d["cause"]), int(d["ts"]), StringName(d.get("memo", "")), d.get("dims", {}))
