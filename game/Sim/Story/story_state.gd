class_name StoryState
extends RefCounted
## Quest-engine core (story-characters section 4). Quests are small state
## machines (locked -> active -> completed) whose objectives advance on typed
## Sim events, optionally filtered by payload fields ("where"). Dialogues are
## graphs of String IDs with choices whose effects set flags, move the hidden
## integrity axis or spawn story contracts. Stage 4 ships the Chapter 1
## opening as content; the campaign arrives in Stage 6.

const LOCKED: String = "locked"
const ACTIVE: String = "active"
const COMPLETED: String = "completed"

var quests: Dictionary = {}           # String id -> {"state", "progress": Array[int]}
var flags: Dictionary = {}            # String -> int
var dialogue: Dictionary = {}         # {"id", "node"} while one is open
var queue: Array[String] = []         # dialogues waiting to be shown
var started: bool = false


static func cd() -> CareerData:
	return CareerData.shared()


func quest_state(id: StringName) -> String:
	return String((quests.get(String(id), {}) as Dictionary).get("state", LOCKED))


func flag(id: String) -> int:
	return int(flags.get(id, 0))


## Starts the campaign: every quest with no prerequisites becomes active.
func start(world: SimWorld) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	if started:
		return out
	started = true
	for id: StringName in cd().quest_ids():
		if not quests.has(String(id)):
			quests[String(id)] = {"state": LOCKED, "progress": _zeros(id)}
	out.append_array(_unlock_ready(world))
	return out


func _zeros(id: StringName) -> Array:
	var a: Array = []
	for _o: Variant in cd().quest(id).get("objectives", []):
		a.append(0)
	return a


func _unlock_ready(world: SimWorld) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	for id: StringName in cd().quest_ids():
		var q: Dictionary = quests.get(String(id), {})
		if q.is_empty() or String(q["state"]) != LOCKED:
			continue
		var ready: bool = true
		for a: Variant in cd().quest(id).get("after", []):
			ready = ready and quest_state(StringName(a as String)) == COMPLETED
		if ready:
			q["state"] = ACTIVE
			out.append(SimEvent.new(&"quest_started", world.clock.game_seconds,
				{"quest": String(id), "title_key": String(cd().quest(id)["title_key"])}))
			var dlg: String = String(cd().quest(id).get("start_dialogue", ""))
			if dlg != "":
				out.append_array(_queue_dialogue(world, dlg))
	return out


func _queue_dialogue(world: SimWorld, dlg: String) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	if cd().dialogue(StringName(dlg)).is_empty():
		return out
	if dialogue.is_empty():
		dialogue = {"id": dlg, "node": String(cd().dialogue(StringName(dlg))["start"])}
		out.append(SimEvent.new(&"dialogue_opened", world.clock.game_seconds, {"dialogue": dlg}))
	else:
		queue.append(dlg)
	return out


## Advances objectives on one event; returns follow-up events.
func observe(world: SimWorld, e: SimEvent) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	if not started:
		return out
	for id: StringName in cd().quest_ids():
		var q: Dictionary = quests.get(String(id), {})
		if q.is_empty() or String(q["state"]) != ACTIVE:
			continue
		var objs: Array = cd().quest(id).get("objectives", [])
		var prog: Array = q["progress"]
		var changed: bool = false
		for i: int in objs.size():
			var o: Dictionary = objs[i]
			if StringName(o["event"]) != e.type or int(prog[i]) >= int(o["count"]):
				continue
			if _matches(o.get("where", {}), e.payload):
				prog[i] = int(prog[i]) + 1
				changed = true
		if not changed:
			continue
		var done: bool = true
		for i: int in objs.size():
			done = done and int(prog[i]) >= int((objs[i] as Dictionary)["count"])
		if done:
			out.append_array(_complete(world, id))
		else:
			out.append(SimEvent.new(&"quest_progress", world.clock.game_seconds, {"quest": String(id)}))
	if not out.is_empty():
		out.append_array(_unlock_ready(world))
	return out


## True when delivering `c` would advance an active quest objective (the
## job board marks such offers; the balance bot follows them).
func advances_quest(c: Contract) -> bool:
	var payload: Dictionary = {"cargo": String(c.cargo), "origin": String(c.origin), "origin_tag": ContractCommands._origin_tag(c),
		"dest": String(c.dest), "contract": String(c.id)}
	for qid: String in quests:
		if String((quests[qid] as Dictionary)["state"]) != ACTIVE:
			continue
		for o: Variant in cd().quest(StringName(qid)).get("objectives", []):
			var od: Dictionary = o
			if String(od["event"]) == "contract_completed" and _matches(od.get("where", {}), payload):
				return true
	return false


static func _matches(where: Dictionary, payload: Dictionary) -> bool:
	for k: String in where:
		if String(payload.get(k, "")) != String(where[k]):
			return false
	return true


func _complete(world: SimWorld, id: StringName) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	var q: Dictionary = quests[String(id)]
	q["state"] = COMPLETED
	var reward: Dictionary = cd().quest(id).get("reward", {})
	out.append(SimEvent.new(&"quest_completed", world.clock.game_seconds,
		{"quest": String(id), "title_key": String(cd().quest(id)["title_key"]), "xp": int(reward.get("xp", 0))}))
	out.append_array(RpgRules.add_xp(world, int(reward.get("xp", 0)), &"quest"))
	var fl: Dictionary = reward.get("flags", {})
	for f: String in fl:
		flags[f] = int(fl[f])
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
	for eff: Variant in n.get("effects", []):
		events.append_array(_effect(world, eff as Dictionary))
	if not choices.is_empty():
		if choice < 0 or choice >= choices.size():
			return SimResult.failure(&"ERR_STORY_BAD_CHOICE")
		var ch: Dictionary = choices[choice]
		for eff: Variant in ch.get("effects", []):
			events.append_array(_effect(world, eff as Dictionary))
		next = String(ch.get("next", ""))
		events.append(SimEvent.new(&"dialogue_choice", world.clock.game_seconds, {"dialogue": String(dialogue["id"]), "choice": choice}))
	if bool(n.get("end", false)) or next == "":
		var finished: String = String(dialogue["id"])
		dialogue = {}
		events.append(SimEvent.new(&"dialogue_finished", world.clock.game_seconds, {"dialogue": finished}))
		if not queue.is_empty():
			var nxt: String = queue.pop_front()
			dialogue = {"id": nxt, "node": String(cd().dialogue(StringName(nxt))["start"])}
			events.append(SimEvent.new(&"dialogue_opened", world.clock.game_seconds, {"dialogue": nxt}))
	else:
		dialogue["node"] = next
	return SimResult.success(events)


func _effect(world: SimWorld, eff: Dictionary) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	if eff.has("flag"):
		flags[String(eff["flag"])] = int(eff.get("value", 1))
	if eff.has("integrity"):
		world.profile.integrity += int(eff["integrity"])
	if eff.has("story_contract"):
		var c: Contract = spawn_story_contract(world, StringName(eff["story_contract"]))
		if c != null:
			out.append(SimEvent.new(&"story_contract_offered", world.clock.game_seconds, {"contract": String(c.id), "place": String(c.origin_place)}))
	return out


## Places a scripted contract on its origin board (72 h expiry).
static func spawn_story_contract(world: SimWorld, sid: StringName) -> Contract:
	var s: Dictionary = (cd().story.get("story_contracts", {}) as Dictionary).get(String(sid), {})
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
	c.cargo = StringName(s["cargo"])
	c.cargo_class = StringName(TruckCatalog.shared().cargo(c.cargo).get("class", "bulk"))
	var r: RoadRoute = ContractRoutes.route(c.origin_place, c.dest_place)
	c.econ_km = maxi(roundi(r.real_km), 1)
	c.route_hours = snappedf(r.hours, 0.01)
	c.ghat = ContractRoutes.crosses_ghat(r)
	var payload: float = 6000.0
	var ft: FleetTruck = world.fleet.active()
	if ft != null:
		payload = ft.build_spec(TruckCatalog.shared()).max_payload_kg()
	c.weight_kg = int(roundf(payload * float(s.get("weight_frac", 1.0)) / 100.0)) * 100
	c.vclass = ContractPricing.class_for_weight(int(payload))
	for t: Variant in s.get("tags", []):
		c.tags.append(StringName(t as String))
	c.tier = 1
	c.reward = ContractPricing.price(c.econ_km, c.weight_kg, c.cargo, c.cargo_class, c.vclass, {"premium": float(s.get("pay_mul", 1.0))})
	c.deadline_h = snappedf(maxf(c.route_hours * 2.0 + 3.0, 6.0), 0.25)
	c.offered_at = world.clock.game_seconds
	c.expires_at = world.clock.game_seconds + 72 * SimClock.SECONDS_PER_HOUR
	var b: Dictionary = world.contracts.boards.get(c.origin_place, {"day": -1, "offers": []})
	(b["offers"] as Array).append(c)
	world.contracts.boards[c.origin_place] = b
	return c


func serialize() -> Dictionary:
	return {"quests": quests.duplicate(true), "flags": flags.duplicate(true), "dialogue": dialogue.duplicate(true),
		"queue": queue.duplicate(), "started": started}


static func deserialize(d: Dictionary) -> StoryState:
	var s: StoryState = StoryState.new()
	s.quests = (d.get("quests", {}) as Dictionary).duplicate(true)
	s.flags = (d.get("flags", {}) as Dictionary).duplicate(true)
	s.dialogue = (d.get("dialogue", {}) as Dictionary).duplicate(true)
	for q: Variant in d.get("queue", []):
		s.queue.append(String(q))
	s.started = bool(d.get("started", false))
	return s
