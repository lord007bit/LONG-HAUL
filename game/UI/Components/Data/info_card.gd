class_name InfoCard
extends PanelContainer
## Title + body text card (both String IDs). Scene: info_card.tscn.

const SCENE: String = "res://UI/Components/Data/info_card.tscn"

@export var title_label: LocLabel
@export var body_label: LocLabel
@export var title_key: StringName = &"":
	set(v):
		title_key = v
		if title_label != null and v != &"":
			title_label.key = v
@export var body_key: StringName = &"":
	set(v):
		body_key = v
		if body_label != null and v != &"":
			body_label.key = v


static func create(p_title_key: StringName = &"", p_body_key: StringName = &"", body_args: Dictionary = {}) -> InfoCard:
	var c: InfoCard = Kit.instantiate(SCENE) as InfoCard
	c.set_content(p_title_key, p_body_key, body_args)
	return c


func set_content(p_title_key: StringName, p_body_key: StringName, body_args: Dictionary = {}) -> void:
	title_key = p_title_key
	body_key = p_body_key
	title_label.set_key(p_title_key)
	body_label.set_key(p_body_key, body_args)


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		title_key = title_key
		body_key = body_key
