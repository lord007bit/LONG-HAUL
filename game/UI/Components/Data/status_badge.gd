class_name StatusBadge
extends PanelContainer
## Status pill: colour AND shape glyph (colour-blind safe) + String ID text.
## Scene: status_badge.tscn. `status` and `text_key` are Inspector properties.

enum Status { OK, WARN, ERROR, INFO }
const SCENE: String = "res://UI/Components/Data/status_badge.tscn"
const VARIATION: Dictionary = {Status.OK: &"BadgeOk", Status.WARN: &"BadgeWarn", Status.ERROR: &"BadgeError", Status.INFO: &"BadgeInfo"}
const GLYPH: Dictionary = {Status.OK: "●", Status.WARN: "▲", Status.ERROR: "■", Status.INFO: "◆"}

@export var glyph_label: Label
@export var text_label: LocLabel
@export var status: Status = Status.INFO:
	set(v):
		status = v
		_apply_status()
@export var text_key: StringName = &"":
	set(v):
		text_key = v
		if text_label != null and v != &"":
			text_label.key = v


static func create(p_status: Status = Status.INFO, p_key: StringName = &"", p_args: Dictionary = {}) -> StatusBadge:
	var b: StatusBadge = Kit.instantiate(SCENE) as StatusBadge
	b.set_status(p_status, p_key, p_args)
	return b


func set_status(p_status: Status, p_key: StringName = &"", p_args: Dictionary = {}) -> void:
	status = p_status
	if p_key != &"":
		text_key = p_key
		text_label.set_key(p_key, p_args)


func _apply_status() -> void:
	theme_type_variation = VARIATION[status]
	if glyph_label != null:
		glyph_label.text = GLYPH[status]


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		_apply_status()
		text_key = text_key
