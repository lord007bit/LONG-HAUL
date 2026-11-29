class_name DriverCard
extends PanelContainer
## AI driver summary. VM: {id, name:String (generated person name, data),
##   skill:int (1-5), fatigue_pm:int, wage_paise_per_day:int, status, status_key}

signal assign_requested(driver_id: StringName)
signal profile_requested(driver_id: StringName)

var driver_id: StringName
var name_label: LocLabel
var skill_label: LocLabel
var status_badge: StatusBadge
var fatigue: ProgressMeter
var wage_row: KeyValueRow
var assign_button: LocButton
var profile_button: LocButton


func _init(vm: Dictionary = {}) -> void:
	theme_type_variation = &"PanelCard"
	var v: VBoxContainer = Kit.vbox()
	add_child(v)
	var head: HBoxContainer = Kit.hbox()
	v.add_child(head)
	name_label = LocLabel.new(&"", {}, &"LabelHeading")
	Kit.expand(name_label)
	head.add_child(name_label)
	status_badge = StatusBadge.new()
	head.add_child(status_badge)
	skill_label = LocLabel.new(&"", {}, &"LabelCaption")
	v.add_child(skill_label)
	fatigue = ProgressMeter.new(&"BIZ_DRIVER_FATIGUE", 1000.0)
	fatigue.set_thresholds(600.0, 850.0, true)
	v.add_child(fatigue)
	wage_row = KeyValueRow.new(&"BIZ_DRIVER_WAGE_PER_DAY")
	v.add_child(wage_row)
	var buttons: HBoxContainer = Kit.hbox()
	v.add_child(buttons)
	assign_button = LocButton.new(&"BIZ_DRIVER_ASSIGN", &"ButtonPrimary")
	assign_button.pressed.connect(func() -> void: assign_requested.emit(driver_id))
	buttons.add_child(assign_button)
	profile_button = LocButton.new(&"BIZ_DRIVER_PROFILE", &"ButtonSecondary")
	profile_button.pressed.connect(func() -> void: profile_requested.emit(driver_id))
	buttons.add_child(profile_button)
	if not vm.is_empty():
		bind(vm)


func bind(vm: Dictionary) -> void:
	driver_id = StringName(vm.get("id", &""))
	name_label.set_raw(String(vm.get("name", "")))
	var skill: int = clampi(int(vm.get("skill", 1)), 1, 5)
	skill_label.set_key(&"BIZ_DRIVER_SKILL_STARS", {"stars": "★".repeat(skill) + "☆".repeat(5 - skill)})
	status_badge.set_status(vm.get("status", StatusBadge.Status.INFO), StringName(vm.get("status_key", &"BIZ_DRIVER_STATUS_AVAILABLE")))
	fatigue.set_value(float(vm.get("fatigue_pm", 0)))
	wage_row.set_money(int(vm.get("wage_paise_per_day", 0)))
	# Hours-of-service safety: an exhausted driver cannot be assigned.
	assign_button.disabled = fatigue.level == StatusBadge.Status.ERROR
