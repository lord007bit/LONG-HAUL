class_name ComponentGallery
extends ScreenBase
## Every UI-kit component, fed by fixtures (ui-ux-plan §5.3). Every interactive
## control is wired to a toast so its effect is observable.

var sections: VBoxContainer
var stack: NotificationStack
var components: Dictionary = {}   # name -> Control (used by tests)
var back_button: LocButton


func _init() -> void:
	super()
	var root: VBoxContainer = Kit.vbox(10)
	set_body(root, false)
	var head: HBoxContainer = Kit.hbox()
	root.add_child(head)
	var t: LocLabel = LocLabel.new(&"UI_DEV_COMPONENT_GALLERY", {}, &"LabelTitle")
	Kit.expand(t)
	head.add_child(t)
	back_button = LocButton.new(&"UI_COMMON_BACK", &"ButtonSecondary")
	back_button.pressed.connect(func() -> void: go(&"back"))
	head.add_child(back_button)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	sections = Kit.vbox(18)
	sections.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(sections)
	stack = NotificationStack.new()
	_build()


func _ready() -> void:
	# The stack overlays the gallery bottom-right.
	stack.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	stack.position -= Vector2(420, 260)
	stack.custom_minimum_size = Vector2(400, 240)
	add_child(stack)


func _toast(key: StringName, args: Dictionary = {}) -> void:
	stack.push(key, args, StatusBadge.Status.INFO, 2.5)


func _section(title_key: StringName) -> HFlowContainer:
	sections.add_child(LocLabel.new(title_key, {}, &"LabelHeading"))
	var flow: HFlowContainer = HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 12)
	flow.add_theme_constant_override("v_separation", 12)
	sections.add_child(flow)
	return flow


func _add(flow: Container, name: String, c: Control, min_w: float = 280.0) -> Control:
	c.custom_minimum_size.x = maxf(c.custom_minimum_size.x, min_w)
	flow.add_child(c)
	components[name] = c
	return c


func _build() -> void:
	# --- Data presentation -------------------------------------------------
	var data: HFlowContainer = _section(&"UI_DEV_SECTION_DATA")
	var table: DataTable = DataTable.new()
	table.custom_minimum_size = Vector2(560, 220)
	table.set_columns([
		{"id": &"place", "title_key": &"FIN_COL_DESCRIPTION", "kind": &"key", "ratio": 2.0},
		{"id": &"km", "title_key": &"CON_DISTANCE", "kind": &"int", "ratio": 1.0},
		{"id": &"reward", "title_key": &"FIN_COL_AMOUNT", "kind": &"money", "ratio": 1.0},
	])
	var rows: Array[Dictionary] = []
	var places: Array[StringName] = [&"MAP_CITY_PUNE", &"MAP_CITY_SOLAPUR", &"MAP_CITY_LATUR", &"MAP_CITY_DHARASHIV", &"MAP_CITY_MUMBAI", &"MAP_CITY_NAGPUR"]
	for i: int in 300:
		rows.append({"place": places[i % places.size()], "km": 40 + (i * 37) % 500, "reward": Money.rupees(2000 + (i * 7919) % 90000)})
	table.set_rows(rows)
	table.row_selected.connect(func(i: int, _r: Dictionary) -> void: _toast(&"UI_DEV_TOAST_ROW_SELECTED", {"row": i}))
	table.sort_requested.connect(func(_c: StringName, _a: bool) -> void: _toast(&"UI_DEV_TOAST_SORTED"))
	_add(data, "DataTable", table, 560)
	var hdr: SortableHeader = SortableHeader.new(&"demo", &"FIN_COL_AMOUNT")
	hdr.sort_changed.connect(func(_c: StringName, _a: bool) -> void: _toast(&"UI_DEV_TOAST_SORTED"))
	_add(data, "SortableHeader", hdr, 160)
	_add(data, "TransactionRow", TransactionRow.new({"day": 4, "memo_key": &"FIN_MEMO_DIESEL", "account_key": &"FIN_ACCOUNT_FUEL", "amount": -Money.rupees(9783)}))
	_add(data, "InfoCard", InfoCard.new(&"UI_DEV_INFO_TITLE", &"UI_DEV_INFO_BODY"))
	var stat: StatCard = StatCard.new(&"FIN_SUMMARY_INCOME")
	stat.set_stat(&"FMT_MONEY_VALUE", {"amount": {"money_compact": Money.rupees(425000)}}, 1250)
	_add(data, "StatCard", stat, 200)
	_add(data, "FinancialSummaryCard", FinancialSummaryCard.new({"period_key": &"FIN_SUMMARY_LAST_30_DAYS", "income": Money.rupees(312000), "expense": Money.rupees(241500), "profit": Money.rupees(70500)}))
	var badges: HBoxContainer = Kit.hbox()
	for st: StatusBadge.Status in [StatusBadge.Status.OK, StatusBadge.Status.WARN, StatusBadge.Status.ERROR, StatusBadge.Status.INFO]:
		badges.add_child(StatusBadge.new(st, StringName("UI_COMMON_SEVERITY_%s" % StatusBadge.Status.keys()[st])))
	_add(data, "StatusBadge", badges)
	var meter: ProgressMeter = ProgressMeter.new(&"BIZ_VEHICLE_FUEL")
	meter.set_thresholds(25.0, 10.0)
	meter.set_value(18.0)
	meter.threshold_crossed.connect(func(_l: StatusBadge.Status) -> void: _toast(&"UI_DEV_TOAST_THRESHOLD"))
	_add(data, "ProgressMeter", meter)
	_add(data, "KeyValueRow", KeyValueRow.new(&"CON_DISTANCE", &"FMT_KM_VALUE", {"km": 258}))

	# --- Business --------------------------------------------------------
	var biz: HFlowContainer = _section(&"UI_DEV_SECTION_BUSINESS")
	var lw: SimWorld = SimWorld.new(7)
	LedgerFixture.populate(lw, 10)
	var lc: LedgerCard = LedgerCard.new(LedgerViews.account_card(lw.ledger, &"cash"))
	lc.open_requested.connect(func() -> void: _toast(&"UI_DEV_TOAST_OPEN_LEDGER"))
	_add(biz, "LedgerCard", lc, 320)
	_add(biz, "RevenueExpenseSummary", RevenueExpenseSummary.new(LedgerViews.breakdown(lw.ledger, 0, lw.clock.game_seconds + 1)), 320)
	var fv: FleetVehicleCard = FleetVehicleCard.new(GalleryFixtures.vehicle())
	fv.assign_requested.connect(func(id: StringName) -> void: _toast(&"UI_DEV_TOAST_ASSIGN", {"id": String(id)}))
	fv.details_requested.connect(func(id: StringName) -> void: _toast(&"UI_DEV_TOAST_DETAILS", {"id": String(id)}))
	_add(biz, "FleetVehicleCard", fv)
	var dc: DriverCard = DriverCard.new(GalleryFixtures.driver())
	dc.assign_requested.connect(func(id: StringName) -> void: _toast(&"UI_DEV_TOAST_ASSIGN", {"id": String(id)}))
	dc.profile_requested.connect(func(id: StringName) -> void: _toast(&"UI_DEV_TOAST_DETAILS", {"id": String(id)}))
	_add(biz, "DriverCard", dc)
	var dep: DepotCard = DepotCard.new(GalleryFixtures.depot())
	dep.manage_requested.connect(func(id: StringName) -> void: _toast(&"UI_DEV_TOAST_DETAILS", {"id": String(id)}))
	_add(biz, "DepotCard", dep)
	var cc: ContractCard = ContractCard.new(GalleryFixtures.contract())
	cc.accept_requested.connect(func(id: StringName) -> void: _toast(&"UI_DEV_TOAST_ACCEPT", {"id": String(id)}))
	cc.details_requested.connect(func(id: StringName) -> void: _toast(&"UI_DEV_TOAST_DETAILS", {"id": String(id)}))
	_add(biz, "ContractCard", cc)
	var chart: ReportChart = ReportChart.new(ReportChart.Mode.BAR)
	chart.set_series(LedgerViews.daily_profit(lw.ledger, 0, lw.clock.day()))
	chart.point_hovered.connect(func(i: int, _v: int) -> void: _toast(&"UI_DEV_TOAST_POINT", {"index": i}))
	_add(biz, "ReportChart", chart, 360)

	# --- RPG ---------------------------------------------------------------
	var rpg: HFlowContainer = _section(&"UI_DEV_SECTION_RPG")
	var attr: AttributeRow = AttributeRow.new(&"endurance", &"RPG_ATTR_ENDURANCE")
	attr.setup(4, 10, 2)
	attr.allocation_changed.connect(func(_id: StringName, p: int) -> void: _toast(&"UI_DEV_TOAST_ALLOCATION", {"points": p}))
	_add(rpg, "AttributeRow", attr)
	var xp: XpBar = XpBar.new()
	xp.bind({"level": 7, "xp": 1840, "xp_to_next": 3664})
	_add(rpg, "XpBar", xp)
	var tree: SkillTreeCanvas = SkillTreeCanvas.new()
	tree.custom_minimum_size = Vector2(440, 200)
	tree.set_tree(GalleryFixtures.skill_tree())
	tree.allocate_requested.connect(func(id: StringName) -> void: _toast(&"UI_DEV_TOAST_SKILL", {"id": String(id)}))
	_add(rpg, "SkillTreeCanvas", tree, 440)
	components["SkillNode"] = tree.nodes[&"drv_fuel"]
	components["SkillLink"] = tree.links[0]
	_add(rpg, "UnlockIndicator", UnlockIndicator.new(15), 200)
	_add(rpg, "AchievementCard", AchievementCard.new(GalleryFixtures.achievement()))
	var rep: ReputationMeter = ReputationMeter.new(&"RPG_REP_CEMENT_INDUSTRY")
	rep.set_value(57)
	_add(rpg, "ReputationMeter", rep)

	# --- Map -----------------------------------------------------------------
	var map: HFlowContainer = _section(&"UI_DEV_SECTION_MAP")
	var pins: HBoxContainer = Kit.hbox()
	for pt: int in MapPin.PinType.size():
		var pin: MapPin = MapPin.new(StringName("pin_%d" % pt), pt as MapPin.PinType, &"MAP_CITY_DHARASHIV")
		pin.pin_selected.connect(func(id: StringName, _t: MapPin.PinType) -> void: _toast(&"UI_DEV_TOAST_PIN", {"id": String(id)}))
		pins.add_child(pin)
	_add(map, "MapPin", pins, 300)
	var marker: LocationMarker = LocationMarker.new(LocationMarker.Kind.PLAYER)
	marker.set_heading(0.6)
	_add(map, "LocationMarker", marker, 40)
	var mt: MapTooltip = MapTooltip.new()
	mt.show_place(&"MAP_CITY_SOLAPUR", 67, 95)
	_add(map, "MapTooltip", mt, 200)
	var rp: RoutePanel = RoutePanel.new(GalleryFixtures.route())
	rp.route_confirmed.connect(func() -> void: _toast(&"UI_DEV_TOAST_ROUTE"))
	rp.route_cancelled.connect(func() -> void: _toast(&"UI_DEV_TOAST_CANCELLED"))
	_add(map, "RoutePanel", rp, 320)

	# --- General -------------------------------------------------------------
	var gen: HFlowContainer = _section(&"UI_DEV_SECTION_GENERAL")
	var confirm: ConfirmPanel = ConfirmPanel.new(&"UI_DEV_CONFIRM_TITLE", &"UI_DEV_CONFIRM_BODY", &"UI_COMMON_CONFIRM", true)
	var cost: KeyValueRow = KeyValueRow.new(&"UI_DEV_CONFIRM_COST")
	cost.set_money(-Money.rupees(380000))
	confirm.add_consequence(cost)
	confirm.confirmed.connect(func() -> void: _toast(&"UI_DEV_TOAST_CONFIRMED"))
	confirm.cancelled.connect(func() -> void: _toast(&"UI_DEV_TOAST_CANCELLED"))
	var open_confirm: LocButton = LocButton.new(&"UI_DEV_OPEN_CONFIRM", &"ButtonSecondary")
	open_confirm.pressed.connect(func() -> void: confirm.open())
	var dialog_box: VBoxContainer = Kit.vbox()
	dialog_box.add_child(open_confirm)
	dialog_box.add_child(confirm)
	_add(gen, "ConfirmPanel", dialog_box)
	components["KitDialog"] = confirm
	var tabs: TabNav = TabNav.new()
	tabs.set_tabs([{"id": &"a", "key": &"SET_TAB_GENERAL"}, {"id": &"b", "key": &"SET_TAB_GRAPHICS"}, {"id": &"c", "key": &"SET_TAB_AUDIO"}])
	tabs.tab_changed.connect(func(i: int, _id: StringName) -> void: _toast(&"UI_DEV_TOAST_TAB", {"index": i}))
	_add(gen, "TabNav", tabs)
	var dd: Dropdown = Dropdown.new()
	dd.set_items([{"id": &"low", "key": &"SET_GRAPHICS_TIER_LOW"}, {"id": &"high", "key": &"SET_GRAPHICS_TIER_HIGH"}])
	dd.value_changed.connect(func(id: StringName) -> void: _toast(&"UI_DEV_TOAST_DROPDOWN", {"id": String(id)}))
	_add(gen, "Dropdown", dd, 200)
	var fb: FilterBar = FilterBar.new(true)
	fb.add_chip(&"income", &"FIN_FILTER_INCOME")
	fb.add_chip(&"expense", &"FIN_FILTER_EXPENSE")
	fb.filters_changed.connect(func(_s: Dictionary) -> void: _toast(&"UI_DEV_TOAST_FILTER"))
	_add(gen, "FilterBar", fb, 420)
	var sf: SearchField = SearchField.new()
	sf.search_changed.connect(func(q: String) -> void: _toast(&"UI_DEV_TOAST_SEARCH", {"query": q}))
	_add(gen, "SearchField", sf)
	var toast_btn: LocButton = LocButton.new(&"UI_DEV_PUSH_TOAST", &"ButtonSecondary")
	toast_btn.pressed.connect(func() -> void: stack.push(&"SYSTEM_TRUCK_DAMAGED", {}, StatusBadge.Status.WARN))
	_add(gen, "NotificationStack", toast_btn, 200)
	components["Toast"] = toast_btn
	_add(gen, "Tooltip", Tooltip.new(&"MAP_CITY_LATUR", [{"key": &"MAP_PIN_CITY"}]), 200)
	var sl: ScrollList = ScrollList.new()
	sl.custom_minimum_size = Vector2(260, 120)
	for i: int in 6:
		sl.add_item(KeyValueRow.new(&"UI_COMMON_DAY_N_LABEL", &"UI_COMMON_DAY_N", {"day": i + 1}))
	_add(gen, "ScrollList", sl)
	var es: EmptyState = EmptyState.new(&"FIN_LEDGER_EMPTY_TITLE", &"FIN_LEDGER_EMPTY_BODY", &"UI_DEV_EMPTY_ACTION")
	es.action_pressed.connect(func() -> void: _toast(&"UI_DEV_TOAST_EMPTY_ACTION"))
	_add(gen, "EmptyState", es)
