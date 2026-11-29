class_name ConfirmPanel
extends KitDialog
## Confirmation with a consequence preview slot. The safe choice (cancel) has
## focus by default (ui-ux-plan §5.2: confirm defaults are safe).

signal confirmed
signal cancelled

const RESULT_CONFIRM: StringName = &"confirm"

var body_label: LocLabel
var consequence_box: VBoxContainer


func _init(title_key: StringName = &"", body_key: StringName = &"", confirm_key: StringName = &"UI_COMMON_CONFIRM", danger: bool = false) -> void:
	super(title_key)
	body_label = LocLabel.new(body_key)
	content.add_child(body_label)
	consequence_box = Kit.vbox(4)
	content.add_child(consequence_box)
	add_button(RESULT_CANCEL, &"UI_COMMON_CANCEL", &"ButtonSecondary")
	add_button(RESULT_CONFIRM, confirm_key, &"ButtonDanger" if danger else &"ButtonPrimary")
	closed.connect(func(result: StringName) -> void:
		if result == RESULT_CONFIRM:
			confirmed.emit()
		else:
			cancelled.emit())


## Adds a consequence line, e.g. KeyValueRow for a cost.
func add_consequence(row: Control) -> void:
	consequence_box.add_child(row)
