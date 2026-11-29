class_name LedgerViews
extends RefCounted
## Builds immutable view-models from the Ledger for UI components
## (architecture §6.2 rule 4). Pure: no formatting, no tr().


## Signed amount of a posting from the perspective of one asset account.
static func signed_for(p: LedgerPosting, account: StringName) -> int:
	if p.debit_account == account:
		return p.amount_paise
	if p.credit_account == account:
		return -p.amount_paise
	return 0


## Rows for DataTable: one per posting, newest last.
static func posting_rows(ledger: Ledger, cash_account: StringName = &"cash") -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for p: LedgerPosting in ledger.postings():
		var other: StringName = p.credit_account if p.debit_account == cash_account else p.debit_account
		rows.append({
			"id": p.id,
			"day": p.timestamp / SimClock.SECONDS_PER_DAY,
			"memo_key": p.memo_key if p.memo_key != &"" else &"FIN_MEMO_UNSPECIFIED",
			"account_key": ledger.account_name_key(other),
			"account_type": int(ledger.account_type(other)),
			"amount": signed_for(p, cash_account),
			"truck": String(p.dims.get(&"truck", &"")),
		})
	return rows


static func account_card(ledger: Ledger, account: StringName, recent: int = 5) -> Dictionary:
	var rows: Array[Dictionary] = []
	var all: Array[LedgerPosting] = ledger.postings()
	var i: int = all.size() - 1
	while i >= 0 and rows.size() < recent:
		var p: LedgerPosting = all[i]
		var amt: int = signed_for(p, account)
		if amt != 0:
			var other: StringName = p.credit_account if p.debit_account == account else p.debit_account
			rows.append({"day": p.timestamp / SimClock.SECONDS_PER_DAY, "memo_key": p.memo_key if p.memo_key != &"" else &"FIN_MEMO_UNSPECIFIED",
				"account_key": ledger.account_name_key(other), "amount": amt})
		i -= 1
	return {"account_key": ledger.account_name_key(account), "balance": ledger.balance(account), "recent": rows}


static func summary(ledger: Ledger, from_ts: int, to_ts: int, period_key: StringName) -> Dictionary:
	var pl: Dictionary = ledger.profit_and_loss(from_ts, to_ts)
	return {"period_key": period_key, "income": pl["income"], "expense": pl["expense"], "profit": pl["profit"]}


static func breakdown(ledger: Ledger, from_ts: int, to_ts: int) -> Dictionary:
	var pl: Dictionary = ledger.profit_and_loss(from_ts, to_ts)
	var lines: Array[Dictionary] = []
	var ids: Array = (pl["by_account"] as Dictionary).keys()
	SimSort.by_text(ids)   # StringName sort() is pointer order
	for id: StringName in ids:
		var amt: int = pl["by_account"][id]
		var signed: int = amt if ledger.account_type(id) == Ledger.AccountType.INCOME else -amt
		lines.append({"account_key": ledger.account_name_key(id), "amount": signed})
	return {"income": pl["income"], "expense": pl["expense"], "lines": lines}


## Daily profit series for ReportChart over [first_day, last_day].
static func daily_profit(ledger: Ledger, first_day: int, last_day: int) -> PackedInt64Array:
	var out: PackedInt64Array = PackedInt64Array()
	for d: int in range(first_day, last_day + 1):
		var pl: Dictionary = ledger.profit_and_loss(d * SimClock.SECONDS_PER_DAY, (d + 1) * SimClock.SECONDS_PER_DAY)
		out.append(int(pl["profit"]))
	return out
