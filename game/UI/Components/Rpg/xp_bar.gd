class_name XpBar
extends VBoxContainer
## Level + XP progress. VM: {level:int, xp:int, xp_to_next:int}. Scene: xp_bar.tscn.

signal level_changed(level: int)

const SCENE: String = "res://UI/Components/Rpg/xp_bar.tscn"

@export var level_label: LocLabel
@export var xp_label: LocLabel
@export var bar: ProgressBar
var level: int = 0


static func create() -> XpBar:
	return Kit.instantiate(SCENE) as XpBar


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
