class_name StoryRules
extends RefCounted
## Condition evaluation for the campaign (story-characters section 4: "conditions
## and effects are bound to game state"). A condition is a Dictionary; every
## key present must hold (AND). Keys:
##   level: int                 player level at least
##   flags: {name: value}       story flags equal
##   flags_not: {name: value}   story flags differ
##   integrity_min / integrity_max: int   hidden integrity axis
##   rel_min / rel_max: {track: int}      relationship tracks
##   stage: int                 company stage at least
##   registered: bool           company registered
##   trucks / drivers / depots: int       counts at least
##   quests: [id]               quests completed
##   policy: String             company hours policy
##   any: [condition]           at least one sub-condition holds (OR)
## Pure and static; reads the world, never writes it.

const REL_MIN: int = -100
const REL_MAX: int = 100


static func met(world: SimWorld, cond: Dictionary) -> bool:
	return unmet(world, cond).is_empty()


## The first condition that fails, as a reason the UI can render:
## {key: StringName, args: Dictionary}; {} when every condition holds.
static func unmet(world: SimWorld, cond: Dictionary) -> Dictionary:
	if cond.is_empty():
		return {}
	var s: StoryState = world.story
	if cond.has("level") and world.profile.level < int(cond["level"]):
		return {"key": &"STORY_REQ_LEVEL", "args": {"level": int(cond["level"])}}
	var fl: Dictionary = cond.get("flags", {})
	for f: String in fl:
		if s.flag(f) != int(fl[f]):
			return {"key": &"STORY_REQ_STORY", "args": {}}
	var fn: Dictionary = cond.get("flags_not", {})
	for f: String in fn:
		if s.flag(f) == int(fn[f]):
			return {"key": &"STORY_REQ_STORY", "args": {}}
	if cond.has("integrity_min") and world.profile.integrity < int(cond["integrity_min"]):
		return {"key": &"STORY_REQ_INTEGRITY", "args": {}}
	if cond.has("integrity_max") and world.profile.integrity > int(cond["integrity_max"]):
		return {"key": &"STORY_REQ_STORY", "args": {}}
	var rmin: Dictionary = cond.get("rel_min", {})
	for t: String in rmin:
		if s.rel(t) < int(rmin[t]):
			return {"key": &"STORY_REQ_REL", "args": {"who": {"key": "DLG_SPEAKER_" + t.to_upper()}}}
	var rmax: Dictionary = cond.get("rel_max", {})
	for t: String in rmax:
		if s.rel(t) > int(rmax[t]):
			return {"key": &"STORY_REQ_STORY", "args": {}}
	if cond.has("registered") and world.business.registered != bool(cond["registered"]):
		return {"key": &"STORY_REQ_REGISTERED", "args": {}}
	if cond.has("stage") and world.business.stage < int(cond["stage"]):
		return {"key": &"STORY_REQ_STAGE", "args": {"stage": int(cond["stage"])}}
	if cond.has("trucks") and world.fleet.trucks.size() < int(cond["trucks"]):
		return {"key": &"STORY_REQ_TRUCKS", "args": {"count": int(cond["trucks"])}}
	if cond.has("drivers") and world.business.drivers.size() < int(cond["drivers"]):
		return {"key": &"STORY_REQ_DRIVERS", "args": {"count": int(cond["drivers"])}}
	if cond.has("depots") and world.business.depots.depots.size() < int(cond["depots"]):
		return {"key": &"STORY_REQ_DEPOTS", "args": {"count": int(cond["depots"])}}
	for q: Variant in cond.get("quests", []):
		if s.quest_state(StringName(q as String)) != StoryState.COMPLETED:
			return {"key": &"STORY_REQ_STORY", "args": {}}
	if cond.has("policy") and String(world.business.hours_policy) != String(cond["policy"]):
		return {"key": &"STORY_REQ_STORY", "args": {}}
	var any: Array = cond.get("any", [])
	if not any.is_empty():
		var first: Dictionary = {}
		for sub: Variant in any:
			var r: Dictionary = unmet(world, sub as Dictionary)
			if r.is_empty():
				return {}
			if first.is_empty():
				first = r
		return first
	return {}


## Payload matching for objectives: plain values compare as text (str(), so
## bools read "true"/"false"); an Array
## payload value matches when it contains the wanted value (contract tags).
static func matches(where: Dictionary, payload: Dictionary) -> bool:
	for k: String in where:
		var have: Variant = payload.get(k, "")
		if have is Array:
			var found: bool = false
			for v: Variant in have as Array:
				found = found or str(v) == str(where[k])
			if not found:
				return false
		elif str(have) != str(where[k]):
			return false
	return true


## Numeric lower bounds on payload fields (e.g. {"econ_km": 300}).
static func at_least(mins: Dictionary, payload: Dictionary) -> bool:
	for k: String in mins:
		if float(payload.get(k, 0)) < float(mins[k]):
			return false
	return true
