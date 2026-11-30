class_name ContractCard
extends PanelContainer
## Contract offer. VM: {id, cargo_key, from_key, to_key, weight_kg:int, distance_km:int,
##   reward:int (paise), deadline_hours:int, eligible:bool, reason_key, quest:bool}

signal accept_requested(contract_id: StringName)
signal details_requested(contract_id: StringName)

const SCENE: String = "res://UI/Components/Business/contract_card.tscn"

var contract_id: StringName
@export var cargo_label: LocLabel
@export var route_label: LocLabel
@export var weight_row: KeyValueRow
@export var distance_row: KeyValueRow
@export var deadline_row: KeyValueRow
@export var reward_label: LocLabel
@export var reason_badge: StatusBadge
@export var quest_badge: StatusBadge
@export var accept_button: LocButton
@export var details_button: LocButton


static func create(vm: Dictionary = {}) -> ContractCard:
	var c: ContractCard = Kit.instantiate(SCENE) as ContractCard
	if not vm.is_empty():
		c.bind(vm)
	return c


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
	quest_badge.visible = bool(vm.get("quest", false))
	if quest_badge.visible:
		quest_badge.set_status(StatusBadge.Status.OK, &"CON_QUEST_MARK")
	if not eligible:
		reason_badge.set_status(StatusBadge.Status.WARN, StringName(vm.get("reason_key", &"CON_NOT_ELIGIBLE")))


func _on_accept_pressed() -> void:
	accept_requested.emit(contract_id)


func _on_details_pressed() -> void:
	details_requested.emit(contract_id)
