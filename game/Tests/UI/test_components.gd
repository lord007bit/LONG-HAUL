extends GutTest
## Behaviour of individual UI-kit components (not just instantiation).


func _theme_root() -> Control:
	var root: Control = Control.new()
	root.theme = ThemeFactory.build(UiTokens.Variant.DARK)
	root.size = Vector2(1600, 900)
	add_child_autofree(root)
	return root


func test_theme_defines_all_variations() -> void:
	var t: Theme = ThemeFactory.build(UiTokens.Variant.DARK)
	for v: String in ThemeFactory.VARIATIONS:
		assert_ne(t.get_type_variation_base(v), &"", "variation %s registered" % v)
	for variant: UiTokens.Variant in [UiTokens.Variant.LIGHT, UiTokens.Variant.HIGH_CONTRAST]:
		assert_not_null(ThemeFactory.build(variant))


func test_status_badge_pairs_glyph_with_colour() -> void:
	var root: Control = _theme_root()
	var glyphs: Dictionary = {}
	for st: StatusBadge.Status in [StatusBadge.Status.OK, StatusBadge.Status.WARN, StatusBadge.Status.ERROR, StatusBadge.Status.INFO]:
		var b: StatusBadge = StatusBadge.create(st, &"UI_COMMON_SEVERITY_OK")
		root.add_child(b)
		glyphs[b.glyph_label.text] = true
	assert_eq(glyphs.size(), 4, "each severity has a distinct shape")


func test_progress_meter_thresholds() -> void:
	var root: Control = _theme_root()
	var m: ProgressMeter = ProgressMeter.create(&"BIZ_VEHICLE_FUEL")
	root.add_child(m)
	m.set_thresholds(25.0, 10.0)
	m.set_value(80.0)
	watch_signals(m)
	m.set_value(60.0)
	m.set_value(20.0)
	m.set_value(5.0)
	assert_signal_emit_count(m, "threshold_crossed", 2)


func test_data_table_sort_filter_select_virtualise() -> void:
	var root: Control = _theme_root()
	var t: DataTable = DataTable.create()
	t.size = Vector2(800, 300)
	root.add_child(t)
	t.set_columns([
		{"id": &"name", "title_key": &"FIN_COL_DESCRIPTION", "kind": &"raw", "ratio": 2.0},
		{"id": &"amount", "title_key": &"FIN_COL_AMOUNT", "kind": &"money", "ratio": 1.0},
	])
	var rows: Array[Dictionary] = []
	for i: int in 5000:
		rows.append({"name": "row %d" % i, "amount": (i * 7919) % 100000 - 50000})
	t.set_rows(rows)
	await wait_process_frames(2)
	assert_lt(t.visible_row_controls(), 60, "only visible rows are instantiated")
	assert_gt(t.visible_row_controls(), 0)
	t.sort_by(&"amount", true)
	var prev: int = -9223372036854775807
	for i: int in 50:
		var a: int = int(t.row_at(i)["amount"])
		assert_gte(a, prev, "ascending")
		prev = a
	t.set_filter(func(r: Dictionary) -> bool: return int(r["amount"]) > 0)
	assert_gt(t.row_count(), 0)
	assert_lt(t.row_count(), 5000)
	watch_signals(t)
	t.select_view_index(0)
	assert_signal_emitted(t, "row_selected")


func test_search_field_debounces() -> void:
	var root: Control = _theme_root()
	var s: SearchField = SearchField.create()
	root.add_child(s)
	watch_signals(s)
	s.line_edit.text = "pu"
	s.line_edit.text_changed.emit("pu")
	s.line_edit.text = "pune"
	s.line_edit.text_changed.emit("pune")
	assert_signal_not_emitted(s, "search_changed")
	await wait_seconds(0.4)
	assert_signal_emit_count(s, "search_changed", 1)
	assert_signal_emitted_with_parameters(s, "search_changed", ["pune"])


func test_confirm_panel_defaults_to_cancel() -> void:
	var root: Control = _theme_root()
	var c: ConfirmPanel = ConfirmPanel.create(&"UI_DEV_CONFIRM_TITLE", &"UI_DEV_CONFIRM_BODY", &"UI_COMMON_CONFIRM", true)
	root.add_child(c)
	c.open()
	await wait_process_frames(2)
	assert_true(c.visible)
	assert_eq(root.get_viewport().gui_get_focus_owner(), c.get_button(KitDialog.RESULT_CANCEL), "safe choice focused")
	watch_signals(c)
	c.get_button(KitDialog.RESULT_CANCEL).pressed.emit()
	assert_signal_emitted(c, "cancelled")
	assert_false(c.visible)


func test_notification_stack_limits_visible() -> void:
	var root: Control = _theme_root()
	var n: NotificationStack = NotificationStack.create()
	root.add_child(n)
	for i: int in 6:
		n.push(&"SYSTEM_TRUCK_DAMAGED", {}, StatusBadge.Status.WARN, 30.0)
	assert_eq(n.visible_count(), 3)
	assert_eq(n.queued_count(), 3)


func test_driver_card_blocks_assign_when_exhausted() -> void:
	var root: Control = _theme_root()
	var vm: Dictionary = GalleryFixtures.driver()
	vm["fatigue_pm"] = 950
	var d: DriverCard = DriverCard.create(vm)
	root.add_child(d)
	assert_true(d.assign_button.disabled)
	vm["fatigue_pm"] = 200
	d.bind(vm)
	assert_false(d.assign_button.disabled)


func test_contract_card_ineligible() -> void:
	var root: Control = _theme_root()
	var vm: Dictionary = GalleryFixtures.contract()
	vm["eligible"] = false
	vm["reason_key"] = &"CON_NOT_ELIGIBLE"
	var c: ContractCard = ContractCard.create(vm)
	root.add_child(c)
	assert_true(c.accept_button.disabled)


func test_attribute_row_allocation_limits() -> void:
	var root: Control = _theme_root()
	var a: AttributeRow = AttributeRow.create(&"endurance", &"RPG_ATTR_ENDURANCE")
	root.add_child(a)
	a.setup(4, 10, 2)
	a.plus_button.pressed.emit()
	a.plus_button.pressed.emit()
	assert_eq(a.pending, 2)
	assert_true(a.plus_button.disabled, "no points left")
	a.minus_button.pressed.emit()
	assert_eq(a.pending, 1)


func test_skill_tree_canvas_nodes_links_zoom() -> void:
	var root: Control = _theme_root()
	var c: SkillTreeCanvas = SkillTreeCanvas.create()
	c.size = Vector2(500, 300)
	root.add_child(c)
	c.set_tree(GalleryFixtures.skill_tree())
	assert_eq(c.nodes.size(), 3)
	assert_eq(c.links.size(), 2)
	watch_signals(c)
	(c.nodes[&"drv_fuel"] as SkillNode).pressed.emit()
	assert_signal_emitted_with_parameters(c, "allocate_requested", [&"drv_fuel"])
	c.set_zoom(5.0)
	assert_almost_eq(c.zoom, 2.0, 0.0001)


func test_reputation_tiers() -> void:
	var root: Control = _theme_root()
	var r: ReputationMeter = ReputationMeter.create(&"RPG_REP_CEMENT_INDUSTRY")
	root.add_child(r)
	for case: Array in [[-100, &"RPG_REP_TIER_BLACKLISTED"], [-40, &"RPG_REP_TIER_DISTRUSTED"], [0, &"RPG_REP_TIER_NEUTRAL"], [20, &"RPG_REP_TIER_RELIABLE"], [57, &"RPG_REP_TIER_TRUSTED"], [80, &"RPG_REP_TIER_PREFERRED"]]:
		r.set_value(case[0])
		assert_eq(ReputationMeter.tier_key(case[0]), case[1], "value %d" % case[0])


func test_route_panel_shows_sim_total() -> void:
	var root: Control = _theme_root()
	var p: RoutePanel = RoutePanel.create(GalleryFixtures.route())
	root.add_child(p)
	assert_eq(p.stop_count(), 1)
	assert_true(p.total_row.value_label.text.contains("₹"))
	watch_signals(p)
	p.confirm_button.pressed.emit()
	assert_signal_emitted(p, "route_confirmed")


func test_map_pin_tooltip_on_focus() -> void:
	var root: Control = _theme_root()
	var pin: MapPin = MapPin.create(&"p1", MapPin.PinType.FUEL, &"MAP_CITY_LATUR")
	root.add_child(pin)
	pin.grab_focus()
	assert_true(pin.is_tooltip_visible())
	pin.release_focus()
	assert_false(pin.is_tooltip_visible())
