class_name RpgProfile
extends RefCounted
## The owner-driver's RPG state (rpg-progression sections 2-9): background,
## level and XP, attributes, skill ranks, specialisations, reputation
## (professional, per customer, per region), lifetime stats, achievements and
## the driver's fatigue. Rules live in RpgRules; changes go through commands.

var background: StringName = &"khalasi"
## True once the first contract is accepted (the background is then fixed).
var background_locked: bool = false
var level: int = 1
## XP towards the next level, and lifetime XP.
var xp: int = 0
var xp_total: int = 0
var attributes: Dictionary = {}       # StringName -> int
var attr_points: int = 0
var skill_points: int = 0
var skills: Dictionary = {}           # StringName node -> int rank
var specialisations: Array[StringName] = []
## Professional reputation 0..100; customer and regional standing -100..100.
var professional: float = 10.0
var customers: Dictionary = {}        # StringName industry -> float
var regions: Dictionary = {}          # StringName region -> float
## Lifetime counters (achievements read these by name).
var stats: Dictionary = {}            # String -> float
## Distinct-value sets (customers served, regions delivered, cargo classes ...).
var sets: Dictionary = {}             # String -> Array[String] (sorted)
var achievements: Dictionary = {}     # StringName -> int day unlocked
## Fatigue 0..100 and driving-hours bookkeeping (rest advice: 5 h / 8 h).
var fatigue: float = 0.0
var drive_cont_s: int = 0
var drive_today_s: int = 0
var drive_day: int = 0
## Hidden integrity axis for story choices (story-characters section 3).
var integrity: int = 0
## Recently delivered lanes ("from|to" -> day) for the repeat-XP reduction.
var recent_lanes: Dictionary = {}


func rank(node_id: StringName) -> int:
	return int(skills.get(node_id, 0))


func attr(id: StringName) -> int:
	return int(attributes.get(id, 0))


func stat(id: String) -> float:
	return float(stats.get(id, 0.0))


func add_stat(id: String, v: float) -> void:
	stats[id] = stat(id) + v


func max_stat(id: String, v: float) -> void:
	stats[id] = maxf(stat(id), v)


## Adds a value to a distinct set; returns true if it was new.
func add_to_set(set_id: String, v: String) -> bool:
	var arr: Array = sets.get(set_id, [])
	if arr.has(v):
		return false
	arr.append(v)
	arr.sort()
	sets[set_id] = arr
	return true


func set_size(set_id: String) -> int:
	return (sets.get(set_id, []) as Array).size()


func in_set(set_id: String, v: String) -> bool:
	return (sets.get(set_id, []) as Array).has(v)


func customer_rel(id: StringName) -> float:
	return float(customers.get(id, 0.0))


func region_rel(id: StringName) -> float:
	return float(regions.get(id, 0.0))


func serialize() -> Dictionary:
	var a: Dictionary = {}
	for k: StringName in attributes:
		a[String(k)] = int(attributes[k])
	var s: Dictionary = {}
	for k: StringName in skills:
		s[String(k)] = int(skills[k])
	var sp: Array[String] = []
	for x: StringName in specialisations:
		sp.append(String(x))
	var c: Dictionary = {}
	for k: StringName in customers:
		c[String(k)] = float(customers[k])
	var r: Dictionary = {}
	for k: StringName in regions:
		r[String(k)] = float(regions[k])
	var ach: Dictionary = {}
	for k: StringName in achievements:
		ach[String(k)] = int(achievements[k])
	return {"background": String(background), "background_locked": background_locked, "level": level, "xp": xp,
		"xp_total": xp_total, "attributes": a, "attr_points": attr_points, "skill_points": skill_points, "skills": s,
		"specialisations": sp, "professional": professional, "customers": c, "regions": r,
		"stats": stats.duplicate(true), "sets": sets.duplicate(true), "achievements": ach, "fatigue": fatigue,
		"drive_cont_s": drive_cont_s, "drive_today_s": drive_today_s, "drive_day": drive_day, "integrity": integrity,
		"recent_lanes": recent_lanes.duplicate(true)}


static func deserialize(d: Dictionary) -> RpgProfile:
	var p: RpgProfile = RpgProfile.new()
	p.background = StringName(d.get("background", "khalasi"))
	p.background_locked = bool(d.get("background_locked", false))
	p.level = int(d.get("level", 1))
	p.xp = int(d.get("xp", 0))
	p.xp_total = int(d.get("xp_total", 0))
	for k: String in d.get("attributes", {}):
		p.attributes[StringName(k)] = int(d["attributes"][k])
	p.attr_points = int(d.get("attr_points", 0))
	p.skill_points = int(d.get("skill_points", 0))
	for k: String in d.get("skills", {}):
		p.skills[StringName(k)] = int(d["skills"][k])
	for x: Variant in d.get("specialisations", []):
		p.specialisations.append(StringName(x as String))
	p.professional = float(d.get("professional", 10.0))
	for k: String in d.get("customers", {}):
		p.customers[StringName(k)] = float(d["customers"][k])
	for k: String in d.get("regions", {}):
		p.regions[StringName(k)] = float(d["regions"][k])
	p.stats = (d.get("stats", {}) as Dictionary).duplicate(true)
	p.sets = (d.get("sets", {}) as Dictionary).duplicate(true)
	for k: String in d.get("achievements", {}):
		p.achievements[StringName(k)] = int(d["achievements"][k])
	p.fatigue = float(d.get("fatigue", 0.0))
	p.drive_cont_s = int(d.get("drive_cont_s", 0))
	p.drive_today_s = int(d.get("drive_today_s", 0))
	p.drive_day = int(d.get("drive_day", 0))
	p.integrity = int(d.get("integrity", 0))
	p.recent_lanes = (d.get("recent_lanes", {}) as Dictionary).duplicate(true)
	return p
