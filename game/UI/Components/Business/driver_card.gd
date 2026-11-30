class_name DriverCard
extends PanelContainer
## AI driver summary. VM: {id, name:String (generated person name, data),
##   skill:int (1-5), fatigue_pm:int, wage_paise_per_day:int, status, status_key}

signal assign_requested(driver_id: StringName)
signal profile_requested(driver_id: StringName)

const SCENE: String = "res://UI/Components/Business/driver_card.tscn"

var driver_id: StringName
@export var name_label: LocLabel
@export var skill_label: LocLabel
@export var status_badge: StatusBadge
@export var fatigue: ProgressMeter
@export var wage_row: KeyValueRow
@export var assign_button: LocButton
@export var profile_button: LocButton


static func create(vm: Dictionary = {}) -> DriverCard:
	var c: DriverCard = Kit.instantiate(SCENE) as DriverCard
	if not vm.is_empty():
		c.bind(vm)
	return c


func bind(vm: Dictionary) -> void:
	driver_id = StringName(vm.get("id", &""))
	name_label.set_raw(LocaleService.person_name(String(vm.get("name", ""))))
	var skill: int = clampi(int(vm.get("skill", 1)), 1, 5)
	skill_label.set_key(&"BIZ_DRIVER_SKILL_STARS", {"stars": "★".repeat(skill) + "☆".repeat(5 - skill)})
	status_badge.set_status(vm.get("status", StatusBadge.Status.INFO), StringName(vm.get("status_key", &"BIZ_DRIVER_STATUS_AVAILABLE")))
	fatigue.set_value(float(vm.get("fatigue_pm", 0)))
	wage_row.set_money(int(vm.get("wage_paise_per_day", 0)))
	# Hours-of-service safety: an exhausted driver cannot be assigned.
	assign_button.disabled = fatigue.level == StatusBadge.Status.ERROR


func _on_assign_pressed() -> void:
	assign_requested.emit(driver_id)


func _on_profile_pressed() -> void:
	profile_requested.emit(driver_id)
