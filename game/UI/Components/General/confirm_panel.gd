class_name ConfirmPanel
extends KitDialog
## Confirmation with a consequence preview slot. The safe choice (cancel) has
## focus by default (ui-ux-plan §5.2: confirm defaults are safe).
## Scene: confirm_panel.tscn (inherits dialog.tscn; adds the body, the
## consequence box and the Cancel / Confirm buttons).

signal confirmed
signal cancelled

const CONFIRM_SCENE: String = "res://UI/Components/General/confirm_panel.tscn"
const RESULT_CONFIRM: StringName = &"confirm"

@export var body_label: LocLabel
@export var consequence_box: VBoxContainer
@export var confirm_button: LocButton
@export var body_key: StringName = &"":
	set(v):
		body_key = v
		if body_label != null:
			body_label.key = v
@export var confirm_key: StringName = &"UI_COMMON_CONFIRM":
	set(v):
		confirm_key = v
		if confirm_button != null:
			confirm_button.key = v
## Destructive action: the confirm button uses the danger style.
@export var danger: bool = false:
	set(v):
		danger = v
		if confirm_button != null:
			confirm_button.theme_type_variation = &"ButtonDanger" if v else &"ButtonPrimary"


static func create(p_title_key: StringName = &"", p_body_key: StringName = &"", p_confirm_key: StringName = &"UI_COMMON_CONFIRM", p_danger: bool = false) -> ConfirmPanel:
	var c: ConfirmPanel = Kit.instantiate(CONFIRM_SCENE) as ConfirmPanel
	c.title_key = p_title_key
	c.body_key = p_body_key
	c.confirm_key = p_confirm_key
	c.danger = p_danger
	return c


## Adds a consequence line, e.g. KeyValueRow for a cost.
func add_consequence(row: Control) -> void:
	consequence_box.add_child(row)


func _on_closed(result: StringName) -> void:
	if result == RESULT_CONFIRM:
		confirmed.emit()
	else:
		cancelled.emit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		body_key = body_key
		confirm_key = confirm_key
		danger = danger
