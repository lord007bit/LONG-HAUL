class_name StoryViews
extends RefCounted
## View-models for the dialogue screen, quest journal, phone and ending
## screen. String IDs and numbers only; the screens render them.


static func speaker_key(speaker: String) -> StringName:
	return StringName("DLG_SPEAKER_" + speaker.to_upper())


static func cd() -> CareerData:
	return CareerData.shared()


## The open dialogue node: {open, dialogue, speaker_key, line_key, chapter,
## choices: [{index, key, enabled, reason_key}], ends, queued}.
## {open: false} when nothing is open.
static func dialogue_vm(world: SimWorld) -> Dictionary:
	var s: StoryState = world.story
	var n: Dictionary = s.current_node()
	if n.is_empty():
		return {"open": false, "queued": s.queue.size()}
	var choices: Array[Dictionary] = []
	var i: int = 0
	for ch: Variant in n.get("choices", []):
		var chd: Dictionary = ch
		var why: Dictionary = StoryState.choice_unmet(world, chd)
		choices.append({"index": i, "key": StringName(chd.get("text", "")), "enabled": why.is_empty(),
			"reason_key": StringName(why.get("key", "")), "reason_args": why.get("args", {})})
		i += 1
	return {"open": true, "dialogue": StringName(s.dialogue.get("id", "")), "speaker_key": speaker_key(String(n.get("speaker", ""))),
		"speaker": StringName("char." + String(n.get("speaker", ""))) if String(n.get("speaker", "")) != "" else &"",
		"line_key": StringName(n.get("line", "")), "choices": choices, "ends": bool(n.get("end", false)) or String(n.get("next", "")) == "",
		"queued": s.queue.size()}


## One quest for the journal: {id, title_key, desc_key, chapter, kind, state,
## objectives: [{key, progress, count}], xp, place_key, target_key}.
static func quest_vm(world: SimWorld, id: StringName) -> Dictionary:
	var st: String = world.story.quest_state(id)
	var q: Dictionary = cd().quest(id)
	var prog: Array = (world.story.quests.get(String(id), {}) as Dictionary).get("progress", [])
	var objs: Array[Dictionary] = []
	var k: int = 0
	for o: Variant in q.get("objectives", []):
		var od: Dictionary = o as Dictionary
		var need: int = int(od.get("count", 1))
		var have: int = need if st == StoryState.COMPLETED else (int(prog[k]) if k < prog.size() else 0)
		objs.append({"key": StringName(od.get("key", "")), "progress": mini(have, need), "count": need})
		k += 1
	var place: String = String(q.get("place", ""))
	var target: String = ""
	for t: Dictionary in world.story.targets(world):
		if String(t["quest"]) == String(id):
			target = String(t["place"])
			break
	return {"id": id, "title_key": StringName(q.get("title_key", "")), "desc_key": StringName(q.get("desc_key", "")),
		"chapter": int(q.get("chapter", 1)), "kind": StringName(q.get("kind", "main")), "state": StringName(st), "objectives": objs,
		"xp": int((q.get("reward", {}) as Dictionary).get("xp", 0)),
		"place_key": place_key(place), "target_key": place_key(target)}


static func place_key(place: String) -> StringName:
	if place == "":
		return &""
	return StringName((WorldData.shared().places.get(StringName(place), {}) as Dictionary).get("name_key", ""))


## Quest log: active quests first, then leads (available), then completed
## (data order within each). Locked quests are hidden (no spoilers).
## `kind` filters ("main", "side" or "" for both).
static func quests_vm(world: SimWorld, kind: String = "") -> Array[Dictionary]:
	var active: Array[Dictionary] = []
	var leads: Array[Dictionary] = []
	var done: Array[Dictionary] = []
	for id: StringName in cd().quest_ids():
		var st: String = world.story.quest_state(id)
		if st == StoryState.LOCKED:
			continue
		if kind != "" and String(cd().quest(id).get("kind", "main")) != kind:
			continue
		var vm: Dictionary = quest_vm(world, id)
		if st == StoryState.COMPLETED:
			done.append(vm)
		elif st == StoryState.AVAILABLE:
			leads.append(vm)
		else:
			active.append(vm)
	active.append_array(leads)
	active.append_array(done)
	return active


## Chapter header: {chapter, title_key, subtitle_key, main_done, main_total}.
## Story pins for the world map: one entry per town the story points to,
## {place, main (any main-quest target there), lines [{key, args}]} with a
## tooltip line per quest ("Story load: …" for a waiting story contract,
## "Story: …" for a lead to trigger in town). Sorted by place id.
static func map_targets(world: SimWorld) -> Array[Dictionary]:
	var by_place: Dictionary = {}
	for tg: Dictionary in world.story.targets(world):
		var place: String = String(tg["place"])
		var qd: Dictionary = cd().quest(StringName(tg["quest"]))
		var e: Dictionary = by_place.get(place, {"place": StringName(place), "main": false, "lines": [] as Array[Dictionary]})
		if String(qd.get("kind", "main")) == "main":
			e["main"] = true
		var key: StringName = &"MAP_PIN_STORY_PICKUP" if String(tg["kind"]) == "pickup" else &"MAP_PIN_STORY_LEAD"
		(e["lines"] as Array[Dictionary]).append({"key": key, "args": {"quest": StringName(qd["title_key"])}})
		by_place[place] = e
	var out: Array[Dictionary] = []
	for place: String in SimSort.by_text_strings(by_place.keys()):
		out.append(by_place[place])
	return out


static func chapter_vm(world: SimWorld) -> Dictionary:
	var n: int = maxi(world.story.chapter, 1)
	var ch: Dictionary = StoryState.chapter_def(n)
	var done: int = 0
	var total: int = 0
	for id: StringName in cd().quest_ids():
		var q: Dictionary = cd().quest(id)
		if int(q.get("chapter", 1)) != n or String(q.get("kind", "main")) != "main":
			continue
		total += 1
		done += 1 if world.story.quest_state(id) == StoryState.COMPLETED else 0
	return {"chapter": n, "title_key": StringName(ch.get("title_key", "")), "subtitle_key": StringName(ch.get("subtitle_key", "")),
		"main_done": done, "main_total": total}


## Relationship tracks of the people met: [{track, name_key, value, band_key}].
static func relationships_vm(world: SimWorld) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for t: Variant in cd().story.get("rel_tracks", []):
		var track: String = String(t)
		if not world.story.tracks.has(track):
			continue
		var v: int = world.story.rel_of(track)
		out.append({"track": StringName(track), "name_key": speaker_key(track), "value": v, "band_key": rel_band_key(v)})
	return out


static func rel_band_key(v: int) -> StringName:
	if v >= 40:
		return &"STORY_REL_CLOSE"
	if v >= 15:
		return &"STORY_REL_WARM"
	if v > -15:
		return &"STORY_REL_NEUTRAL"
	if v > -40:
		return &"STORY_REL_COOL"
	return &"STORY_REL_HOSTILE"


## Phone: messages newest first [{id, from_key, text_key, day, read}].
static func messages_vm(world: SimWorld) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var defs: Dictionary = cd().story.get("messages", {})
	for i: int in range(world.story.messages.size() - 1, -1, -1):
		var m: Dictionary = world.story.messages[i]
		var d: Dictionary = defs.get(String(m["id"]), {})
		out.append({"id": StringName(m["id"]), "from_key": speaker_key(String(d.get("from", ""))), "text_key": StringName(d.get("key", "")),
			"day": int(m["day"]), "read": bool(m["read"])})
	return out


## Active world events: [{id, title_key, desc_key, days_left}].
static func world_events_vm(world: SimWorld) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in SimSort.by_text_strings(world.events.active.keys()):
		var d: Dictionary = WorldEventState.def(id)
		out.append({"id": StringName(id), "title_key": StringName(d.get("title_key", "")), "desc_key": StringName(d.get("desc_key", "")),
			"days_left": maxi(int((world.events.active[id] as Dictionary)["end"]) - world.clock.day(), 0)})
	return out


## Ending screen: {ended, ending, title_key, body_keys: [..], integrity_key}.
static func ending_vm(world: SimWorld) -> Dictionary:
	var id: String = world.story.ending
	if id == "":
		return {"ended": false}
	var e: Dictionary = (cd().story.get("endings", {}) as Dictionary).get(id, {})
	var body: Array[StringName] = []
	for b: Variant in e.get("body", []):
		var bd: Dictionary = b
		if StoryRules.met(world, bd.get("requires", {})):
			body.append(StringName(bd["key"]))
	return {"ended": true, "ending": StringName(id), "title_key": StringName(e.get("title_key", "")), "body_keys": body,
		"stats": {"level": world.profile.level, "trucks": world.fleet.trucks.size(), "drivers": world.business.drivers.size(),
			"depots": world.business.depots.depots.size(), "days": world.clock.day()}}


## Toasts for story events: [[key, args], ...]. The journal and the open-world
## HUD both use it; in the world, conversations wait until the player parks
## and opens the journal (story-characters §6: calls only when parked).
static func toasts(e: SimEvent) -> Array[Array]:
	var out: Array[Array] = []
	var p: Dictionary = e.payload
	match e.type:
		&"quest_completed":
			out.append([&"STY_TOAST_QUEST_DONE", {"title": StringName(p.get("title_key", ""))}])
		&"quest_available":
			out.append([&"STORY_TOAST_LEAD", {"title": StringName(p.get("title_key", "")), "place": place_key(String(p.get("place", "")))}])
		&"story_contract_offered":
			out.append([&"STORY_TOAST_PICKUP", {"place": place_key(String(p.get("place", "")))}])
		&"chapter_started":
			out.append([&"STORY_TOAST_CHAPTER", {"chapter": int(p.get("chapter", 1)), "title": StringName(p.get("title_key", ""))}])
		&"message_received":
			out.append([&"STORY_TOAST_MESSAGE", {"from": speaker_key(String(p.get("from", "")))}])
		&"world_event_started":
			out.append([&"STORY_TOAST_EVENT", {"title": StringName(p.get("title_key", ""))}])
		&"campaign_ended":
			out.append([&"STORY_TOAST_ENDING", {"title": StringName(p.get("title_key", ""))}])
	return out
