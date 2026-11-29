class_name EmptyState
extends PanelContainer
## Shown instead of an empty list: title, explanation and an optional action.

signal action_pressed

var title_label: LocLabel
var body_label: LocLabel
var action_button: LocButton


func _init(title_key: StringName = &"UI_COMMON_EMPTY_TITLE", body_key: StringName = &"UI_COMMON_EMPTY_BODY", action_key: StringName = &"") -> void:
	theme_type_variation = &"PanelInset"
	var v: VBoxContainer = Kit.vbox()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(v)
	title_label = LocLabel.new(title_key, {}, &"LabelHeading")
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title_label)
	body_label = LocLabel.new(body_key, {}, &"LabelCaption")
	body_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(body_label)
	action_button = LocButton.new(action_key, &"ButtonPrimary")
	action_button.visible = action_key != &""
	action_button.pressed.connect(func() -> void: action_pressed.emit())
	v.add_child(action_button)


func set_action(action_key: StringName) -> void:
	action_button.set_key(action_key)
	action_button.visible = action_key != &""
