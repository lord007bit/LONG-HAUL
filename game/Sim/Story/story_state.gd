class_name StoryState
extends RefCounted
## Quest engine (story-characters section 4). Quests are small state machines
## locked -> (available) -> active -> completed. A quest unlocks when the
## quests in "after" are complete and its "requires" condition holds
## (StoryRules); quests with "start_on" then wait as leads (available) until
## the player triggers them, usually by opening the job board in a town.
## Objectives advance on typed Sim events, filtered by payload fields
## ("where", "min"), or hold as state conditions ("event": "state").
## Objectives with "story" deliver a scripted contract that the engine places
## on its origin board and re-offers if it is lost.
## Dialogues are graphs of String IDs: choices (optionally conditional),
## router nodes ("branch") and effects: flags, integrity, relationship tracks,
## story contracts, XP, cash, phone messages, world events, the company hours
## policy, a story driver and the campaign ending.

const LOCKED: String = "locked"
const AVAILABLE: String = "available"
const ACTIVE: String = "active"
const COMPLETED: String = "completed"
## Story contracts stay on the board this long (re-offered while needed).
const STORY_CONTRACT_EXPIRY_H: int = 24 * 30
## Events too frequent to be worth re-checking unlock conditions on.
const QUIET_EVENTS: Array[StringName] = [&"ledger_posted", &"xp_gained", &"toll_paid", &"fuel_bought", &"rest_advised",
	&"fatigue_warning", &"quest_progress", &"dialogue_choice", &"truck_used"]

var quests: Dictionary = {}           # String id -> {"state", "progress": Array[int], "contracts": {sid: cid}}
var flags: Dictionary = {}            # String -> int
var dialogue: Dictionary = {}         # {"id", "node"} while one is open
var queue: Array[String] = []         # dialogues waiting to be shown
var started: bool = false
var tracks: Dictionary = {}           # String track -> int (-100..100); present once met
var chapter: int = 0                  # highest chapter reached
var messages: Array[Dictionary] = []  # {"id", "day", "read"} newest last
var ending: String = ""               # campaign ending id once chosen


static func cd() -> CareerData:
	return CareerData.shared()


static func story_data() -> Dictionary:
	return cd().story


func quest_state(id: StringName) -> String:
	return String((quests.get(String(id), {}) as Dictionary).get("state", LOCKED))


func flag(id: String) -> int:
	return int(flags.get(id, 0))


func rel_of(track: String) -> int:
	return int(tracks.get(track, 0))


## Relationship value (StoryRules uses this name).
func rel(track: String) -> int:
	return rel_of(track)


func unread_messages() -> int:
	var n: int = 0
	for m: Dictionary in messages:
		n += 0 if bool(m.get("read", false)) else 1
	return n


## Starts the campaign: every quest whose prerequisites hold unlocks.
func start(world: SimWorld) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	if started:
		return out
	started = true
	_ensure_quests()
	out.append_array(_unlock_ready(world))
	return out


## Adds entries for quests added to the data after a save was made (and the
## chapter for saves from before chapters were tracked).
func _ensure_quests() -> void:
	for id: StringName in cd().quest_ids():
		if not quests.has(String(id)):
			quests[String(id)] = {"state": LOCKED, "progress": _zeros(id), "contracts": {}}
		elif quest_state(id) != LOCKED and String(cd().quest(id).get("kind", "main")) == "main":
			chapter = maxi(chapter, int(cd().quest(id).get("chapter", 1)))


func _zeros(id: StringName) -> Array:
	var a: Array = []
	for _o: Variant in cd().quest(id).get("objectives", []):
		a.append(0)
	return a


func _unlock_ready(world: SimWorld) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	var changed: bool = true
	var guard: int = 0
	while changed and guard < 8:
		changed = false
		guard += 1
		for id: StringName in cd().quest_ids():
			var q: Dictionary = quests.get(String(id), {})
			if q.is_empty() or String(q["state"]) != LOCKED:
				continue
			var qd: Dictionary = cd().quest(id)
			var ready: bool = true
			for a: Variant in qd.get("after", []):
				ready = ready and quest_state(StringName(a as String)) == COMPLETED
			if not ready or not StoryRules.met(world, qd.get("requires", {})):
				continue
			changed = true
			if not (qd.get("start_on", {}) as Dictionary).is_empty():
				q["state"] = AVAILABLE
				out.append(SimEvent.new(&"quest_available", world.clock.game_seconds,
					{"quest": String(id), "title_key": String(qd["title_key"]), "place": String(qd.get("place", ""))}))
			else:
				out.append_array(_activate(world, id))
	return out


func _activate(world: SimWorld, id: StringName) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	var q: Dictionary = quests[String(id)]
	var qd: Dictionary = cd().quest(id)
	q["state"] = ACTIVE
	out.append(SimEvent.new(&"quest_started", world.clock.game_seconds,
		{"quest": String(id), "title_key": String(qd["title_key"]), "chapter": int(qd.get("chapter", 1)), "kind": String(qd.get("kind", "main"))}))
	if String(qd.get("kind", "main")) == "main" and int(qd.get("chapter", 1)) > chapter:
		chapter = int(qd.get("chapter", 1))
		var ch: Dictionary = chapter_def(chapter)
		out.append(SimEvent.new(&"chapter_started", world.clock.game_seconds,
			{"chapter": chapter, "title_key": String(ch.get("title_key", "")), "subtitle_key": String(ch.get("subtitle_key", ""))}))
	for eff: Variant in qd.get("start_effects", []):
		out.append_array(_effect(world, eff as Dictionary))
	out.append_array(_spawn_missing(world, id))
	var msg: String = String(qd.get("start_message", ""))
	if msg != "":
		out.append_array(_message(world, msg))
	var dlg: String = String(qd.get("start_dialogue", ""))
	if dlg != "":
		out.append_array(_queue_dialogue(world, dlg))
	return out


static func chapter_def(n: int) -> Dictionary:
	for c: Variant in story_data().get("chapters", []):
		if int((c as Dictionary).get("n", 0)) == n:
			return c
	return {}


## Places the story contracts of an active quest's open objectives that are
## not on a board or in progress (first activation, expiry, failure).
func _spawn_missing(world: SimWorld, id: StringName) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	var q: Dictionary = quests[String(id)]
	var objs: Array = cd().quest(id).get("objectives", [])
	var prog: Array = q["progress"]
	var have: Dictionary = q.get("contracts", {})
	for i: int in objs.size():
		var o: Dictionary = objs[i]
		var sid: String = String(o.get("story", ""))
		if sid == "" or int(prog[i]) >= int(o.get("count", 1)):
			continue
		if have.has(sid) and _contract_live(world, StringName(have[sid])):
			continue
		var c: Contract = spawn_story_contract(world, StringName(sid))
		if c == null:
			continue
		have[sid] = String(c.id)
		out.append(SimEvent.new(&"story_contract_offered", world.clock.game_seconds, {"contract": String(c.id), "place": String(c.origin_place), "quest": String(id)}))
	q["contracts"] = have
	return out


static func _contract_live(world: SimWorld, cid: StringName) -> bool:
	var c: Contract = world.contracts.find(cid)
	if c == null:
		return false
	if c.state == Contract.OFFERED:
		return c.expires_at > world.clock.game_seconds
	return c.state != Contract.COMPLETED and c.state != Contract.FAILED and c.state != Contract.CANCELLED


func _queue_dialogue(world: SimWorld, dlg: String) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	if cd().dialogue(StringName(dlg)).is_empty():
		return out
	if dialogue.is_empty():
		_open(world, dlg)
		out.append(SimEvent.new(&"dialogue_opened", world.clock.game_seconds, {"dialogue": dlg}))
	else:
		queue.append(dlg)
	return out


func _open(world: SimWorld, dlg: String) -> void:
	dialogue = {"id": dlg, "node": _resolve(world, dlg, String(cd().dialogue(StringName(dlg))["start"]))}
	_meet(current_node())


## Follows router nodes ("branch": [{requires, next}]) to a spoken node.
func _resolve(world: SimWorld, dlg: String, node: String) -> String:
	var nodes: Dictionary = cd().dialogue(StringName(dlg)).get("nodes", {})
	var guard: int = 0
	while guard < 16:
		guard += 1
		var n: Dictionary = nodes.get(node, {})
		var br: Array = n.get("branch", [])
		if br.is_empty():
			return node
		var nxt: String = ""
		for b: Variant in br:
			var bd: Dictionary = b
			if StoryRules.met(world, bd.get("requires", {})):
				nxt = String(bd["next"])
				break
		if nxt == "":
			nxt = String((br[br.size() - 1] as Dictionary)["next"])
		node = nxt
	return node


## A speaker with a relationship track counts as met once they talk.
func _meet(n: Dictionary) -> void:
	var sp: String = String(n.get("speaker", ""))
	if (story_data().get("rel_tracks", []) as Array).has(sp) and not tracks.has(sp):
		tracks[sp] = 0


## Advances objectives on one event; returns follow-up events.
func observe(world: SimWorld, e: SimEvent) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	if not started:
		return out
	if QUIET_EVENTS.has(e.type):
		return out
	_ensure_quests()
	for id: StringName in cd().quest_ids():
		var q: Dictionary = quests.get(String(id), {})
		if q.is_empty():
			continue
		var st: String = String(q["state"])
		if st == AVAILABLE:
			var so: Dictionary = cd().quest(id).get("start_on", {})
			if StringName(so.get("event", "")) == e.type and StoryRules.matches(so.get("where", {}), e.payload):
				out.append_array(_activate(world, id))
			continue
		if st != ACTIVE:
			continue
		var objs: Array = cd().quest(id).get("objectives", [])
		var prog: Array = q["progress"]
		var changed: bool = false
		for i: int in objs.size():
			var o: Dictionary = objs[i]
			if int(prog[i]) >= int(o.get("count", 1)):
				continue
			if String(o["event"]) == "state":
				if StoryRules.met(world, o.get("requires", {})):
					prog[i] = int(o.get("count", 1))
					changed = true
				continue
			if StringName(o["event"]) != e.type:
				continue
			var where: Dictionary = (o.get("where", {}) as Dictionary).duplicate()
			if o.has("story"):
				where["tags"] = String(o["story"])
			if StoryRules.matches(where, e.payload) and StoryRules.at_least(o.get("min", {}), e.payload):
				prog[i] = int(prog[i]) + 1
				changed = true
		if not changed:
			if e.type == &"day_changed":
				out.append_array(_spawn_missing(world, id))
			continue
		var done: bool = true
		for i: int in objs.size():
			done = done and int(prog[i]) >= int((objs[i] as Dictionary).get("count", 1))
		if done:
			out.append_array(_complete(world, id))
		else:
			out.append(SimEvent.new(&"quest_progress", world.clock.game_seconds, {"quest": String(id)}))
	out.append_array(_unlock_ready(world))
	return out


## Contract payload for objective matching (the same fields DeliverContract
## puts on contract_completed, plus the contract's tags).
static func contract_payload(c: Contract) -> Dictionary:
	var tags: Array = []
	for t: StringName in c.tags:
		tags.append(String(t))
	return {"cargo": String(c.cargo), "origin": String(c.origin), "origin_tag": ContractCommands._origin_tag(c),
		"dest": String(c.dest), "contract": String(c.id), "econ_km": c.econ_km, "tags": tags,
		"origin_place": String(c.origin_place), "dest_place": String(c.dest_place)}


## True when delivering `c` would advance an active quest objective (the
## job board marks such offers; the bots follow them).
func advances_quest(c: Contract) -> bool:
	var payload: Dictionary = contract_payload(c)
	for qid: String in quests:
		if String((quests[qid] as Dictionary)["state"]) != ACTIVE:
			continue
		var prog: Array = (quests[qid] as Dictionary)["progress"]
		var objs: Array = cd().quest(StringName(qid)).get("objectives", [])
		for i: int in objs.size():
			var od: Dictionary = objs[i]
			if String(od["event"]) != "contract_completed" or (i < prog.size() and int(prog[i]) >= int(od.get("count", 1))):
				continue
			var where: Dictionary = (od.get("where", {}) as Dictionary).duplicate()
			if od.has("story"):
				where["tags"] = String(od["story"])
			if StoryRules.matches(where, payload) and StoryRules.at_least(od.get("min", {}), payload):
				return true
	return false


## Where the story wants the player next: [{quest, place, kind}] for story
## contracts waiting on boards (kind "pickup") and leads waiting to be
## triggered in a town (kind "lead"). Main quests first, then by quest order.
func targets(world: SimWorld) -> Array[Dictionary]:
	var main: Array[Dictionary] = []
	var side: Array[Dictionary] = []
	for id: StringName in cd().quest_ids():
		var q: Dictionary = quests.get(String(id), {})
		if q.is_empty():
			continue
		var qd: Dictionary = cd().quest(id)
		var into: Array[Dictionary] = main if String(qd.get("kind", "main")) == "main" else side
		var st: String = String(q["state"])
		if st == AVAILABLE and String(qd.get("place", "")) != "":
			into.append({"quest": String(id), "place": String(qd["place"]), "kind": "lead"})
		elif st == ACTIVE:
			var have: Dictionary = q.get("contracts", {})
			for sid: String in SimSort.by_text_strings(have.keys()):
				var c: Contract = world.contracts.find(StringName(have[sid]))
				if c != null and c.state == Contract.OFFERED and c.expires_at > world.clock.game_seconds:
					into.append({"quest": String(id), "place": String(c.origin_place), "kind": "pickup", "contract": String(c.id)})
	# Story loads a dialogue placed for a quest that any delivery advances
	# (e.g. the first load): shown for that quest.
	var generic: String = ""
	var listed: Dictionary = {}
	for tg: Dictionary in main + side:
		if tg.has("contract"):
			listed[tg["contract"]] = true
	for id2: StringName in cd().quest_ids():
		if generic == "" and String((quests.get(String(id2), {}) as Dictionary).get("state", "")) == ACTIVE:
			for o: Variant in cd().quest(id2).get("objectives", []):
				var od: Dictionary = o
				if String(od.get("event", "")) == "contract_completed" and String(od.get("story", "")) == "" and (od.get("match", {}) as Dictionary).is_empty():
					generic = String(id2)
	if generic != "":
		for place: String in SimSort.by_text_strings(world.contracts.boards.keys()):
			for c2: Contract in (world.contracts.boards.get(StringName(place), {}) as Dictionary).get("offers", []):
				if c2.has_tag(&"story") and c2.state == Contract.OFFERED and not listed.has(String(c2.id)) \
						and c2.expires_at > world.clock.game_seconds:
					main.append({"quest": generic, "place": String(c2.origin_place), "kind": "pickup", "contract": String(c2.id)})
	main.append_array(side)
	return main


func _complete(world: SimWorld, id: StringName) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	var q: Dictionary = quests[String(id)]
	q["state"] = COMPLETED
	var qd: Dictionary = cd().quest(id)
	var reward: Dictionary = qd.get("reward", {})
	out.append(SimEvent.new(&"quest_completed", world.clock.game_seconds,
		{"quest": String(id), "title_key": String(qd["title_key"]), "xp": int(reward.get("xp", 0)), "kind": String(qd.get("kind", "main"))}))
	out.append_array(RpgRules.add_xp(world, int(reward.get("xp", 0)), &"quest"))
	var fl: Dictionary = reward.get("flags", {})
	for f: String in fl:
		flags[f] = int(fl[f])
	var rl: Dictionary = reward.get("rel", {})
	if not rl.is_empty():
		out.append_array(_effect(world, {"rel": rl}))
	for eff: Variant in reward.get("effects", []):
		out.append_array(_effect(world, eff as Dictionary))
	var msg: String = String(reward.get("message", ""))
	if msg != "":
		out.append_array(_message(world, msg))
	var end_dlg: String = String(reward.get("end_dialogue", ""))
	if end_dlg != "":
		out.append_array(_queue_dialogue(world, end_dlg))
	return out


## Current dialogue node ({} when none is open).
func current_node() -> Dictionary:
	if dialogue.is_empty():
		return {}
	var d: Dictionary = cd().dialogue(StringName(dialogue["id"]))
	return (d.get("nodes", {}) as Dictionary).get(String(dialogue["node"]), {})


## Advances the open dialogue (choice index for choice nodes).
func advance(world: SimWorld, choice: int) -> SimResult:
	var n: Dictionary = current_node()
	if n.is_empty():
		return SimResult.failure(&"ERR_STORY_NO_DIALOGUE")
	var events: Array[SimEvent] = []
	var next: String = String(n.get("next", ""))
	var choices: Array = n.get("choices", [])
	var ch: Dictionary = {}
	if not choices.is_empty():
		if choice < 0 or choice >= choices.size():
			return SimResult.failure(&"ERR_STORY_BAD_CHOICE")
		ch = choices[choice]
		var why: Dictionary = choice_unmet(world, ch)
		if not why.is_empty():
			return SimResult.failure(&"ERR_STORY_CHOICE_LOCKED", {"reason": {"key": String(why["key"]), "args": why.get("args", {})}})
	var did: String = String(dialogue["id"])
	for eff: Variant in n.get("effects", []):
		events.append_array(_effect(world, eff as Dictionary))
	if not ch.is_empty():
		for eff: Variant in ch.get("effects", []):
			events.append_array(_effect(world, eff as Dictionary))
		next = String(ch.get("next", ""))
		events.append(SimEvent.new(&"dialogue_choice", world.clock.game_seconds, {"dialogue": did, "choice": choice}))
	if bool(n.get("end", false)) or next == "":
		dialogue = {}
		events.append(SimEvent.new(&"dialogue_finished", world.clock.game_seconds, {"dialogue": did}))
		if not queue.is_empty():
			var nxt: String = queue.pop_front()
			_open(world, nxt)
			events.append(SimEvent.new(&"dialogue_opened", world.clock.game_seconds, {"dialogue": nxt}))
	else:
		dialogue["node"] = _resolve(world, did, next)
		_meet(current_node())
	return SimResult.success(events)


## Why a dialogue choice cannot be taken ({} when it can): its conditions,
## then its price. A choice that costs money (negative cash_inr effects) needs
## that cash in hand, so a story decision never pushes the player into debt
## (which would miss EMIs and lose trucks); the free alternative stays open.
static func choice_unmet(world: SimWorld, ch: Dictionary) -> Dictionary:
	var why: Dictionary = StoryRules.unmet(world, ch.get("requires", {}))
	if not why.is_empty():
		return why
	var cost: int = choice_cost_paise(ch)
	if cost > 0 and world.ledger.balance(&"cash") < cost:
		return {"key": &"STORY_REQ_CASH", "args": {"amount": {"money": cost}}}
	return {}


## Cash a choice's effects take, in paise (0 when it costs nothing).
static func choice_cost_paise(ch: Dictionary) -> int:
	var cost: int = 0
	for eff: Variant in ch.get("effects", []):
		var v: int = int((eff as Dictionary).get("cash_inr", 0))
		if v < 0:
			cost -= v * 100
	return cost


func _message(world: SimWorld, id: String) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	var m: Dictionary = (story_data().get("messages", {}) as Dictionary).get(id, {})
	if m.is_empty():
		return out
	messages.append({"id": id, "day": world.clock.day(), "read": false})
	out.append(SimEvent.new(&"message_received", world.clock.game_seconds, {"message": id, "from": String(m.get("from", ""))}))
	return out


func _effect(world: SimWorld, eff: Dictionary) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	if eff.has("flag"):
		flags[String(eff["flag"])] = int(eff.get("value", 1))
	if eff.has("integrity"):
		world.profile.integrity += int(eff["integrity"])
	if eff.has("rel"):
		var rl: Dictionary = eff["rel"]
		for t: String in SimSort.by_text_strings(rl.keys()):
			tracks[t] = clampi(rel_of(t) + int(rl[t]), StoryRules.REL_MIN, StoryRules.REL_MAX)
			out.append(SimEvent.new(&"relationship_changed", world.clock.game_seconds, {"track": t, "delta": int(rl[t]), "value": int(tracks[t])}))
	if eff.has("story_contract"):
		var c: Contract = spawn_story_contract(world, StringName(eff["story_contract"]))
		if c != null:
			out.append(SimEvent.new(&"story_contract_offered", world.clock.game_seconds, {"contract": String(c.id), "place": String(c.origin_place)}))
	if eff.has("xp"):
		out.append_array(RpgRules.add_xp(world, int(eff["xp"]), &"quest"))
	if eff.has("cash_inr"):
		var paise: int = int(eff["cash_inr"]) * 100
		if paise > 0:
			world.ledger.post(&"cash", &"freight_income", paise, &"story", world.clock.game_seconds, &"FIN_MEMO_STORY_REWARD")
		elif paise < 0:
			world.ledger.post(&"fees", &"cash", -paise, &"story", world.clock.game_seconds, &"FIN_MEMO_STORY_COST")
	if eff.has("message"):
		out.append_array(_message(world, String(eff["message"])))
	if eff.has("world_event"):
		out.append_array(world.events.start(world, String(eff["world_event"])))
	if eff.has("hours_policy"):
		var r: SimResult = BusinessCommands.SetHoursPolicy.new(StringName(eff["hours_policy"])).apply(world)
		if r.ok:
			out.append_array(r.events)
	if eff.has("dealer_listing"):
		var lid: String = String(eff["dealer_listing"])
		var ld: Dictionary = (story_data().get("story_listings", {}) as Dictionary).get(lid, {})
		if not ld.is_empty() and world.fleet.add_story_listing(world, TruckCatalog.shared(), lid, ld):
			out.append(SimEvent.new(&"story_listing_added", world.clock.game_seconds, {"listing": lid, "dealer": String(ld["dealer"]),
				"model": String(ld["model"]), "price": int(ld["price_inr"]) * 100}))
	if eff.has("story_driver"):
		out.append_array(_story_driver(world, String(eff["story_driver"])))
	if eff.has("ending") and ending == "":
		ending = String(eff["ending"])
		var ed: Dictionary = (story_data().get("endings", {}) as Dictionary).get(ending, {})
		out.append(SimEvent.new(&"campaign_ended", world.clock.game_seconds,
			{"ending": ending, "title_key": String(ed.get("title_key", ""))}))
	return out


## Adds a named story character to the company roster (e.g. Sandy after the
## interview scene). Needs a registered company; at most once per id.
func _story_driver(world: SimWorld, sid: String) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	var sd: Dictionary = (story_data().get("story_drivers", {}) as Dictionary).get(sid, {})
	if sd.is_empty() or not world.business.registered or flag("driver_" + sid) == 1:
		return out
	flags["driver_" + sid] = 1
	var d: Driver = Driver.new()
	d.id = world.ids.allocate(&"driver")
	d.name = String(sd["name"])
	d.female = bool(sd.get("female", false))
	d.age = int(sd.get("age", 24))
	d.place = StringName(sd.get("place", "dharashiv"))
	d.home_region = ContractRoutes.region_of(d.place)
	d.level = int(sd.get("level", 2))
	d.driving = float(sd.get("driving", 0.5))
	d.fuel_eff = float(sd.get("fuel_eff", 0.4))
	d.care = float(sd.get("care", 0.4))
	d.ghat = float(sd.get("ghat", 0.4))
	d.reliability = float(sd.get("reliability", 0.6))
	d.potential = float(sd.get("potential", 0.8))
	for t: Variant in sd.get("traits", []):
		d.traits.append(StringName(t as String))
	d.salary_month_paise = BusinessRules.salary_for_level(d.level)
	d.expectation_month_paise = d.salary_month_paise
	d.morale = float(BusinessData.shared().drivers()["start_morale"])
	d.hired_day = world.clock.day()
	world.business.add_driver(d)
	out.append(SimEvent.new(&"driver_hired", world.clock.game_seconds, {"driver": String(d.id), "name": d.name,
		"salary": d.salary_month_paise, "story": sid}))
	out.append_array(BusinessRules.update_stage(world))
	return out


## Places a scripted contract on its origin board. The cargo is the first of
## "cargo" / "cargo_options" the active truck can carry (else the first), so
## a story load fits the truck the player actually drives.
static func spawn_story_contract(world: SimWorld, sid: StringName) -> Contract:
	var s: Dictionary = (story_data().get("story_contracts", {}) as Dictionary).get(String(sid), {})
	if s.is_empty():
		return null
	var o: StringName = StringName(s["origin"])
	var dst: StringName = StringName(s["dest"])
	var c: Contract = Contract.new()
	c.id = world.ids.allocate(&"contract")
	c.origin = o
	c.dest = dst
	c.origin_place = StringName(cd().industry(o)["place"])
	c.dest_place = StringName(cd().industry(dst)["place"])
	var r: RoadRoute = ContractRoutes.route(c.origin_place, c.dest_place)
	c.econ_km = maxi(roundi(r.real_km), 1)
	c.route_hours = snappedf(r.hours, 0.01)
	c.ghat = ContractRoutes.crosses_ghat(r)
	for t: Variant in s.get("tags", []):
		c.tags.append(StringName(t as String))
	if not c.tags.has(&"story"):
		c.tags.append(&"story")
	c.tags.append(sid)
	var options: Array = s.get("cargo_options", [])
	if options.is_empty():
		options = [s["cargo"]]
	var ft: FleetTruck = world.fleet.active()
	var payload: float = 6000.0
	if ft != null:
		payload = maxf(ft.build_spec(TruckCatalog.shared()).max_payload_kg(), 100.0)
	var picked: bool = false
	for opt: Variant in options:
		c.cargo = StringName(opt as String)
		c.cargo_class = StringName(TruckCatalog.shared().cargo(c.cargo).get("class", "bulk"))
		# Rounded to 100 kg and never more than the truck carries, so a story
		# load always fits the truck it was offered to (small trucks included).
		var cap_kg: int = maxi(int(payload / 100.0) * 100, 100)
		c.weight_kg = clampi(int(roundf(payload * float(s.get("weight_frac", 1.0)) / 100.0)) * 100, 100, cap_kg)
		c.vclass = ContractPricing.class_for_weight(int(payload))
		if ft == null or ContractRules.truck_problem(c, ft).is_empty():
			picked = true
			break
	if not picked:
		c.cargo = StringName(options[0] as String)
		c.cargo_class = StringName(TruckCatalog.shared().cargo(c.cargo).get("class", "bulk"))
	c.tier = 1
	var pm: float = float(s.get("pay_mul", 1.0)) * world.events.pay_mul(ContractRoutes.region_of(c.origin_place))
	c.reward = ContractPricing.price(c.econ_km, c.weight_kg, c.cargo, c.cargo_class, c.vclass, {"premium": pm})
	c.deadline_h = snappedf(maxf(c.route_hours * float(s.get("deadline_mul", 2.0)) + 3.0, 6.0), 0.25)
	c.offered_at = world.clock.game_seconds
	c.expires_at = world.clock.game_seconds + int(s.get("expiry_h", STORY_CONTRACT_EXPIRY_H)) * SimClock.SECONDS_PER_HOUR
	var b: Dictionary = world.contracts.boards.get(c.origin_place, {"day": -1, "offers": []})
	(b["offers"] as Array).append(c)
	world.contracts.boards[c.origin_place] = b
	return c


## Marks every message read (opening the phone).
func read_all() -> int:
	var n: int = 0
	for m: Dictionary in messages:
		if not bool(m.get("read", false)):
			m["read"] = true
			n += 1
	return n


func serialize() -> Dictionary:
	return {"quests": quests.duplicate(true), "flags": flags.duplicate(true), "dialogue": dialogue.duplicate(true),
		"queue": queue.duplicate(), "started": started, "rel": tracks.duplicate(), "chapter": chapter,
		"messages": messages.duplicate(true), "ending": ending}


static func deserialize(d: Dictionary) -> StoryState:
	var s: StoryState = StoryState.new()
	s.quests = (d.get("quests", {}) as Dictionary).duplicate(true)
	for qid: Variant in s.quests:
		var q: Dictionary = s.quests[qid]
		if not q.has("contracts"):
			q["contracts"] = {}
	s.flags = (d.get("flags", {}) as Dictionary).duplicate(true)
	s.dialogue = (d.get("dialogue", {}) as Dictionary).duplicate(true)
	for q: Variant in d.get("queue", []):
		s.queue.append(String(q))
	s.started = bool(d.get("started", false))
	var rl: Dictionary = d.get("rel", {})
	for k: Variant in rl:
		s.tracks[String(k)] = int(rl[k])
	s.chapter = int(d.get("chapter", 0))
	for m: Variant in d.get("messages", []):
		var md: Dictionary = m
		s.messages.append({"id": String(md.get("id", "")), "day": int(md.get("day", 0)), "read": bool(md.get("read", false))})
	s.ending = String(d.get("ending", ""))
	return s
