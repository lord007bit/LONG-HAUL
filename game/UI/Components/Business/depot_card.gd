class_name DepotCard
extends PanelContainer
## Depot summary. VM: {id, name_key, city_key, used_slots:int, total_slots:int,
##   cost_paise_per_day:int, modules:int}

signal manage_requested(depot_id: StringName)

const SCENE: String = "res://UI/Components/Business/depot_card.tscn"

var depot_id: StringName
@export var name_label: LocLabel
@export var city_label: LocLabel
@export var capacity: ProgressMeter
@export var cost_row: KeyValueRow
@export var modules_row: KeyValueRow
@export var manage_button: LocButton


static func create(vm: Dictionary = {}) -> DepotCard:
	var c: DepotCard = Kit.instantiate(SCENE) as DepotCard
	if not vm.is_empty():
		c.bind(vm)
	return c


func bind(vm: Dictionary) -> void:
	depot_id = StringName(vm.get("id", &""))
	name_label.set_key(StringName(vm.get("name_key", &"")))
	city_label.set_key(StringName(vm.get("city_key", &"")))
	var total: int = maxi(int(vm.get("total_slots", 1)), 1)
	var used: int = int(vm.get("used_slots", 0))
	capacity.set_value(float(used) * 100.0 / float(total), &"BIZ_DEPOT_SLOTS_VALUE", {"used": used, "total": total})
	cost_row.set_money(-int(vm.get("cost_paise_per_day", 0)))
	modules_row.set_value(&"UI_COMMON_INT_VALUE", {"value": int(vm.get("modules", 0))})


func _on_manage_pressed() -> void:
	manage_requested.emit(depot_id)
