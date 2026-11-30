class_name ContractState
extends RefCounted
## Job boards per place, the player's accepted contracts and a short history.

const HISTORY_LIMIT: int = 50

## place -> {"day": int, "offers": Array[Contract]}
var boards: Dictionary = {}
## Accepted / in-transit contracts by id (insertion order = acceptance order).
var active: Dictionary = {}
## Settled contracts (completed / failed / cancelled), newest last.
var history: Array[Contract] = []


const MIN_FIT: int = 2
const FIT_TRIES: int = 24
## When none of this town's own shippers can load anything the active truck
## may take (e.g. Morbi ships only fragile tiles, a tier-2 load), the board
## lists one load picked up at the nearest shipper town within this range.
const NEARBY_PICKUP_KM: int = 300
const NEARBY_TRIES: int = 12
static var _nearby_sources: Dictionary = {}


func offers(place: StringName) -> Array[Contract]:
	var out: Array[Contract] = []
	for c: Variant in (boards.get(place, {}) as Dictionary).get("offers", []):
		out.append(c as Contract)
	return out


func find_offer(id: StringName) -> Contract:
	for place: StringName in boards:
		for c: Variant in (boards[place] as Dictionary)["offers"]:
			if (c as Contract).id == id:
				return c
	return null


func remove_offer(id: StringName) -> void:
	for place: StringName in boards:
		var arr: Array = (boards[place] as Dictionary)["offers"]
		for i: int in arr.size():
			if (arr[i] as Contract).id == id:
				arr.remove_at(i)
				return


func get_active(id: StringName) -> Contract:
	return active.get(id, null)


func active_list() -> Array[Contract]:
	var out: Array[Contract] = []
	for c: Contract in active.values():
		out.append(c)
	return out


func archive(c: Contract) -> void:
	active.erase(c.id)
	history.append(c)
	if history.size() > HISTORY_LIMIT:
		history.pop_front()


## Any contract by id: on a board, in progress, settled recently (null if gone).
func find(id: StringName) -> Contract:
	var c: Contract = find_offer(id)
	if c == null:
		c = get_active(id)
	if c == null:
		c = find_archived(id)
	return c


## A settled contract from the recent history (null if gone).
func find_archived(id: StringName) -> Contract:
	for c: Contract in history:
		if c.id == id:
			return c
	return null


## (Re)fills the board at `place` for today: drops expired offers, then
## generates new ones up to the board size. Deterministic ("contracts").
func refresh_board(world: SimWorld, place: StringName) -> int:
	var now: int = world.clock.game_seconds
	var b: Dictionary = boards.get(place, {"day": -1, "offers": []})
	var kept: Array = []
	for c: Variant in b["offers"]:
		if (c as Contract).expires_at > now:
			kept.append(c)
	var made: int = 0
	var target: int = ContractGenerator.board_size(world.profile)
	# World events thin the boards (strikes) or crowd them (festival rush).
	var bm: float = world.events.board_mul(ContractRoutes.region_of(place))
	if bm != 1.0:
		target = maxi(roundi(float(target) * bm), 1)
	var sources: Array[StringName] = ContractGenerator.source_industries(world, place)
	var company: int = DepotRules.company_contract_slots(world, place)
	# A town with no shipper in phone range (e.g. Mehkar) still guarantees
	# loads the driver can take, picked up at the nearest shippers (A3).
	var nearby: Array[StringName] = []
	if sources.is_empty() and world.fleet.active() != null:
		nearby = nearby_sources(place)
	if (not sources.is_empty() or not nearby.is_empty() or company > 0) and (int(b["day"]) != world.clock.day() or _public_count(kept) < target / 2):
		var rng: SimRng = world.rng.stream(&"contracts")
		var tries: int = 0
		while not sources.is_empty() and _public_count(kept) < target and tries < target * 4:
			tries += 1
			# Local industries are twice as likely as phone-board ones.
			var local: int = CareerData.shared().industries_at(place).size()
			var idx: int = rng.pick_index(sources.size() + local)
			var src: StringName = sources[idx % sources.size()] if idx < sources.size() else sources[idx - sources.size()]
			var c2: Contract = ContractGenerator.generate(world, src, rng)
			if c2 == null:
				continue
			c2.id = world.ids.allocate(&"contract")
			kept.append(c2)
			made += 1
		if not sources.is_empty():
			made += _recurring_slots(world, kept, sources, rng)
			made += _guarantee_fit(world, kept, sources, rng)
		elif not nearby.is_empty():
			made += _guarantee_fit(world, kept, nearby.slice(0, 4), rng)
		if company > 0:
			made += _company_contracts(world, kept, place, company, rng)
		b["day"] = world.clock.day()
	b["offers"] = kept
	boards[place] = b
	return made


## Customer Management: extra board slots reserved for customers who trust
## you (relationship >= the recurring threshold), best relationship first.
func _recurring_slots(world: SimWorld, kept: Array, sources: Array[StringName], rng: SimRng) -> int:
	var slots: int = int(RpgRules.effect(world.profile, "recurring_slots_add"))
	if slots <= 0:
		return 0
	var min_rel: float = float(CareerData.shared().tag(&"recurring")["min_relationship"])
	var trusted: Array = []
	for s: StringName in sources:
		var rel: float = world.profile.customer_rel(s)
		if rel >= min_rel:
			trusted.append([rel, String(s)])
	trusted.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]) or (float(a[0]) == float(b[0]) and String(a[1]) < String(b[1])))
	var made: int = 0
	for e: Array in trusted:
		if made >= slots:
			break
		var c2: Contract = ContractGenerator.generate(world, StringName(e[1]), rng, true)
		if c2 == null:
			continue
		c2.id = world.ids.allocate(&"contract")
		kept.append(c2)
		made += 1
	return made


## Every board keeps at least MIN_FIT offers the player's active truck can
## take today (so no career stalls on a board of ineligible loads). Extra
## offers are sized for that truck and appended; bounded tries, same stream.
func _guarantee_fit(world: SimWorld, kept: Array, sources: Array[StringName], rng: SimRng) -> int:
	var t: FleetTruck = world.fleet.active()
	if t == null:
		return 0
	var fit: int = 0
	for c: Variant in kept:
		if ContractRules.eligibility(world, c as Contract, t).is_empty():
			fit += 1
	var made: int = 0
	var tries: int = 0
	while fit < MIN_FIT and tries < FIT_TRIES:
		tries += 1
		var c2: Contract = ContractGenerator.generate(world, sources[rng.pick_index(sources.size())], rng, true)
		if c2 == null or not ContractRules.eligibility(world, c2, t).is_empty():
			continue
		c2.id = world.ids.allocate(&"contract")
		kept.append(c2)
		fit += 1
		made += 1
	if fit < MIN_FIT and not sources.is_empty():
		var place: StringName = StringName(CareerData.shared().industry(sources[0])["place"])
		for src: StringName in nearby_sources(place):
			if fit >= MIN_FIT:
				break
			var c3: Contract = null
			for _i: int in NEARBY_TRIES:
				c3 = ContractGenerator.generate(world, src, rng, true)
				if c3 != null and ContractRules.eligibility(world, c3, t).is_empty():
					break
				c3 = null
			if c3 != null:
				c3.id = world.ids.allocate(&"contract")
				kept.append(c3)
				made += 1
				fit += 1
	return made


static func _public_count(offers: Array) -> int:
	var n: int = 0
	for c: Variant in offers:
		if not (c as Contract).has_tag(&"company"):
			n += 1
	return n


## Tops the depot's company contracts up to `slots`: loads from shippers
## its dispatch office reaches, tagged "company" (pay premium). Bounded.
func _company_contracts(world: SimWorld, kept: Array, place: StringName, slots: int, rng: SimRng) -> int:
	var have: int = kept.size() - _public_count(kept)
	var srcs: Array[StringName] = DepotRules.company_sources(world, place)
	if srcs.is_empty():
		return 0
	var made: int = 0
	var tries: int = 0
	while have < slots and tries < slots * 3:
		tries += 1
		var c2: Contract = ContractGenerator.generate(world, srcs[rng.pick_index(srcs.size())], rng, false, true)
		if c2 == null:
			continue
		c2.id = world.ids.allocate(&"contract")
		kept.append(c2)
		have += 1
		made += 1
	return made


## Shipper industries in other towns within `max_km` (default
## NEARBY_PICKUP_KM) of `place`, nearest town first (ties by id). Pure
## road-graph data, cached.
static func nearby_sources(place: StringName, max_km: int = NEARBY_PICKUP_KM) -> Array[StringName]:
	var key: String = "%s|%d" % [place, max_km]
	if _nearby_sources.has(key):
		return _nearby_sources[key]
	var cd: CareerData = CareerData.shared()
	var found: Array = []
	for id: StringName in cd.industry_ids():
		var p: StringName = StringName(cd.industry(id).get("place", ""))
		if p == place or p == &"" or (cd.industry(id).get("outputs", []) as Array).is_empty():
			continue
		var km: int = ContractRoutes.econ_km(place, p)
		if km > 0 and km <= max_km:
			found.append([km, String(id)])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
	var out: Array[StringName] = []
	for f: Array in found:
		out.append(StringName(f[1]))
	_nearby_sources[key] = out
	return out


## Hourly: drop expired offers and fail contracts past the rejection window.
func hourly(world: SimWorld) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	var now: int = world.clock.game_seconds
	for place: StringName in boards:
		var arr: Array = (boards[place] as Dictionary)["offers"]
		for i: int in range(arr.size() - 1, -1, -1):
			if (arr[i] as Contract).expires_at <= now:
				arr.remove_at(i)
	var reject_s: int = int(float(CareerData.shared().contracts["scoring"]["reject_after_late_h"]) * 3600.0)
	for c: Contract in active_list():
		if now > c.deadline_at + reject_s:
			out.append_array(ContractCommands.fail(world, c, &"late"))
	return out


func serialize() -> Dictionary:
	var b: Dictionary = {}
	for place: StringName in boards:
		var arr: Array[Dictionary] = []
		for c: Variant in (boards[place] as Dictionary)["offers"]:
			arr.append((c as Contract).serialize())
		b[String(place)] = {"day": int((boards[place] as Dictionary)["day"]), "offers": arr}
	var a: Array[Dictionary] = []
	for c: Contract in active.values():
		a.append(c.serialize())
	var h: Array[Dictionary] = []
	for c: Contract in history:
		h.append(c.serialize())
	return {"boards": b, "active": a, "history": h}


static func deserialize(d: Dictionary) -> ContractState:
	var s: ContractState = ContractState.new()
	var b: Dictionary = d.get("boards", {})
	for place: String in b:
		var arr: Array = []
		for cd: Variant in (b[place] as Dictionary).get("offers", []):
			arr.append(Contract.deserialize(cd as Dictionary))
		s.boards[StringName(place)] = {"day": int((b[place] as Dictionary).get("day", -1)), "offers": arr}
	for cd: Variant in d.get("active", []):
		var c: Contract = Contract.deserialize(cd as Dictionary)
		s.active[c.id] = c
	for cd: Variant in d.get("history", []):
		s.history.append(Contract.deserialize(cd as Dictionary))
	return s
