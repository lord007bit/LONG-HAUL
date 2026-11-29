class_name UnlockIndicator
extends HBoxContainer
## "Unlocks at level N" / "Unlocked" with a lock glyph.

var glyph: Label
var label: LocLabel
var unlocked: bool = false


func _init(required_level: int = 1) -> void:
	glyph = Label.new()
	glyph.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	add_child(glyph)
	label = LocLabel.new(&"", {}, &"LabelCaption")
	add_child(label)
	set_requirement(required_level, false)


func set_requirement(required_level: int, is_unlocked: bool) -> void:
	unlocked = is_unlocked
	glyph.text = "◆" if unlocked else "◇"
	if unlocked:
		label.set_key(&"RPG_UNLOCKED")
	else:
		label.set_key(&"RPG_UNLOCKS_AT_LEVEL", {"level": required_level})
