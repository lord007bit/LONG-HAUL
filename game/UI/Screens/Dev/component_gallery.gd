class_name ComponentGallery
extends ScreenBase
## Every UI-kit component, fed by fixtures (ui-ux-plan §5.3). Every interactive
## control is wired to a toast so its effect is observable.
## Scene: component_gallery.tscn holds every showcased component as a scene
## instance (keys, thresholds and sizes set in the Inspector) and wires their
## signals to the _on_* handlers below. This script only feeds fixture data
## (table rows, ledger, tree, tabs, dropdown items, chips, list items).
## Showcased nodes carry the metadata `gallery_name`; they are collected into
## `components` for tests.

const SCENE: String = "res://UI/Screens/Dev/component_gallery.tscn"
const GALLERY_META: StringName = &"gallery_name"
const TABLE_COLUMNS: Array[Dictionary] = [
	{"id": &"place", "title_key": &"FIN_COL_DESCRIPTION", "kind": &"key", "ratio": 2.0},
	{"id": &"km", "title_key": &"CON_DISTANCE", "kind": &"int", "ratio": 1.0},
	{"id": &"reward", "title_key": &"FIN_COL_AMOUNT", "kind": &"money", "ratio": 1.0},
]
const PLACES: Array[StringName] = [&"MAP_CITY_PUNE", &"MAP_CITY_SOLAPUR", &"MAP_CITY_LATUR", &"MAP_CITY_DHARASHIV", &"MAP_CITY_MUMBAI", &"MAP_CITY_NAGPUR"]

@export var sections: VBoxContainer
@export var stack: NotificationStack
@export var back_button: LocButton
@export var table: DataTable
@export var transaction_row: TransactionRow
@export var stat_card: StatCard
@export var financial_card: FinancialSummaryCard
@export var meter: ProgressMeter
@export var kv_row: KeyValueRow
@export var ledger_card: LedgerCard
@export var breakdown: RevenueExpenseSummary
@export var vehicle_card: FleetVehicleCard
@export var driver_card: DriverCard
@export var depot_card: DepotCard
@export var contract_card: ContractCard
@export var chart: ReportChart
@export var attribute_row: AttributeRow
@export var xp_bar: XpBar
@export var skill_tree: SkillTreeCanvas
@export var achievement_card: AchievementCard
@export var marker: LocationMarker
@export var map_tooltip: MapTooltip
@export var route_panel: RoutePanel
@export var confirm: ConfirmPanel
@export var tabs: TabNav
@export var dropdown: Dropdown
@export var filter_bar: FilterBar
@export var tooltip: Tooltip
@export var scroll_list: ScrollList
var components: Dictionary = {}   # name -> Control (used by tests)


static func create() -> ComponentGallery:
	return Kit.instantiate(SCENE) as ComponentGallery


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		_populate()
		_collect(sections)
		components["SkillNode"] = skill_tree.nodes[&"drv_fuel"]
		components["SkillLink"] = skill_tree.links[0]
		components["KitDialog"] = confirm
		components["Toast"] = components["NotificationStack"]


func _collect(n: Node) -> void:
	for c: Node in n.get_children():
		if c.has_meta(GALLERY_META):
			components[String(c.get_meta(GALLERY_META))] = c
		_collect(c)


func _populate() -> void:
	# Data presentation
	table.set_columns(TABLE_COLUMNS)
	var rows: Array[Dictionary] = []
	for i: int in 300:
		rows.append({"place": PLACES[i % PLACES.size()], "km": 40 + (i * 37) % 500, "reward": Money.rupees(2000 + (i * 7919) % 90000)})
	table.set_rows(rows)
	transaction_row.bind({"day": 4, "memo_key": &"FIN_MEMO_DIESEL", "account_key": &"FIN_ACCOUNT_FUEL", "amount": -Money.rupees(9783)})
	stat_card.set_stat(&"FMT_MONEY_VALUE", {"amount": {"money_compact": Money.rupees(425000)}}, 1250)
	financial_card.bind({"period_key": &"FIN_SUMMARY_LAST_30_DAYS", "income": Money.rupees(312000), "expense": Money.rupees(241500), "profit": Money.rupees(70500)})
	meter.set_value(18.0)
	kv_row.set_value(&"FMT_KM_VALUE", {"km": 258})
	# Business (real ledger data from the seeded fixture career)
	var lw: SimWorld = SimWorld.new(7)
	LedgerFixture.populate(lw, 10)
	ledger_card.bind(LedgerViews.account_card(lw.ledger, &"cash"))
	breakdown.bind(LedgerViews.breakdown(lw.ledger, 0, lw.clock.game_seconds + 1))
	vehicle_card.bind(GalleryFixtures.vehicle())
	driver_card.bind(GalleryFixtures.driver())
	depot_card.bind(GalleryFixtures.depot())
	contract_card.bind(GalleryFixtures.contract())
	chart.set_series(LedgerViews.daily_profit(lw.ledger, 0, lw.clock.day()))
	# RPG
	attribute_row.setup(4, 10, 2)
	xp_bar.bind({"level": 7, "xp": 1840, "xp_to_next": 3664})
	skill_tree.set_tree(GalleryFixtures.skill_tree())
	achievement_card.bind(GalleryFixtures.achievement())
	# Map
	marker.set_heading(0.6)
	map_tooltip.show_place(&"MAP_CITY_SOLAPUR", 67, 95)
	route_panel.bind(GalleryFixtures.route())
	# General
	var cost: KeyValueRow = KeyValueRow.create(&"UI_DEV_CONFIRM_COST")
	cost.set_money(-Money.rupees(380000))
	confirm.add_consequence(cost)
	tabs.set_tabs([{"id": &"a", "key": &"SET_TAB_GENERAL"}, {"id": &"b", "key": &"SET_TAB_GRAPHICS"}, {"id": &"c", "key": &"SET_TAB_AUDIO"}])
	dropdown.set_items([{"id": &"low", "key": &"SET_GRAPHICS_TIER_LOW"}, {"id": &"high", "key": &"SET_GRAPHICS_TIER_HIGH"}])
	filter_bar.add_chip(&"income", &"FIN_FILTER_INCOME")
	filter_bar.add_chip(&"expense", &"FIN_FILTER_EXPENSE")
	tooltip.set_lines([{"key": &"MAP_PIN_CITY"}])
	for i: int in 6:
		scroll_list.add_item(KeyValueRow.create(&"UI_COMMON_DAY_N_LABEL", &"UI_COMMON_DAY_N", {"day": i + 1}))


func _toast(key: StringName, args: Dictionary = {}) -> void:
	stack.push(key, args, StatusBadge.Status.INFO, 2.5)


# --- Scene-wired handlers ------------------------------------------------------
func _on_row_selected(i: int, _r: Dictionary) -> void:
	_toast(&"UI_DEV_TOAST_ROW_SELECTED", {"row": i})


func _on_sorted(_c: StringName, _a: bool) -> void:
	_toast(&"UI_DEV_TOAST_SORTED")


func _on_threshold(_l: StatusBadge.Status) -> void:
	_toast(&"UI_DEV_TOAST_THRESHOLD")


func _on_open_ledger() -> void:
	_toast(&"UI_DEV_TOAST_OPEN_LEDGER")


func _on_assign(id: StringName) -> void:
	_toast(&"UI_DEV_TOAST_ASSIGN", {"id": String(id)})


func _on_details(id: StringName) -> void:
	_toast(&"UI_DEV_TOAST_DETAILS", {"id": String(id)})


func _on_accept(id: StringName) -> void:
	_toast(&"UI_DEV_TOAST_ACCEPT", {"id": String(id)})


func _on_point(i: int, _v: int) -> void:
	_toast(&"UI_DEV_TOAST_POINT", {"index": i})


func _on_allocation(_id: StringName, p: int) -> void:
	_toast(&"UI_DEV_TOAST_ALLOCATION", {"points": p})


func _on_skill(id: StringName) -> void:
	_toast(&"UI_DEV_TOAST_SKILL", {"id": String(id)})


func _on_pin(id: StringName, _t: MapPin.PinType) -> void:
	_toast(&"UI_DEV_TOAST_PIN", {"id": String(id)})


func _on_route_confirmed() -> void:
	_toast(&"UI_DEV_TOAST_ROUTE")


func _on_cancelled() -> void:
	_toast(&"UI_DEV_TOAST_CANCELLED")


func _on_confirmed() -> void:
	_toast(&"UI_DEV_TOAST_CONFIRMED")


func _on_open_confirm_pressed() -> void:
	confirm.open()


func _on_tab(i: int, _id: StringName) -> void:
	_toast(&"UI_DEV_TOAST_TAB", {"index": i})


func _on_dropdown(id: StringName) -> void:
	_toast(&"UI_DEV_TOAST_DROPDOWN", {"id": String(id)})


func _on_filter(_s: Dictionary) -> void:
	_toast(&"UI_DEV_TOAST_FILTER")


func _on_search(q: String) -> void:
	_toast(&"UI_DEV_TOAST_SEARCH", {"query": q})


func _on_push_toast() -> void:
	stack.push(&"SYSTEM_TRUCK_DAMAGED", {}, StatusBadge.Status.WARN)


func _on_empty_action() -> void:
	_toast(&"UI_DEV_TOAST_EMPTY_ACTION")
