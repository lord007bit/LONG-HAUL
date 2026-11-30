extends GutTest
## Behaviour of the garage, dealer and workshop screens (Stage 3 testing:
## "UI component tests for garage, dealer, workshop"). Each test drives the
## screen the way a player would (select a row, press a button, confirm) and
## checks the career state through the Sim, plus the feedback toast.

const SEED: int = 4242


func before_each() -> void:
	SimHost.paused = true
	SimHost.new_career(SEED)


func after_all() -> void:
	SimHost.paused = false


func _host(screen: Control) -> Control:
	var root: Control = Control.new()
	root.theme = ThemeFactory.build(UiTokens.Variant.DARK)
	root.size = Vector2(1600, 900)
	add_child_autofree(root)
	root.add_child(screen)
	return root


## Owner tops up the business account (test fixture: a direct Sim posting,
## as a "capital injection" would be).
func _inject_cash(rupees: int) -> void:
	var w: SimWorld = SimHost.world
	var r: SimResult = w.ledger.post(&"cash", &"owner_equity", Money.rupees(rupees), &"test_capital", w.clock.game_seconds)
	assert_true(r.ok, "fixture capital posted")


func test_starter_career_has_the_lp1109_on_a_loan() -> void:
	var w: SimWorld = SimHost.world
	assert_eq(w.fleet.trucks.size(), 1, "one starter truck")
	var t: FleetTruck = w.fleet.active()
	assert_not_null(t, "starter truck is active")
	assert_eq(t.model, &"lp1109")
	assert_not_null(w.fleet.loan_for(t.id), "starter truck is financed")
	assert_eq(w.ledger.balance(&"cash"), Money.rupees(40000), "starter cash in hand")


func test_garage_shows_fleet_specs_condition_and_upgrades() -> void:
	var g: GarageScreen = GarageScreen.create()
	_host(g)
	await wait_process_frames(2)
	assert_eq(g.fleet_list.item_count(), 1, "one fleet card")
	assert_gt(g.spec_rows.get_child_count(), 8, "spec rows")
	assert_gt(g.own_rows.get_child_count(), 5, "ownership rows incl. loan")
	assert_eq(g.condition_flow.get_child_count(), VehicleCondition.COMPONENTS.size(), "a meter per component")
	assert_not_null(g.preview.visual, "the truck is on the turntable")
	assert_eq(g.upgrade_table._rows.size(), TruckCatalog.shared().upgrade_ids().size(), "every upgrade listed")


func test_garage_upgrade_preview_then_fit() -> void:
	_inject_cash(200000)
	var g: GarageScreen = GarageScreen.create()
	_host(g)
	await wait_process_frames(2)
	watch_signals(g)
	var idx: int = -1
	for i: int in g.upgrade_table._rows.size():
		if g.upgrade_table._rows[i]["id"] == &"ecu_remap":
			idx = i
	assert_gt(idx, -1, "ecu remap listed")
	g._on_upgrade_selected(idx, g.upgrade_table._rows[idx])
	# Heading + torque/power deltas + wear multiplier + cost.
	var texts: PackedStringArray = []
	for c: Node in g.upgrade_preview.get_children():
		if c is KeyValueRow:
			texts.append((c as KeyValueRow).value_label.text)
	assert_gt(texts.size(), 2, "preview shows before → after rows: %s" % [texts])
	assert_true(" → ".join(texts).contains("→"), "values formatted as before → after")
	assert_false(g.fit_button.disabled, "fit enabled for a compatible upgrade")
	var cash0: int = SimHost.world.ledger.balance(&"cash")
	g._on_fit_pressed()
	var t: FleetTruck = SimHost.world.fleet.active()
	assert_true(t.upgrades.has(&"ecu_remap"), "upgrade fitted")
	assert_lt(SimHost.world.ledger.balance(&"cash"), cash0, "paid for it")
	assert_signal_emitted(g, "notify", "toast shown")
	assert_true(g.fit_button.disabled, "cannot fit twice")


func test_garage_customise_previews_before_paying() -> void:
	_inject_cash(100000)
	var g: GarageScreen = GarageScreen.create()
	_host(g)
	await wait_process_frames(2)
	var t: FleetTruck = SimHost.world.fleet.active()
	var other: StringName = &""
	for id: StringName in g.paint_drop.item_ids():
		if id != t.paint:
			other = id
			break
	var cash0: int = SimHost.world.ledger.balance(&"cash")
	g.paint_drop.select_id(other)
	g._on_paint_changed(other)
	assert_eq(SimHost.world.ledger.balance(&"cash"), cash0, "preview is free")
	assert_ne(t.paint, other, "preview does not change the truck yet")
	g._on_paint_pressed()
	assert_eq(SimHost.world.fleet.active().paint, other, "paint applied")
	assert_lt(SimHost.world.ledger.balance(&"cash"), cash0, "paint paid for")


func test_dealer_buy_used_on_loan_and_set_active() -> void:
	_inject_cash(600000)
	var d: DealerScreen = DealerScreen.create()
	_host(d)
	await wait_process_frames(2)
	watch_signals(d)
	var rows: Array[Dictionary] = d.rows()
	assert_gt(rows.size(), 0, "used listings")
	d._on_row_selected(0, rows[0])
	d.tenure_drop.select_id(&"36")
	d.down_slider.value = 40.0
	d._update_finance()
	assert_gt(d.finance_rows.get_child_count(), 5, "finance breakdown shown")
	assert_gt(d.compare_rows.get_child_count(), 8, "spec comparison shown")
	var cash0: int = SimHost.world.ledger.balance(&"cash")
	d._on_buy_pressed()
	assert_true(d.confirm.visible, "purchase asks for confirmation")
	assert_gt(d.confirm.consequence_box.get_child_count(), 1, "confirmation lists the money")
	d.confirm.confirm_button.pressed.emit()
	var w: SimWorld = SimHost.world
	assert_eq(w.fleet.trucks.size(), 2, "truck bought")
	assert_lt(w.ledger.balance(&"cash"), cash0, "down payment + fee paid")
	assert_signal_emitted(d, "notify", "toast shown")
	var new_id: StringName = &""
	for id: StringName in w.fleet.truck_ids():
		if id != w.fleet.active_truck:
			new_id = id
	assert_not_null(w.fleet.loan_for(new_id), "financed")
	# Make it the active truck from the garage fleet list.
	var g: GarageScreen = GarageScreen.create()
	_host(g)
	await wait_process_frames(2)
	SimHost.execute(FleetCommands.SetActiveTruck.new(new_id))
	assert_eq(w.fleet.active_truck, new_id, "active truck switched")


func test_dealer_refuses_when_cash_is_short() -> void:
	var d: DealerScreen = DealerScreen.create()
	_host(d)
	await wait_process_frames(2)
	watch_signals(d)
	d._on_tab_changed(1, &"new")
	var rows: Array[Dictionary] = d.rows()
	d._on_row_selected(0, rows[0])
	d.tenure_drop.select_id(&"0")
	d._on_buy_pressed()
	d.confirm.confirm_button.pressed.emit()
	assert_eq(SimHost.world.fleet.trucks.size(), 1, "nothing bought")
	assert_signal_emitted(d, "notify", "error shown")
	var p: Array = get_signal_parameters(d, "notify")
	assert_eq(p[2], StatusBadge.Status.ERROR, "as an error")


func test_dealer_sell_needs_a_second_truck() -> void:
	var d: DealerScreen = DealerScreen.create()
	_host(d)
	await wait_process_frames(2)
	assert_true(d.sell_button.disabled, "cannot sell the only truck")


func test_workshop_inspect_then_repair() -> void:
	_inject_cash(100000)
	var w: SimWorld = SimHost.world
	var t: FleetTruck = w.fleet.active()
	t.condition.condition[&"brakes"] = 0.4
	var ws: WorkshopScreen = WorkshopScreen.create()
	_host(ws)
	await wait_process_frames(2)
	watch_signals(ws)
	ws.tier_drop.select_id(&"3")
	ws._on_tier_changed(&"3")
	assert_true(ws.repair_button.disabled, "repairs need an inspection")
	ws._on_inspect_pressed()
	assert_false(t.last_inspection.is_empty(), "inspected")
	var idx: int = VehicleCondition.COMPONENTS.find(&"brakes")
	ws._on_row_selected(idx, ws.table._rows[idx])
	assert_false(ws.repair_button.disabled, "repair available")
	var cash0: int = w.ledger.balance(&"cash")
	ws._on_replace_pressed()
	assert_gt(t.condition.get_c(&"brakes"), 0.95, "brakes replaced")
	assert_lt(w.ledger.balance(&"cash"), cash0, "paid")
	assert_signal_emitted(ws, "notify", "toast shown")


func test_workshop_full_service() -> void:
	_inject_cash(100000)
	for c: StringName in VehicleCondition.COMPONENTS:
		SimHost.world.fleet.active().condition.km_since_service[c] = 25000.0
	var ws: WorkshopScreen = WorkshopScreen.create()
	_host(ws)
	await wait_process_frames(2)
	var cash0: int = SimHost.world.ledger.balance(&"cash")
	ws._on_service_pressed()
	assert_lt(SimHost.world.ledger.balance(&"cash"), cash0, "service paid")
	var t: FleetTruck = SimHost.world.fleet.active()
	var serviced: int = 0
	for comp: Dictionary in TruckCatalog.shared().components():
		if float(comp.get("service_km", 0.0)) > 0.0:
			serviced += 1
			assert_almost_eq(float(t.condition.km_since_service.get(StringName(comp["id"]), -1.0)), 0.0, 0.01, "%s service interval reset" % comp["id"])
	assert_gt(serviced, 2, "service covers the serviceable parts")


func test_workshop_diy_locked_without_repair_proficiency() -> void:
	var ws: WorkshopScreen = WorkshopScreen.create()
	_host(ws)
	await wait_process_frames(2)
	var idx: int = VehicleCondition.COMPONENTS.find(&"brakes")
	ws._on_row_selected(idx, ws.table._rows[idx])
	assert_true(ws.diy_repair_button.disabled, "DIY repair needs Repair Proficiency")
	assert_true(ws.diy_service_button.disabled, "DIY service needs its node")
	assert_true(ws.diy_inspect_button.disabled, "DIY inspection needs Engine Diagnostics")
	assert_eq(ws.diy_status.key, &"WSH_DIY_LOCKED", "locked note")


func test_workshop_diy_repair_costs_parts_and_time() -> void:
	_inject_cash(100000)
	var w: SimWorld = SimHost.world
	var p: RpgProfile = w.profile
	p.skills[&"repair_proficiency"] = 1
	p.attributes[&"mechanical"] = 10
	var t: FleetTruck = w.fleet.active()
	t.condition.condition[&"brakes"] = 0.4
	var ws: WorkshopScreen = WorkshopScreen.create()
	_host(ws)
	await wait_process_frames(2)
	var idx: int = VehicleCondition.COMPONENTS.find(&"brakes")
	ws._on_row_selected(idx, ws.table._rows[idx])
	assert_false(ws.diy_repair_button.disabled, "DIY repair available")
	assert_eq(ws.diy_quote.key, &"WSH_DIY_QUOTE", "parts quote shown")
	var cash0: int = w.ledger.balance(&"cash")
	var t0: int = w.clock.game_seconds
	ws._on_diy_repair_pressed()
	assert_gt(t.condition.get_c(&"brakes"), 0.4, "brakes improved")
	assert_lte(t.condition.get_c(&"brakes"), RpgRules.diy_quality(p) + 0.001, "capped by DIY quality")
	assert_lt(w.ledger.balance(&"cash"), cash0, "parts paid")
	assert_gt(w.clock.game_seconds, t0, "your own time passed")


# --- Stage 6 follow-up: overdraft and the bank holding the original truck -------

## Drains cash, puts an unavoidable cost on the bank's line, then lets three
## EMIs go unpaid so the bank holds the (protected) starter truck.
func _bank_holds_the_truck() -> TruckLoan:
	var w: SimWorld = SimHost.world
	assert_true(w.execute(LedgerCommands.RecordExpense.new(&"food_rest", w.ledger.balance(&"cash"), &"test_drain")).ok)
	w.ledger.post(&"maintenance", &"cash", w.credit.limit_paise, &"test_drain", w.clock.game_seconds)
	w.credit.settle(w)
	for i: int in SimClock.DAYS_PER_MONTH * 3 + 1:
		w.tick(SimClock.SECONDS_PER_DAY)
	var l: TruckLoan = w.fleet.loan_for(w.fleet.original_truck)
	assert_true(w.fleet.repossession_held(l), "the bank holds the starter truck")
	return l


func test_garage_header_shows_the_overdraft_and_restructure_keeps_the_truck() -> void:
	var l: TruckLoan = _bank_holds_the_truck()
	var w: SimWorld = SimHost.world
	var g: GarageScreen = GarageScreen.create()
	_host(g)
	await wait_process_frames(2)
	assert_eq(g.cash_label.key, &"GAR_CASH_OVERDRAFT", "the header shows the line in use")
	assert_not_null(g.restructure_button, "restructure offered")
	assert_not_null(g.surrender_button, "surrender offered while the bank holds the truck")
	g.restructure_button.pressed.emit()
	assert_true(g.confirm.visible, "restructure asks first")
	assert_gt(g.confirm.consequence_box.get_child_count(), 4, "new terms shown before agreeing")
	g.confirm.confirm_button.pressed.emit()
	await wait_process_frames(1)
	assert_eq(l.missed, 0, "restructured")
	assert_eq(l.restructures, 1)
	assert_true(w.fleet.trucks.has(w.fleet.original_truck), "truck kept")


func test_garage_surrender_needs_confirmation() -> void:
	_bank_holds_the_truck()
	var w: SimWorld = SimHost.world
	var tid: StringName = w.fleet.original_truck
	var g: GarageScreen = GarageScreen.create()
	_host(g)
	await wait_process_frames(2)
	g.surrender_button.pressed.emit()
	assert_true(g.confirm.visible)
	assert_true(g.confirm.danger, "a danger confirm")
	assert_true(w.fleet.trucks.has(tid), "nothing happens before confirming")
	g.confirm.confirm_button.pressed.emit()
	await wait_process_frames(1)
	assert_false(w.fleet.trucks.has(tid), "handed over with consent")
	assert_eq(w.ledger.trial_balance_difference(), 0)
