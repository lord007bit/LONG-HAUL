class_name StatusBadge
extends PanelContainer
## Status pill: colour AND shape glyph (colour-blind safe) + String ID text.

enum Status { OK, WARN, ERROR, INFO }
const VARIATION: Dictionary = {Status.OK: &"BadgeOk", Status.WARN: &"BadgeWarn", Status.ERROR: &"BadgeError", Status.INFO: &"BadgeInfo"}
const GLYPH: Dictionary = {Status.OK: "●", Status.WARN: "▲", Status.ERROR: "■", Status.INFO: "◆"}

var status: Status = Status.INFO
var glyph_label: Label
var text_label: LocLabel


func _init(p_status: Status = Status.INFO, p_key: StringName = &"", p_args: Dictionary = {}) -> void:
	var row: HBoxContainer = Kit.hbox(4)
	add_child(row)
	glyph_label = Label.new()
	glyph_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	row.add_child(glyph_label)
	text_label = LocLabel.new(&"", {}, &"LabelCaption")
	text_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(text_label)
	set_status(p_status, p_key, p_args)


func set_status(p_status: Status, p_key: StringName = &"", p_args: Dictionary = {}) -> void:
	status = p_status
	theme_type_variation = VARIATION[status]
	glyph_label.text = GLYPH[status]
	if p_key != &"":
		text_label.set_key(p_key, p_args)
