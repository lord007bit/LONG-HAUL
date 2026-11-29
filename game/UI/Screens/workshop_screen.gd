class_name WorkshopScreen
extends ScreenBase
## Workshop (ui-ux-plan §2 "Workshop"): choose a shop tier (roadside mistri,
## garage, authorised workshop), get a free inspection report, then repair or
## replace per component from itemised quotes, take a one-click full service,
## or change the body (body builder). Quotes are priced on what the shop
## *reports*: a low-tier shop can misdiagnose (vehicles-physics §5).
## DIY repairs are skill-gated and arrive with the Mechanic tree (Stage 4).
## Scene: workshop_screen.tscn; report rows and dropdown items are runtime.

const SCENE: String = "res://UI/Screens/workshop_screen.tscn"
const COLUMNS: Array[Dictionary] = [
	{"id": &"name_key", "title_key": &"WSH_COL_COMPONENT", "kind": &"key", "ratio": 1.4},
	{"id": &"reported_text", "title_key": &"WSH_COL_REPORTED", "kind": &"raw", "ratio": 0.8},
	{"id": &"service_key", "title_key": &"WSH_COL_SERVICE", "kind": &"key", "ratio": 1.0},
	{"id": &"repair", "title_key": &"WSH_COL_REPAIR", "kind": &"money", "ratio": 1.0},
	{"id": &"replace", "title_key": &"WSH_COL_REPLACE", "kind": &"money", "ratio": 1.0},
]

@export var cash_label: LocLabel
@export var back_button: LocButton
@export var garage_button: LocButton
@export var truck_label: LocLabel
@export var tier_drop: Dropdown
@export var tier_info: LocLabel
@export var inspect_button: LocButton
@export var report_badge: StatusBadge
@export var table: DataTable
@export var repair_button: LocButton
@export var replace_button: LocButton
@export var service_label: LocLabel
@export var service_button: LocButton
@export var body_drop: Dropdown
@export var body_label: LocLabel
@export var body_button: LocButton
var selected_component: StringName = &""


static func create() -> WorkshopScreen:
	return Kit.instantiate(SCENE) as WorkshopScreen


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		table.set_columns(COLUMNS)


func _ready() -> void:
	FleetUi.ensure_career()
	var items: Array[Dictionary] = []
	for tier: int in [1, 2, 3]:
		items.append({"id": StringName(str(tier)), "key": StringName(TruckCatalog.shared().workshop_tier(tier)["name_key"])})
	tier_drop.set_items(items)
	tier_drop.select_id(&"2")
	SimHost.sim_event.connect(_on_sim_event)
	SimHost.command_failed.connect(_on_command_failed)
	refresh()


func _exit_tree() -> void:
	if SimHost.sim_event.is_connected(_on_sim_event):
		SimHost.sim_event.disconnect(_on_sim_event)
	if SimHost.command_failed.is_connected(_on_command_failed):
		SimHost.command_failed.disconnect(_on_command_failed)


func tier() -> int:
	return maxi(String(tier_drop.selected_id()).to_int(), 1)


func truck() -> FleetTruck:
	return SimHost.world.fleet.active()


func refresh() -> void:
	var w: SimWorld = SimHost.world
	var cat: TruckCatalog = TruckCatalog.shared()
	cash_label.set_key(&"GAR_CASH", {"amount": {"money": FleetUi.cash(w)}})
	var shop: Dictionary = cat.workshop_tier(tier())
	tier_info.set_key(&"WSH_TIER_INFO", {"rate": {"money": int(shop["labour_inr_h"]) * 100}, "mult": "%.2f" % float(shop["multiplier"])})
	var t: FleetTruck = truck()
	for b: LocButton in [inspect_button, service_button, body_button]:
		b.disabled = t == null
	if t == null:
		truck_label.set_key(&"GAR_NO_TRUCK")
		report_badge.set_status(StatusBadge.Status.INFO, &"GAR_NO_TRUCK_HINT")
		table.set_rows([])
		repair_button.disabled = true
		replace_button.disabled = true
		return
	truck_label.set_key(&"WSH_TRUCK", {"name": FleetViews.truck_name_key(cat, t.model), "plate": t.plate, "km": roundi(t.condition.odometer_km)})
	if t.last_inspection.is_empty():
		report_badge.set_status(StatusBadge.Status.WARN, &"WSH_NOT_INSPECTED")
	else:
		var tier_key: StringName = StringName(cat.workshop_tier(int(t.last_inspection["tier"]))["name_key"])
		report_badge.set_status(StatusBadge.Status.OK, &"WSH_INSPECTED", {"day": int(t.last_inspection["day"]), "shop": tier_key})
	var rows: Array[Dictionary] = FleetViews.workshop_rows(cat, t, tier())
	for r: Dictionary in rows:
		r["reported_text"] = LocaleService.text(&"UI_COMMON_PERCENT_VALUE", {"value": int(r["reported"])}) if int(r["reported"]) >= 0 else LocaleService.text(&"WSH_NOT_CHECKED")
	table.set_rows(rows)
	var inspected: bool = not t.last_inspection.is_empty()
	repair_button.disabled = not inspected or selected_component == &""
	replace_button.disabled = not inspected or selected_component == &""
	service_label.set_key(&"WSH_SERVICE_QUOTE", {"amount": {"money": FleetCommands.full_service_cost(SimHost.world, cat, tier())}})
	var bodies: Array[Dictionary] = []
	for b: Variant in cat.truck_data(t.model).get("bodies", []):
		if StringName(b as String) != t.body_id:
			bodies.append({"id": StringName(b as String), "key": StringName(cat.body(StringName(b as String)).get("name_key", ""))})
	body_drop.set_items(bodies)
	body_button.disabled = bodies.is_empty()
	_update_body_cost()


func _update_body_cost() -> void:
	var t: FleetTruck = truck()
	if t == null or body_drop.selected_id() == &"":
		body_label.set_key(&"WSH_BODY_NONE")
		return
	var cat: TruckCatalog = TruckCatalog.shared()
	body_label.set_key(&"WSH_BODY_QUOTE", {"current": StringName(cat.body(t.body_id).get("name_key", "VEH_BODY_NONE")) if t.body_id != &"" else &"VEH_BODY_NONE",
		"amount": {"money": FleetPricing.body_cost(cat, t.model, body_drop.selected_id())}})


func _on_tier_changed(_id: StringName) -> void:
	refresh()


func _on_body_changed(_id: StringName) -> void:
	_update_body_cost()


func _on_row_selected(_source_index: int, row: Dictionary) -> void:
	selected_component = StringName(row["component"])
	var inspected: bool = truck() != null and not truck().last_inspection.is_empty()
	repair_button.disabled = not inspected
	replace_button.disabled = not inspected


func _on_inspect_pressed() -> void:
	SimHost.execute(FleetCommands.InspectTruck.new(SimHost.world.fleet.active_truck, tier()))


func _on_repair_pressed() -> void:
	SimHost.execute(FleetCommands.RepairComponent.new(SimHost.world.fleet.active_truck, selected_component, tier(), false))


func _on_replace_pressed() -> void:
	SimHost.execute(FleetCommands.RepairComponent.new(SimHost.world.fleet.active_truck, selected_component, tier(), true))


func _on_service_pressed() -> void:
	SimHost.execute(FleetCommands.FullService.new(SimHost.world.fleet.active_truck, tier()))


func _on_body_pressed() -> void:
	SimHost.execute(FleetCommands.ChangeBody.new(SimHost.world.fleet.active_truck, body_drop.selected_id()))


func _on_garage_pressed() -> void:
	go(&"garage")


func _on_sim_event(e: SimEvent) -> void:
	var toast: Array = FleetUi.toast_for(e)
	if toast.is_empty():
		return
	refresh()
	notify.emit(toast[0], toast[1], StatusBadge.Status.OK)


func _on_command_failed(key: StringName, args: Dictionary) -> void:
	notify.emit(key, args, StatusBadge.Status.ERROR)
