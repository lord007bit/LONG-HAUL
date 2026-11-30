class_name Ledger
extends RefCounted
## Double-entry ledger in integer paise (architecture §6.3 C, business-economy §1:
## "every rupee has a cause"). Each posting debits one account and credits
## another with the same amount, so the sum of debits always equals the sum of
## credits. Balances are never edited directly.

enum AccountType { ASSET, LIABILITY, EQUITY, INCOME, EXPENSE }

## Standard chart of accounts. Names are String IDs for display.
const DEFAULT_ACCOUNTS: Array[Dictionary] = [
	{"id": &"cash", "type": AccountType.ASSET, "name_key": &"FIN_ACCOUNT_CASH"},
	{"id": &"bank", "type": AccountType.ASSET, "name_key": &"FIN_ACCOUNT_BANK"},
	{"id": &"vehicles", "type": AccountType.ASSET, "name_key": &"FIN_ACCOUNT_VEHICLES"},
	{"id": &"receivables", "type": AccountType.ASSET, "name_key": &"FIN_ACCOUNT_RECEIVABLES"},
	{"id": &"loans", "type": AccountType.LIABILITY, "name_key": &"FIN_ACCOUNT_LOANS"},
	{"id": &"owner_equity", "type": AccountType.EQUITY, "name_key": &"FIN_ACCOUNT_OWNER_EQUITY"},
	{"id": &"freight_income", "type": AccountType.INCOME, "name_key": &"FIN_ACCOUNT_FREIGHT_INCOME"},
	{"id": &"fuel", "type": AccountType.EXPENSE, "name_key": &"FIN_ACCOUNT_FUEL"},
	{"id": &"tolls", "type": AccountType.EXPENSE, "name_key": &"FIN_ACCOUNT_TOLLS"},
	{"id": &"maintenance", "type": AccountType.EXPENSE, "name_key": &"FIN_ACCOUNT_MAINTENANCE"},
	{"id": &"salaries", "type": AccountType.EXPENSE, "name_key": &"FIN_ACCOUNT_SALARIES"},
	{"id": &"interest", "type": AccountType.EXPENSE, "name_key": &"FIN_ACCOUNT_INTEREST"},
	{"id": &"food_rest", "type": AccountType.EXPENSE, "name_key": &"FIN_ACCOUNT_FOOD_REST"},
	{"id": &"fines", "type": AccountType.EXPENSE, "name_key": &"FIN_ACCOUNT_FINES"},
	{"id": &"insurance", "type": AccountType.EXPENSE, "name_key": &"FIN_ACCOUNT_INSURANCE"},
	# Stage 3: truck ownership.
	{"id": &"depreciation", "type": AccountType.EXPENSE, "name_key": &"FIN_ACCOUNT_DEPRECIATION"},
	{"id": &"customisation", "type": AccountType.EXPENSE, "name_key": &"FIN_ACCOUNT_CUSTOMISATION"},
	{"id": &"asset_disposal", "type": AccountType.EXPENSE, "name_key": &"FIN_ACCOUNT_ASSET_DISPOSAL"},
	# Stage 5: the company (depots, storage, claims, tax, training, fees).
	{"id": &"depot_property", "type": AccountType.ASSET, "name_key": &"FIN_ACCOUNT_DEPOT_PROPERTY"},
	{"id": &"storage_income", "type": AccountType.INCOME, "name_key": &"FIN_ACCOUNT_STORAGE_INCOME"},
	{"id": &"insurance_claims", "type": AccountType.INCOME, "name_key": &"FIN_ACCOUNT_INSURANCE_CLAIMS"},
	{"id": &"depot_costs", "type": AccountType.EXPENSE, "name_key": &"FIN_ACCOUNT_DEPOT_COSTS"},
	{"id": &"training", "type": AccountType.EXPENSE, "name_key": &"FIN_ACCOUNT_TRAINING"},
	{"id": &"fees", "type": AccountType.EXPENSE, "name_key": &"FIN_ACCOUNT_FEES"},
	{"id": &"business_tax", "type": AccountType.EXPENSE, "name_key": &"FIN_ACCOUNT_BUSINESS_TAX"},
	# Stage 6 follow-up: the bank's cash-credit line (CreditLine).
	{"id": &"overdraft", "type": AccountType.LIABILITY, "name_key": &"FIN_ACCOUNT_OVERDRAFT"},
]

const DIMENSIONS: Array[StringName] = [&"truck", &"driver", &"customer", &"depot"]

var _accounts: Dictionary = {}     # StringName id -> {type, name_key}
var _balances: Dictionary = {}     # StringName id -> int (debit-positive raw balance)
## Derived index for reports (never serialised; rebuilt by replay):
## key "" (all) or "dim=value" -> {day:int -> {account -> signed P&L paise}}.
## Income is stored positive, expenses positive; asset/liability moves are
## kept under "cash" flow keys for the cash-flow report.
var _daily: Dictionary = {}
var _postings: Array[LedgerPosting] = []
var _next_id: int = 1


func _init(with_default_accounts: bool = true) -> void:
	if with_default_accounts:
		for a: Dictionary in DEFAULT_ACCOUNTS:
			add_account(a["id"], a["type"], a["name_key"])


func add_account(id: StringName, type: AccountType, name_key: StringName) -> bool:
	if _accounts.has(id):
		return false
	_accounts[id] = {"type": type, "name_key": name_key}
	_balances[id] = 0
	return true


func has_account(id: StringName) -> bool:
	return _accounts.has(id)


func account_type(id: StringName) -> AccountType:
	return _accounts[id]["type"]


func account_name_key(id: StringName) -> StringName:
	return _accounts[id]["name_key"]


func account_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for k: StringName in _accounts.keys():
		ids.append(k)
	return ids


## Validates and records a posting. Returns a SimResult with a
## &"ledger_posted" event on success or an ERR_* key on failure.
func post(debit_account: StringName, credit_account: StringName, amount_paise: int,
		cause_id: StringName, timestamp: int, memo_key: StringName = &"", dims: Dictionary = {}) -> SimResult:
	if amount_paise <= 0:
		return SimResult.failure(&"ERR_LEDGER_AMOUNT_NOT_POSITIVE", {"amount": {"money": amount_paise}})
	if not _accounts.has(debit_account):
		return SimResult.failure(&"ERR_LEDGER_UNKNOWN_ACCOUNT", {"account": String(debit_account)})
	if not _accounts.has(credit_account):
		return SimResult.failure(&"ERR_LEDGER_UNKNOWN_ACCOUNT", {"account": String(credit_account)})
	if debit_account == credit_account:
		return SimResult.failure(&"ERR_LEDGER_SAME_ACCOUNT", {"account": String(debit_account)})
	if cause_id == &"":
		return SimResult.failure(&"ERR_LEDGER_MISSING_CAUSE")
	for d: Variant in dims.keys():
		if not DIMENSIONS.has(StringName(d)):
			return SimResult.failure(&"ERR_LEDGER_UNKNOWN_DIMENSION", {"dimension": String(d)})
	var p: LedgerPosting = LedgerPosting.new(_next_id, debit_account, credit_account, amount_paise, cause_id, timestamp, memo_key, dims)
	_next_id += 1
	_postings.append(p)
	_balances[debit_account] = int(_balances[debit_account]) + amount_paise
	_balances[credit_account] = int(_balances[credit_account]) - amount_paise
	_index(p)
	return SimResult.success([SimEvent.new(&"ledger_posted", timestamp, {"posting_id": p.id, "amount": amount_paise})])


## Balance on the account's normal side: assets/expenses are debit-normal,
## liabilities/equity/income are credit-normal (positive when "healthy").
func balance(id: StringName) -> int:
	var raw: int = _balances.get(id, 0)
	var t: AccountType = _accounts[id]["type"]
	if t == AccountType.ASSET or t == AccountType.EXPENSE:
		return raw
	return -raw


func postings() -> Array[LedgerPosting]:
	return _postings.duplicate()


func posting_count() -> int:
	return _postings.size()


## Σ debits − Σ credits across all accounts; must always be 0.
func trial_balance_difference() -> int:
	var total: int = 0
	for id: StringName in _balances.keys():
		total += int(_balances[id])
	return total


## Recomputes every balance from the posting journal and compares with the
## running balances. Returns an empty array when consistent, otherwise the
## mismatching account ids.
func reconcile() -> Array[StringName]:
	var recomputed: Dictionary = {}
	for id: StringName in _accounts.keys():
		recomputed[id] = 0
	for p: LedgerPosting in _postings:
		recomputed[p.debit_account] = int(recomputed[p.debit_account]) + p.amount_paise
		recomputed[p.credit_account] = int(recomputed[p.credit_account]) - p.amount_paise
	var bad: Array[StringName] = []
	for id: StringName in _accounts.keys():
		if int(recomputed[id]) != int(_balances[id]):
			bad.append(id)
	return bad


## Net cash movement of an asset account over [from_ts, to_ts): debits in − credits out.
func net_flow(id: StringName, from_ts: int, to_ts: int) -> int:
	var total: int = 0
	for p: LedgerPosting in _postings:
		if p.timestamp < from_ts or p.timestamp >= to_ts:
			continue
		if p.debit_account == id:
			total += p.amount_paise
		if p.credit_account == id:
			total -= p.amount_paise
	return total


## Profit and loss for a period, optionally filtered by one dimension value
## (e.g. {"truck": &"veh_0001"}). Income minus expenses, in paise.
func profit_and_loss(from_ts: int, to_ts: int, filter: Dictionary = {}) -> Dictionary:
	var income: int = 0
	var expense: int = 0
	var by_account: Dictionary = {}
	for p: LedgerPosting in _postings:
		if p.timestamp < from_ts or p.timestamp >= to_ts:
			continue
		if not p.matches(filter):
			continue
		for side: int in 2:
			var acc: StringName = p.debit_account if side == 0 else p.credit_account
			var t: AccountType = _accounts[acc]["type"]
			if t != AccountType.INCOME and t != AccountType.EXPENSE:
				continue
			# Debit increases an expense / decreases income; credit the reverse.
			var signed: int = p.amount_paise if side == 0 else -p.amount_paise
			if t == AccountType.EXPENSE:
				expense += signed
				by_account[acc] = int(by_account.get(acc, 0)) + signed
			else:
				income -= signed
				by_account[acc] = int(by_account.get(acc, 0)) - signed
	return {"income": income, "expense": expense, "profit": income - expense, "by_account": by_account}


func _index(p: LedgerPosting) -> void:
	var day: int = p.timestamp / SimClock.SECONDS_PER_DAY
	var keys: Array[String] = [""]
	for k: StringName in p.dims.keys():
		keys.append("%s=%s" % [k, p.dims[k]])
	for side: int in 2:
		var acc: StringName = p.debit_account if side == 0 else p.credit_account
		var t: AccountType = _accounts[acc]["type"]
		var v: int
		if t == AccountType.EXPENSE or t == AccountType.ASSET:
			v = p.amount_paise if side == 0 else -p.amount_paise
		else:
			v = -p.amount_paise if side == 0 else p.amount_paise
		for key: String in keys:
			var by_day: Dictionary = _daily.get(key, {})
			if by_day.is_empty():
				_daily[key] = by_day
			var accs: Dictionary = by_day.get(day, {})
			if accs.is_empty():
				by_day[day] = accs
			accs[acc] = int(accs.get(acc, 0)) + v


## Per-account totals over game days [from_day, to_day] from the index, in
## each account's normal sign (income +, expense +, asset +, liability +).
## `dim`/`value` filter by one ledger dimension ("" = whole company).
func day_totals(from_day: int, to_day: int, dim: StringName = &"", value: StringName = &"") -> Dictionary:
	var key: String = "" if dim == &"" else "%s=%s" % [dim, value]
	var by_day: Dictionary = _daily.get(key, {})
	var out: Dictionary = {}
	if by_day.is_empty():
		return out
	if to_day - from_day + 1 > by_day.size():
		for d: Variant in by_day.keys():
			if int(d) >= from_day and int(d) <= to_day:
				_sum_into(out, by_day[d])
	else:
		for d: int in range(from_day, to_day + 1):
			if by_day.has(d):
				_sum_into(out, by_day[d])
	return out


static func _sum_into(out: Dictionary, accs: Dictionary) -> void:
	for a: Variant in accs.keys():
		out[a] = int(out.get(a, 0)) + int(accs[a])


## Dimension values seen in the index for `dim` (sorted).
func dim_values(dim: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	var prefix: String = "%s=" % dim
	for k: Variant in _daily.keys():
		if String(k).begins_with(prefix):
			out.append(StringName(String(k).substr(prefix.length())))
	SimSort.by_text(out)
	return out


## P&L from the index (days inclusive): {income, expense, profit, by_account}.
## Income and expense totals over game days (x = income, y = expense) for
## one dimension value, summed straight from the day index (no per-account
## breakdown): the fast path for per-row views such as the fleet table.
func day_income_expense(from_day: int, to_day: int, dim: StringName = &"", value: StringName = &"") -> Vector2i:
	var key: String = "" if dim == &"" else "%s=%s" % [dim, value]
	var by_day: Dictionary = _daily.get(key, {})
	var income: int = 0
	var expense: int = 0
	for d: Variant in by_day.keys():
		var di: int = int(d)
		if di < from_day or di > to_day:
			continue
		var accs: Dictionary = by_day[d]
		for a: Variant in accs.keys():
			var t: AccountType = _accounts[a]["type"]
			if t == AccountType.INCOME:
				income += int(accs[a])
			elif t == AccountType.EXPENSE:
				expense += int(accs[a])
	return Vector2i(income, expense)


func day_pl(from_day: int, to_day: int, dim: StringName = &"", value: StringName = &"") -> Dictionary:
	var tot: Dictionary = day_totals(from_day, to_day, dim, value)
	var income: int = 0
	var expense: int = 0
	var by: Dictionary = {}
	for a: Variant in tot.keys():
		var t: AccountType = _accounts[a]["type"]
		if t == AccountType.INCOME:
			income += int(tot[a])
			by[a] = int(tot[a])
		elif t == AccountType.EXPENSE:
			expense += int(tot[a])
			by[a] = int(tot[a])
	return {"income": income, "expense": expense, "profit": income - expense, "by_account": by}


func serialize() -> Dictionary:
	var accounts: Array = []
	var ids: Array = _accounts.keys()
	SimSort.by_text(ids)   # StringName sort() is pointer order
	for id: StringName in ids:
		accounts.append({"id": String(id), "type": int(_accounts[id]["type"]), "name_key": String(_accounts[id]["name_key"])})
	var posts: Array = []
	for p: LedgerPosting in _postings:
		posts.append(p.serialize())
	return {"accounts": accounts, "postings": posts, "next_id": _next_id}


## Rebuilds the ledger by replaying the journal, so a tampered or corrupted
## balance can never be loaded (balances are derived, not stored).
static func deserialize(data: Dictionary) -> Ledger:
	var l: Ledger = Ledger.new(false)
	for a: Dictionary in data.get("accounts", []):
		l.add_account(StringName(a["id"]), int(a["type"]) as AccountType, StringName(a["name_key"]))
	if l._accounts.is_empty():
		l = Ledger.new(true)
	for pd: Dictionary in data.get("postings", []):
		var p: LedgerPosting = LedgerPosting.deserialize(pd)
		l._postings.append(p)
		l._balances[p.debit_account] = int(l._balances.get(p.debit_account, 0)) + p.amount_paise
		l._balances[p.credit_account] = int(l._balances.get(p.credit_account, 0)) - p.amount_paise
		l._index(p)
	l._next_id = int(data.get("next_id", l._postings.size() + 1))
	return l
