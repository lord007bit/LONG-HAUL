class_name StoryViews
extends RefCounted
## View-models for the dialogue screen and quest log. String IDs and
## numbers only; the screen renders them.


static func speaker_key(speaker: String) -> StringName:
	return StringName("DLG_SPEAKER_" + speaker.to_upper())


## The open dialogue node: {open, dialogue, speaker_key, line_key,
## choices: [{index, key}], queued}. {open: false} when nothing is open.
static func dialogue_vm(world: SimWorld) -> Dictionary:
	var s: StoryState = world.story
	var n: Dictionary = s.current_node()
	if n.is_empty():
		return {"open": false, "queued": s.queue.size()}
	var choices: Array[Dictionary] = []
	var i: int = 0
	for ch: Variant in n.get("choices", []):
		choices.append({"index": i, "key": StringName((ch as Dictionary).get("text", ""))})
		i += 1
	return {"open": true, "dialogue": StringName(s.dialogue.get("id", "")), "speaker_key": speaker_key(String(n.get("speaker", ""))),
		"line_key": StringName(n.get("line", "")), "choices": choices, "ends": bool(n.get("end", false)) or String(n.get("next", "")) == "",
		"queued": s.queue.size()}


## Quest log: active quests first, then completed (data order within each).
## Locked quests are hidden (no spoilers).
static func quests_vm(world: SimWorld) -> Array[Dictionary]:
	var active: Array[Dictionary] = []
	var done: Array[Dictionary] = []
	var cd: CareerData = CareerData.shared()
	for id: StringName in cd.quest_ids():
		var st: String = world.story.quest_state(id)
		if st == StoryState.LOCKED:
			continue
		var q: Dictionary = cd.quest(id)
		var prog: Array = (world.story.quests.get(String(id), {}) as Dictionary).get("progress", [])
		var objs: Array[Dictionary] = []
		var k: int = 0
		for o: Variant in q.get("objectives", []):
			var od: Dictionary = o as Dictionary
			var need: int = int(od.get("count", 1))
			var have: int = need if st == StoryState.COMPLETED else (int(prog[k]) if k < prog.size() else 0)
			objs.append({"key": StringName(od.get("key", "")), "progress": mini(have, need), "count": need})
			k += 1
		var vm: Dictionary = {"id": id, "title_key": StringName(q.get("title_key", "")), "chapter": int(q.get("chapter", 1)),
			"state": StringName(st), "objectives": objs, "xp": int((q.get("reward", {}) as Dictionary).get("xp", 0))}
		if st == StoryState.COMPLETED:
			done.append(vm)
		else:
			active.append(vm)
	active.append_array(done)
	return active
