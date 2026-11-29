class_name ReputationMeter
extends VBoxContainer
## Reputation −100..100 mapped to named tiers (rpg-progression §7).
## Scene: reputation_meter.tscn.

const SCENE: String = "res://UI/Components/Rpg/reputation_meter.tscn"
const TIERS: Array[Dictionary] = [
	{"min": -100, "key": &"RPG_REP_TIER_BLACKLISTED"},
	{"min": -40, "key": &"RPG_REP_TIER_DISTRUSTED"},
	{"min": -10, "key": &"RPG_REP_TIER_NEUTRAL"},
	{"min": 20, "key": &"RPG_REP_TIER_RELIABLE"},
	{"min": 50, "key": &"RPG_REP_TIER_TRUSTED"},
	{"min": 80, "key": &"RPG_REP_TIER_PREFERRED"},
]

@export var name_label: LocLabel
@export var tier_label: LocLabel
@export var bar: ProgressBar
@export var name_key: StringName = &"":
	set(v):
		name_key = v
		if name_label != null:
			name_label.key = v
@export_range(-100, 100) var value: int = 0:
	set(v):
		value = clampi(v, -100, 100)
		if bar != null:
			bar.value = value
			tier_label.set_key(tier_key(value))


static func create(p_name_key: StringName = &"") -> ReputationMeter:
	var r: ReputationMeter = Kit.instantiate(SCENE) as ReputationMeter
	r.name_key = p_name_key
	return r


static func tier_key(v: int) -> StringName:
	var key: StringName = TIERS[0]["key"]
	for t: Dictionary in TIERS:
		if v >= int(t["min"]):
			key = t["key"]
	return key


func set_value(v: int) -> void:
	value = v


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		name_key = name_key
		value = value
