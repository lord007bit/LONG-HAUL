class_name EmptyState
extends PanelContainer
## Shown instead of an empty list: title, explanation and an optional action.
## Scene: empty_state.tscn (action button wired in the scene).

signal action_pressed

const SCENE: String = "res://UI/Components/General/empty_state.tscn"

@export var title_label: LocLabel
@export var body_label: LocLabel
@export var action_button: LocButton
@export var title_key: StringName = &"UI_COMMON_EMPTY_TITLE":
	set(v):
		title_key = v
		if title_label != null:
			title_label.key = v
@export var body_key: StringName = &"UI_COMMON_EMPTY_BODY":
	set(v):
		body_key = v
		if body_label != null:
			body_label.key = v
## Empty = no action button.
@export var action_key: StringName = &"":
	set(v):
		action_key = v
		if action_button != null:
			action_button.key = v
			action_button.visible = v != &""


static func create(p_title_key: StringName = &"UI_COMMON_EMPTY_TITLE", p_body_key: StringName = &"UI_COMMON_EMPTY_BODY", p_action_key: StringName = &"") -> EmptyState:
	var e: EmptyState = Kit.instantiate(SCENE) as EmptyState
	e.title_key = p_title_key
	e.body_key = p_body_key
	e.action_key = p_action_key
	return e


func set_action(p_action_key: StringName) -> void:
	action_key = p_action_key


func _on_action_pressed() -> void:
	action_pressed.emit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		title_key = title_key
		body_key = body_key
		action_key = action_key
