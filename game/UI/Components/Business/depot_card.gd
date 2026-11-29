class_name DepotCard
extends PanelContainer
## Depot summary. VM: {id, name_key, city_key, used_slots:int, total_slots:int,
##   cost_paise_per_day:int, modules:int}

signal manage_requested(depot_id: StringName)

var depot_id: StringName
var name_label: LocLabel
var city_label: LocLabel
var capacity: ProgressMeter
var cost_row: KeyValueRow
var modules_row: KeyValueRow
var manage_button: LocButton


func _init(vm: Dictionary = {}) -> void:
	theme_type_variation = &"PanelCard"
	var v: VBoxContainer = Kit.vbox()
	add_child(v)
	name_label = LocLabel.new(&"", {}, &"LabelHeading")
	v.add_child(name_label)
	city_label = LocLabel.new(&"", {}, &"LabelCaption")
	v.add_child(city_label)
	capacity = ProgressMeter.new(&"BIZ_DEPOT_CAPACITY")
	capacity.set_thresholds(85.0, 100.0, true)
	v.add_child(capacity)
	cost_row = KeyValueRow.new(&"BIZ_DEPOT_COST_PER_DAY")
	v.add_child(cost_row)
	modules_row = KeyValueRow.new(&"BIZ_DEPOT_MODULES")
	v.add_child(modules_row)
	manage_button = LocButton.new(&"BIZ_DEPOT_MANAGE", &"ButtonSecondary")
	manage_button.pressed.connect(func() -> void: manage_requested.emit(depot_id))
	v.add_child(manage_button)
	if not vm.is_empty():
		bind(vm)


func bind(vm: Dictionary) -> void:
	depot_id = StringName(vm.get("id", &""))
	name_label.set_key(StringName(vm.get("name_key", &"")))
	city_label.set_key(StringName(vm.get("city_key", &"")))
	var total: int = maxi(int(vm.get("total_slots", 1)), 1)
	var used: int = int(vm.get("used_slots", 0))
	capacity.set_value(float(used) * 100.0 / float(total), &"BIZ_DEPOT_SLOTS_VALUE", {"used": used, "total": total})
	cost_row.set_money(-int(vm.get("cost_paise_per_day", 0)))
	modules_row.set_value(&"UI_COMMON_INT_VALUE", {"value": int(vm.get("modules", 0))})
