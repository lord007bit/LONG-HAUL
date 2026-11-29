class_name FleetVehicleCard
extends PanelContainer
## Fleet truck summary. VM: {id, name_key, plate:String, status:StatusBadge.Status,
##   status_key, condition_pm:int (0-1000), fuel_l:int, fuel_capacity_l:int, location_key}

signal assign_requested(vehicle_id: StringName)
signal details_requested(vehicle_id: StringName)

var vehicle_id: StringName
var name_label: LocLabel
var plate_label: LocLabel
var status_badge: StatusBadge
var condition: ProgressMeter
var fuel: ProgressMeter
var location_label: LocLabel
var assign_button: LocButton
var details_button: LocButton


func _init(vm: Dictionary = {}) -> void:
	theme_type_variation = &"PanelCard"
	var v: VBoxContainer = Kit.vbox()
	add_child(v)
	var head: HBoxContainer = Kit.hbox()
	v.add_child(head)
	var names: VBoxContainer = Kit.vbox(0)
	Kit.expand(names)
	head.add_child(names)
	name_label = LocLabel.new(&"", {}, &"LabelHeading")
	names.add_child(name_label)
	plate_label = LocLabel.new(&"", {}, &"LabelCaption")
	names.add_child(plate_label)
	status_badge = StatusBadge.new()
	head.add_child(status_badge)
	condition = ProgressMeter.new(&"BIZ_VEHICLE_CONDITION", 1000.0)
	condition.set_thresholds(400.0, 200.0)
	v.add_child(condition)
	fuel = ProgressMeter.new(&"BIZ_VEHICLE_FUEL")
	fuel.set_thresholds(25.0, 10.0)
	v.add_child(fuel)
	location_label = LocLabel.new(&"", {}, &"LabelCaption")
	v.add_child(location_label)
	var buttons: HBoxContainer = Kit.hbox()
	v.add_child(buttons)
	assign_button = LocButton.new(&"BIZ_VEHICLE_ASSIGN", &"ButtonPrimary")
	assign_button.pressed.connect(func() -> void: assign_requested.emit(vehicle_id))
	buttons.add_child(assign_button)
	details_button = LocButton.new(&"UI_COMMON_DETAILS", &"ButtonSecondary")
	details_button.pressed.connect(func() -> void: details_requested.emit(vehicle_id))
	buttons.add_child(details_button)
	if not vm.is_empty():
		bind(vm)


func bind(vm: Dictionary) -> void:
	vehicle_id = StringName(vm.get("id", &""))
	name_label.set_key(StringName(vm.get("name_key", &"")))
	plate_label.set_raw(String(vm.get("plate", "")))
	status_badge.set_status(vm.get("status", StatusBadge.Status.INFO), StringName(vm.get("status_key", &"BIZ_VEHICLE_STATUS_IDLE")))
	condition.set_value(float(vm.get("condition_pm", 1000)))
	var cap: int = maxi(int(vm.get("fuel_capacity_l", 1)), 1)
	var litres: int = int(vm.get("fuel_l", 0))
	fuel.set_value(float(litres) * 100.0 / float(cap), &"BIZ_VEHICLE_FUEL_VALUE", {"litres": litres, "capacity": cap})
	location_label.set_key(&"BIZ_VEHICLE_LOCATION", {"place": StringName(vm.get("location_key", &"MAP_CITY_DHARASHIV"))})
	assign_button.disabled = vm.get("status", StatusBadge.Status.INFO) == StatusBadge.Status.ERROR
