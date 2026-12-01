class_name GarageScreen
extends ScreenBase
## Vehicle management (ui-ux-plan §2 "Vehicle management (garage)"): the fleet,
## the selected truck on a 3D turntable, specs, ownership and loan, condition
## per component, upgrades with a before → after preview of the real spec
## figures they change, and customisation previewed on the 3D truck before
## it is bought (ui-ux-plan §4 rule 4: undo where cheap).
## Scene: garage_screen.tscn (layout, captions, button wiring); fleet cards,
## rows, meters, table rows and dropdown items are runtime content.

const SCENE: String = "res://UI/Screens/garage_screen.tscn"
const UPGRADE_COLUMNS: Array[Dictionary] = [
	{"id": &"name_key", "title_key": &"GAR_COL_UPGRADE", "kind": &"key", "ratio": 2.0},
	{"id": &"cost", "title_key": &"GAR_COL_COST", "kind": &"money", "ratio": 1.0},
	{"id": &"kg", "title_key": &"GAR_COL_MASS", "kind": &"int", "ratio": 0.6},
	{"id": &"status_key", "title_key": &"GAR_COL_STATUS", "kind": &"key", "ratio": 1.2},
]

@export var cash_label: LocLabel
@export var back_button: LocButton
@export var dealer_button: LocButton
@export var workshop_button: LocButton
@export var drive_button: LocButton
@export var fleet_list: ScrollList
@export var preview: TruckPreview
@export var name_label: LocLabel
@export var plate_label: LocLabel
@export var spec_rows: VBoxContainer
@export var own_rows: VBoxContainer
## "Pay overdue EMI" (runtime, shown only while a missed instalment is unpaid).
var arrears_button: LocButton = null
## Loan in arrears: restructure (worse terms, keep the truck) and, while the
## bank holds a protected truck, hand it over (business-economy §11).
var restructure_button: LocButton = null
var surrender_button: LocButton = null
@export var confirm: ConfirmPanel
var _pending: StringName = &""
var _pending_id: StringName = &""
@export var condition_flow: HFlowContainer
@export var upgrade_table: DataTable
@export var upgrade_preview: VBoxContainer
@export var fit_button: LocButton
@export var paint_drop: Dropdown
@export var decal_drop: Dropdown
@export var accessory_drop: Dropdown
@export var paint_button: LocButton
@export var decal_button: LocButton
@export var accessory_button: LocButton
@export var customise_cost: LocLabel
var selected_truck: StringName = &""
var selected_upgrade: StringName = &""


static func create() -> GarageScreen:
	return Kit.instantiate(SCENE) as GarageScreen


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		upgrade_table.set_columns(UPGRADE_COLUMNS)


func _ready() -> void:
	FleetUi.ensure_career()
	var cos: Dictionary = TruckCatalog.shared().cosmetics()
	paint_drop.set_items(_items(cos["paints"]))
	decal_drop.set_items(_items(cos["decals"]))
	accessory_drop.set_items(_items(cos["accessories"]))
	SimHost.sim_event.connect(_on_sim_event)
	SimHost.command_failed.connect(_on_command_failed)
	refresh()


func _exit_tree() -> void:
	if SimHost.sim_event.is_connected(_on_sim_event):
		SimHost.sim_event.disconnect(_on_sim_event)
	if SimHost.command_failed.is_connected(_on_command_failed):
		SimHost.command_failed.disconnect(_on_command_failed)


static func _items(entries: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e: Dictionary in entries:
		out.append({"id": StringName(e["id"]), "key": StringName(e["name_key"])})
	return out


func truck() -> FleetTruck:
	return SimHost.world.fleet.truck(selected_truck) if SimHost.has_world() else null


func refresh() -> void:
	var w: SimWorld = SimHost.world
	var cat: TruckCatalog = TruckCatalog.shared()
	FleetUi.set_cash_label(cash_label, w)
	if w.fleet.truck(selected_truck) == null:
		selected_truck = w.fleet.active_truck
	fleet_list.clear_items()
	for id: StringName in w.fleet.truck_ids():
		var card: FleetVehicleCard = FleetVehicleCard.create(FleetViews.vehicle_card(w, cat, w.fleet.truck(id)))
		card.assign_requested.connect(func(vid: StringName) -> void: SimHost.execute(FleetCommands.SetActiveTruck.new(vid)))
		card.details_requested.connect(func(vid: StringName) -> void:
			selected_truck = vid
			refresh())
		fleet_list.add_item(card)
	var t: FleetTruck = truck()
	var has: bool = t != null
	drive_button.disabled = w.fleet.active() == null
	for b: LocButton in [fit_button, paint_button, decal_button, accessory_button]:
		b.disabled = not has
	FleetUi.clear(spec_rows)
	FleetUi.clear(own_rows)
	FleetUi.clear(condition_flow)
	FleetUi.clear(upgrade_preview)
	if not has:
		name_label.set_key(&"GAR_NO_TRUCK")
		plate_label.set_key(&"GAR_NO_TRUCK_HINT")
		preview.show_spec(null, Color.WHITE)
		upgrade_table.set_rows([])
		return
	name_label.set_key(FleetViews.truck_name_key(cat, t.model))
	plate_label.set_key(&"GAR_PLATE_YEAR", {"plate": t.plate, "year": t.model_year})
	var s: TruckSpec = t.build_spec(cat)
	FleetUi.add_rows(spec_rows, FleetViews.spec_rows(cat, t.model, s))
	FleetUi.add_rows(own_rows, FleetViews.ownership_rows(w, cat, t))
	FleetUi.add_rows(own_rows, FleetViews.planner_rows(w, cat, t))
	var loan: TruckLoan = w.fleet.loan_for(t.id)
	if loan != null and loan.arrears_paise > 0:
		var lid: StringName = loan.id
		arrears_button = LocButton.create(&"GAR_PAY_ARREARS", &"ButtonPrimary", {"amount": {"money": loan.arrears_paise}})
		arrears_button.pressed.connect(func() -> void: SimHost.execute(FleetCommands.PayArrears.new(lid)))
		own_rows.add_child(arrears_button)
	else:
		arrears_button = null
	restructure_button = null
	surrender_button = null
	if loan != null and loan.missed > 0:
		var lid2: StringName = loan.id
		restructure_button = LocButton.create(&"GAR_RESTRUCTURE_LOAN", &"ButtonSecondary")
		restructure_button.pressed.connect(func() -> void: ask_restructure(lid2))
		own_rows.add_child(restructure_button)
		if w.fleet.repossession_held(loan):
			var held: LocLabel = LocLabel.create(&"GAR_REPO_HELD", {"plate": t.plate}, &"LabelCaption")
			held.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			own_rows.add_child(held)
			var tid: StringName = t.id
			surrender_button = LocButton.create(&"GAR_SURRENDER_TRUCK", &"ButtonDanger")
			surrender_button.pressed.connect(func() -> void: ask_surrender(tid))
			own_rows.add_child(surrender_button)
	for c: Dictionary in FleetViews.condition_rows(cat, t):
		var m: ProgressMeter = ProgressMeter.create(StringName(c["key"]), 100.0)
		m.custom_minimum_size = Vector2(220, 0)
		m.set_thresholds(55.0, 30.0)
		condition_flow.add_child(m)
		m.set_value(float(c["percent"]))
	upgrade_table.set_rows(FleetViews.upgrade_rows(cat, t))
	paint_drop.select_id(t.paint)
	decal_drop.select_id(t.decal)
	_update_customise_preview()
	_show_upgrade_preview()


func _update_customise_preview() -> void:
	var t: FleetTruck = truck()
	if t == null:
		return
	var cat: TruckCatalog = TruckCatalog.shared()
	var paint: StringName = paint_drop.selected_id()
	var spec: TruckSpec = t.build_spec(cat)
	var look: TruckLook = TruckLook.from_fleet(t, spec)
	if decal_drop.selected_id() != &"":
		look.decal = decal_drop.selected_id()   # preview the decal being chosen
	var acc: StringName = accessory_drop.selected_id()
	if acc != &"" and not look.has(acc):
		look.accessories.append(acc)            # and the accessory
	preview.show_spec(spec, FleetUi.paint_color(cat, paint if paint != &"" else t.paint), look)
	customise_cost.set_key(&"GAR_CUSTOMISE_COSTS", {
		"paint": {"money": FleetPricing.paint_cost(cat, t.model)},
		"decal": {"money": int(FleetPricing.cosmetic_entry(cat, "decals", decal_drop.selected_id()).get("cost_inr", 0)) * 100},
		"accessory": {"money": int(FleetPricing.cosmetic_entry(cat, "accessories", accessory_drop.selected_id()).get("cost_inr", 0)) * 100}})


func _show_upgrade_preview() -> void:
	FleetUi.clear(upgrade_preview)
	var t: FleetTruck = truck()
	fit_button.disabled = t == null or selected_upgrade == &"" or t.upgrade_problem(TruckCatalog.shared(), selected_upgrade) != &""
	if t == null or selected_upgrade == &"":
		upgrade_preview.add_child(LocLabel.create(&"GAR_UPGRADE_SELECT_HINT", {}, &"LabelCaption"))
		return
	var cat: TruckCatalog = TruckCatalog.shared()
	upgrade_preview.add_child(LocLabel.create(StringName(cat.upgrade(selected_upgrade)["name_key"]), {}, &"LabelHeading"))
	for r: Dictionary in FleetViews.upgrade_preview(cat, t, selected_upgrade):
		upgrade_preview.add_child(KeyValueRow.create(StringName(r["label_key"]), &"GAR_VALUE_BEFORE_AFTER",
			{"before": "%.1f" % float(r["before"]), "after": "%.1f" % float(r["after"])}))
	var kv: KeyValueRow = KeyValueRow.create(&"GAR_COL_COST")
	kv.set_money(FleetPricing.upgrade_cost(cat, t.model, selected_upgrade))
	upgrade_preview.add_child(kv)
	var problem: StringName = t.upgrade_problem(cat, selected_upgrade)
	if problem != &"":
		upgrade_preview.add_child(StatusBadge.create(StatusBadge.Status.WARN, problem))


func _on_upgrade_selected(_source_index: int, row: Dictionary) -> void:
	selected_upgrade = StringName(row["id"])
	_show_upgrade_preview()


func _on_fit_pressed() -> void:
	if selected_upgrade != &"":
		SimHost.execute(FleetCommands.InstallUpgrade.new(selected_truck, selected_upgrade))


func _on_paint_changed(_id: StringName) -> void:
	_update_customise_preview()


func _on_decal_changed(_id: StringName) -> void:
	_update_customise_preview()


func _on_accessory_changed(_id: StringName) -> void:
	_update_customise_preview()


func _on_paint_pressed() -> void:
	SimHost.execute(FleetCommands.Customise.new(selected_truck, &"paint", paint_drop.selected_id()))


func _on_decal_pressed() -> void:
	SimHost.execute(FleetCommands.Customise.new(selected_truck, &"decal", decal_drop.selected_id()))


func _on_accessory_pressed() -> void:
	SimHost.execute(FleetCommands.Customise.new(selected_truck, &"accessory", accessory_drop.selected_id()))


func _on_dealer_pressed() -> void:
	go(&"dealer")


func _on_workshop_pressed() -> void:
	go(&"workshop")


func _on_company_pressed() -> void:
	go(&"business")


func _on_drive_pressed() -> void:
	go(&"drive")


func _on_sim_event(e: SimEvent) -> void:
	var toast: Array = FleetUi.toast_for(e)
	if toast.is_empty():
		return
	refresh()
	notify.emit(toast[0], toast[1], StatusBadge.Status.OK)


func _on_command_failed(key: StringName, args: Dictionary) -> void:
	notify.emit(key, args, StatusBadge.Status.ERROR)


## Restructuring shows the new terms before the owner agrees.
func ask_restructure(loan_id: StringName) -> void:
	var w: SimWorld = SimHost.world
	var l: TruckLoan = w.fleet.loans.get(loan_id)
	if l == null:
		return
	_pending = &"restructure"
	_pending_id = loan_id
	confirm.title_key = &"GAR_CONFIRM_RESTRUCTURE_TITLE"
	confirm.body_key = &"GAR_CONFIRM_RESTRUCTURE_BODY"
	confirm.danger = false
	FleetUi.clear(confirm.consequence_box)
	FleetUi.add_rows(confirm.consequence_box, FleetViews.restructure_rows(w, l))
	confirm.open()


## Handing a truck to the bank is the one explicit consent the bank needs.
func ask_surrender(truck_id: StringName) -> void:
	var w: SimWorld = SimHost.world
	var t: FleetTruck = w.fleet.truck(truck_id)
	if t == null:
		return
	_pending = &"surrender"
	_pending_id = truck_id
	confirm.title_key = &"GAR_CONFIRM_SURRENDER_TITLE"
	confirm.body_key = &"GAR_CONFIRM_SURRENDER_BODY"
	confirm.danger = true
	FleetUi.clear(confirm.consequence_box)
	var l: TruckLoan = w.fleet.loan_for(truck_id)
	FleetUi.add_rows(confirm.consequence_box, [{"label_key": &"GAR_OWN_LOAN_OUTSTANDING", "money": l.payoff_paise() if l != null else 0},
		{"label_key": &"GAR_SURRENDER_YOU_RECEIVE", "money": 0}])
	confirm.open()


func _on_confirmed() -> void:
	match _pending:
		&"restructure":
			SimHost.execute(FleetCommands.RestructureLoan.new(_pending_id))
		&"surrender":
			SimHost.execute(FleetCommands.SurrenderTruck.new(_pending_id))
	_pending = &""
