class_name ContractCard
extends PanelContainer
## Contract offer. VM: {id, cargo_key, from_key, to_key, weight_kg:int, distance_km:int,
##   reward:int (paise), deadline_hours:int, eligible:bool, reason_key}

signal accept_requested(contract_id: StringName)
signal details_requested(contract_id: StringName)

var contract_id: StringName
var cargo_label: LocLabel
var route_label: LocLabel
var weight_row: KeyValueRow
var distance_row: KeyValueRow
var deadline_row: KeyValueRow
var reward_label: LocLabel
var reason_badge: StatusBadge
var accept_button: LocButton
var details_button: LocButton


func _init(vm: Dictionary = {}) -> void:
	theme_type_variation = &"PanelCard"
	var v: VBoxContainer = Kit.vbox()
	add_child(v)
	var head: HBoxContainer = Kit.hbox()
	v.add_child(head)
	cargo_label = LocLabel.new(&"", {}, &"LabelHeading")
	Kit.expand(cargo_label)
	head.add_child(cargo_label)
	reward_label = Kit.money_label(0)
	head.add_child(reward_label)
	route_label = LocLabel.new()
	v.add_child(route_label)
	weight_row = KeyValueRow.new(&"CON_WEIGHT")
	distance_row = KeyValueRow.new(&"CON_DISTANCE")
	deadline_row = KeyValueRow.new(&"CON_DEADLINE")
	for r: KeyValueRow in [weight_row, distance_row, deadline_row]:
		v.add_child(r)
	reason_badge = StatusBadge.new(StatusBadge.Status.WARN)
	reason_badge.visible = false
	v.add_child(reason_badge)
	var buttons: HBoxContainer = Kit.hbox()
	v.add_child(buttons)
	accept_button = LocButton.new(&"UI_CONTRACT_ACCEPT", &"ButtonPrimary")
	accept_button.pressed.connect(func() -> void: accept_requested.emit(contract_id))
	buttons.add_child(accept_button)
	details_button = LocButton.new(&"UI_COMMON_DETAILS", &"ButtonSecondary")
	details_button.pressed.connect(func() -> void: details_requested.emit(contract_id))
	buttons.add_child(details_button)
	if not vm.is_empty():
		bind(vm)


func bind(vm: Dictionary) -> void:
	contract_id = StringName(vm.get("id", &""))
	cargo_label.set_key(StringName(vm.get("cargo_key", &"")))
	route_label.set_key(&"CON_ROUTE_FROM_TO", {"from": StringName(vm.get("from_key", &"")), "to": StringName(vm.get("to_key", &""))})
	weight_row.set_value(&"FMT_TONNES_VALUE", {"tonnes": "%.1f" % (int(vm.get("weight_kg", 0)) / 1000.0)})
	distance_row.set_value(&"FMT_KM_VALUE", {"km": int(vm.get("distance_km", 0))})
	deadline_row.set_value(&"FMT_HOURS_VALUE", {"hours": int(vm.get("deadline_hours", 0))})
	Kit.set_money(reward_label, int(vm.get("reward", 0)))
	var eligible: bool = bool(vm.get("eligible", true))
	accept_button.disabled = not eligible
	reason_badge.visible = not eligible
	if not eligible:
		reason_badge.set_status(StatusBadge.Status.WARN, StringName(vm.get("reason_key", &"CON_NOT_ELIGIBLE")))
