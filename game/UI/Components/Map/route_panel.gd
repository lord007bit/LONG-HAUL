class_name RoutePanel
extends PanelContainer
## Route summary (ui-ux-plan §5.2). VM: {from_key, to_key, econ_km:int,
##   minutes:int, toll_paise:int, fuel_litres:int, fuel_paise:int,
##   total_paise:int, rest_stops:Array[StringName (place keys)]}

signal route_confirmed
signal route_cancelled

var title: LocLabel
var distance_row: KeyValueRow
var time_row: KeyValueRow
var toll_row: KeyValueRow
var fuel_row: KeyValueRow
var fuel_cost_row: KeyValueRow
var total_row: KeyValueRow
var stops_list: VBoxContainer
var confirm_button: LocButton
var cancel_button: LocButton


func _init(vm: Dictionary = {}) -> void:
	theme_type_variation = &"PanelCard"
	var v: VBoxContainer = Kit.vbox()
	add_child(v)
	title = LocLabel.new(&"", {}, &"LabelHeading")
	v.add_child(title)
	distance_row = KeyValueRow.new(&"MAP_ROUTE_DISTANCE")
	time_row = KeyValueRow.new(&"MAP_ROUTE_TIME")
	toll_row = KeyValueRow.new(&"MAP_ROUTE_TOLLS")
	fuel_row = KeyValueRow.new(&"MAP_ROUTE_FUEL")
	fuel_cost_row = KeyValueRow.new(&"MAP_ROUTE_FUEL_COST")
	total_row = KeyValueRow.new(&"MAP_ROUTE_TOTAL_COST")
	for r: KeyValueRow in [distance_row, time_row, toll_row, fuel_row, fuel_cost_row, total_row]:
		v.add_child(r)
	v.add_child(LocLabel.new(&"MAP_ROUTE_REST_STOPS", {}, &"LabelCaption"))
	stops_list = Kit.vbox(2)
	v.add_child(stops_list)
	var buttons: HBoxContainer = Kit.hbox()
	v.add_child(buttons)
	cancel_button = LocButton.new(&"UI_COMMON_CANCEL", &"ButtonSecondary")
	cancel_button.pressed.connect(func() -> void: route_cancelled.emit())
	buttons.add_child(cancel_button)
	confirm_button = LocButton.new(&"MAP_ROUTE_START", &"ButtonPrimary")
	confirm_button.pressed.connect(func() -> void: route_confirmed.emit())
	buttons.add_child(confirm_button)
	if not vm.is_empty():
		bind(vm)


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
		stops_list.add_child(LocLabel.new(&"MAP_ROUTE_NO_REST_STOPS", {}, &"LabelCaption"))
	for s: Variant in stops:
		stops_list.add_child(LocLabel.new(&"MAP_ROUTE_STOP_ITEM", {"place": StringName(s)}))


func stop_count() -> int:
	return stops_list.get_child_count()
