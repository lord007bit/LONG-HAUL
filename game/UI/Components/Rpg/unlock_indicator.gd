class_name UnlockIndicator
extends HBoxContainer
## "Unlocks at level N" / "Unlocked" with a lock glyph. Scene: unlock_indicator.tscn.

const SCENE: String = "res://UI/Components/Rpg/unlock_indicator.tscn"

@export var glyph: Label
@export var label: LocLabel
@export_range(1, 50) var required_level: int = 1:
	set(v):
		required_level = v
		_render()
@export var unlocked: bool = false:
	set(v):
		unlocked = v
		_render()


static func create(p_required_level: int = 1) -> UnlockIndicator:
	var u: UnlockIndicator = Kit.instantiate(SCENE) as UnlockIndicator
	u.set_requirement(p_required_level, false)
	return u


func set_requirement(p_required_level: int, is_unlocked: bool) -> void:
	required_level = p_required_level
	unlocked = is_unlocked


func _render() -> void:
	if glyph == null:
		return
	glyph.text = "◆" if unlocked else "◇"
	if unlocked:
		label.set_key(&"RPG_UNLOCKED")
	else:
		label.set_key(&"RPG_UNLOCKS_AT_LEVEL", {"level": required_level})


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		_render()
