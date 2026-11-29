class_name RoutePanel
extends PanelContainer
## Route summary (ui-ux-plan §5.2). VM: {from_key, to_key, econ_km:int,
##   minutes:int, toll_paise:int, fuel_litres:int, fuel_paise:int,
##   total_paise:int, rest_stops:Array[StringName (place keys)]}

signal route_confirmed
signal route_cancelled

const SCENE: String = "res://UI/Components/Map/route_panel.tscn"

@export var title: LocLabel
@export var distance_row: KeyValueRow
@export var time_row: KeyValueRow
@export var toll_row: KeyValueRow
@export var fuel_row: KeyValueRow
@export var fuel_cost_row: KeyValueRow
@export var total_row: KeyValueRow
@export var stops_list: VBoxContainer
@export var confirm_button: LocButton
@export var cancel_button: LocButton


## Scene: route_panel.tscn. Rest stops are runtime content.
static func create(vm: Dictionary = {}) -> RoutePanel:
	var p: RoutePanel = Kit.instantiate(SCENE) as RoutePanel
	if not vm.is_empty():
		p.bind(vm)
	return p


func bind(vm: Dictionary) -> void:
	title.set_key(&"CON_ROUTE_FROM_TO", {"from": StringName(vm.get("from_key", &"")), "to": StringName(vm.get("to_key", &""))})
	distance_row.set_value(&"FMT_KM_VALUE", {"km": int(vm.get("econ_km", 0))})
	time_row.set_value(&"FMT_DURATION_HM", GameTimeFormat.duration_args(int(vm.get("minutes", 0))))
	var toll: int = int(vm.get("toll_paise", 0))
	var fuel_cost: int = int(vm.get("fuel_paise", 0))
	toll_row.set_money(-toll)
	fuel_row.set_value(&"FMT_LITRES_VALUE", {"litres": int(vm.get("fuel_litres", 0))})
	fuel_cost_row.set_money(-fuel_cost)
	# The total comes from the sim's route view-model; UI never computes money.
	total_row.set_money(-int(vm.get("total_paise", 0)))
	for c: Node in stops_list.get_children():
		stops_list.remove_child(c)
		c.queue_free()
	var stops: Array = vm.get("rest_stops", [])
	if stops.is_empty():
		stops_list.add_child(LocLabel.create(&"MAP_ROUTE_NO_REST_STOPS", {}, &"LabelCaption"))
	for s: Variant in stops:
		stops_list.add_child(LocLabel.create(&"MAP_ROUTE_STOP_ITEM", {"place": StringName(s)}))


func stop_count() -> int:
	return stops_list.get_child_count()


func _on_confirm_pressed() -> void:
	route_confirmed.emit()


func _on_cancel_pressed() -> void:
	route_cancelled.emit()
