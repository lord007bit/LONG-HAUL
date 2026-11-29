class_name XpBar
extends VBoxContainer
## Level + XP progress. VM: {level:int, xp:int, xp_to_next:int}

signal level_changed(level: int)

var level_label: LocLabel
var xp_label: LocLabel
var bar: ProgressBar
var level: int = 0


func _init() -> void:
	var head: HBoxContainer = Kit.hbox()
	add_child(head)
	level_label = LocLabel.new(&"", {}, &"LabelHeading")
	Kit.expand(level_label)
	head.add_child(level_label)
	xp_label = LocLabel.new(&"", {}, &"LabelCaption")
	xp_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	head.add_child(xp_label)
	bar = ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 10)
	add_child(bar)


func bind(vm: Dictionary) -> void:
	var new_level: int = int(vm.get("level", 1))
	var xp: int = int(vm.get("xp", 0))
	var to_next: int = maxi(int(vm.get("xp_to_next", 1)), 1)
	level_label.set_key(&"RPG_LEVEL_N", {"level": new_level})
	xp_label.set_key(&"RPG_XP_PROGRESS", {"xp": xp, "next": to_next})
	bar.max_value = to_next
	bar.value = clampi(xp, 0, to_next)
	if new_level != level:
		level = new_level
		level_changed.emit(level)
