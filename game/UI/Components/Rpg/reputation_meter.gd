class_name ReputationMeter
extends VBoxContainer
## Reputation −100..100 mapped to named tiers (rpg-progression §7).

const TIERS: Array[Dictionary] = [
	{"min": -100, "key": &"RPG_REP_TIER_BLACKLISTED"},
	{"min": -40, "key": &"RPG_REP_TIER_DISTRUSTED"},
	{"min": -10, "key": &"RPG_REP_TIER_NEUTRAL"},
	{"min": 20, "key": &"RPG_REP_TIER_RELIABLE"},
	{"min": 50, "key": &"RPG_REP_TIER_TRUSTED"},
	{"min": 80, "key": &"RPG_REP_TIER_PREFERRED"},
]

var name_label: LocLabel
var tier_label: LocLabel
var bar: ProgressBar
var value: int = 0


func _init(name_key: StringName = &"") -> void:
	var head: HBoxContainer = Kit.hbox()
	add_child(head)
	name_label = LocLabel.new(name_key)
	Kit.expand(name_label)
	head.add_child(name_label)
	tier_label = LocLabel.new(&"", {}, &"LabelCaption")
	tier_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	head.add_child(tier_label)
	bar = ProgressBar.new()
	bar.min_value = -100
	bar.max_value = 100
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 8)
	add_child(bar)
	set_value(0)


static func tier_key(v: int) -> StringName:
	var key: StringName = TIERS[0]["key"]
	for t: Dictionary in TIERS:
		if v >= int(t["min"]):
			key = t["key"]
	return key


func set_value(v: int) -> void:
	value = clampi(v, -100, 100)
	bar.value = value
	tier_label.set_key(tier_key(value))
