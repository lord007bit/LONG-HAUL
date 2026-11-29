class_name FleetVehicleCard
extends PanelContainer
## Fleet truck summary. VM: {id, name_key, plate:String, status:StatusBadge.Status,
##   status_key, condition_pm:int (0-1000), fuel_l:int, fuel_capacity_l:int, location_key}

signal assign_requested(vehicle_id: StringName)
signal details_requested(vehicle_id: StringName)

const SCENE: String = "res://UI/Components/Business/fleet_vehicle_card.tscn"

var vehicle_id: StringName
@export var name_label: LocLabel
@export var plate_label: LocLabel
@export var status_badge: StatusBadge
@export var condition: ProgressMeter
@export var fuel: ProgressMeter
@export var location_label: LocLabel
@export var assign_button: LocButton
@export var details_button: LocButton


static func create(vm: Dictionary = {}) -> FleetVehicleCard:
	var c: FleetVehicleCard = Kit.instantiate(SCENE) as FleetVehicleCard
	if not vm.is_empty():
		c.bind(vm)
	return c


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


func _on_assign_pressed() -> void:
	assign_requested.emit(vehicle_id)


func _on_details_pressed() -> void:
	details_requested.emit(vehicle_id)
