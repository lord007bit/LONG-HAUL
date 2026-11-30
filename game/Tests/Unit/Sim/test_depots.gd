extends GutTest
## Stage 5 depots: buying and leasing, modules, running costs and storage
## revenue by depot dimension, fuel and loading effects on fleet trips,
## home-depot returns, depot loans and closing/selling.


func _days(w: SimWorld, n: int) -> void:
	for i: int in n * 24:
		w.tick(SimClock.SECONDS_PER_HOUR)


func _by(w: SimWorld, depot: StringName) -> Dictionary:
	return w.ledger.day_pl(0, w.clock.day(), &"depot", depot)["by_account"]


func test_every_depot_site_is_on_the_road_network() -> void:
	for id: StringName in BusinessData.shared().depot_ids():
		var place: StringName = StringName(BusinessData.shared().depot(id)["place"])
		assert_not_null(ContractRoutes.route(place, &"pune"), "%s reachable" % id)
		assert_ne(ContractRoutes.region_of(place), &"", "%s has a region" % id)


func test_buy_depot_capitalises_price() -> void:
	var w: SimWorld = FleetFixture.company()
	var cash: int = w.ledger.balance(&"cash")
	var price: int = DepotRules.price_paise(&"solapur_midc")
	assert_true(w.execute(BusinessCommands.AcquireDepot.new(&"solapur_midc", true)).ok)
	assert_eq(cash - w.ledger.balance(&"cash"), price)
	assert_eq(w.ledger.balance(&"depot_property"), price)
	assert_eq(int(w.business.depots.get_depot(&"solapur_midc")["book"]), price)
	assert_eq(w.execute(BusinessCommands.AcquireDepot.new(&"solapur_midc", true)).error_key, &"ERR_BIZ_DEPOT_OWNED")
	assert_eq(w.ledger.reconcile(), [] as Array[StringName])


func test_lease_pays_rent_and_daily_costs_by_depot() -> void:
	var w: SimWorld = FleetFixture.company()
	assert_true(w.execute(BusinessCommands.AcquireDepot.new(&"nashik", false)).ok)
	assert_eq(w.ledger.balance(&"depot_property"), 0, "a lease is not an asset")
	var first: int = int(_by(w, &"nashik").get(&"depot_costs", 0))
	assert_eq(first, DepotRules.lease_day_paise(&"nashik") * SimClock.DAYS_PER_MONTH)
	var daily: int = DepotRules.daily_cost(w, &"nashik")
	_days(w, 3)
	assert_eq(int(_by(w, &"nashik").get(&"depot_costs", 0)) - first, daily * 3)


func test_region_lock_and_company_expansion() -> void:
	var w: SimWorld = FleetFixture.company()
	assert_eq(w.execute(BusinessCommands.AcquireDepot.new(&"hazira", false)).error_key, &"ERR_BIZ_DEPOT_REGION_LOCKED")
	w.profile.skills[&"company_expansion"] = 2
	assert_true(DepotRules.region_allowed(w, &"hazira"))


func test_modules_cost_upkeep_and_storage_revenue() -> void:
	var w: SimWorld = FleetFixture.company()
	w.execute(BusinessCommands.AcquireDepot.new(&"chakan", true))
	var before: int = DepotRules.daily_cost(w, &"chakan")
	var cost: int = DepotRules.module_cost(&"chakan", &"warehouse", 1)
	var book: int = int(w.business.depots.get_depot(&"chakan")["book"])
	assert_true(w.execute(BusinessCommands.BuildDepotModule.new(&"chakan", &"warehouse")).ok)
	assert_eq(int(w.business.depots.get_depot(&"chakan")["book"]), book + cost, "modules are capitalised")
	assert_gt(DepotRules.daily_cost(w, &"chakan"), before, "modules add upkeep")
	var rev: int = DepotRules.storage_revenue_day(w, &"chakan")
	assert_gt(rev, 0)
	var u: float = DepotRules.warehouse_utilisation(w, &"chakan")
	assert_between(u, 0.0, 1.0)
	_days(w, 2)
	assert_eq(int(_by(w, &"chakan").get(&"storage_income", 0)), rev * 2)
	var rows: Array[Dictionary] = BusinessViews.by_dimension(w, &"depot", 30)
	assert_eq(rows.size(), 1)
	assert_eq(int(rows[0]["income"]), rev * 2)
	w.ledger.post(&"cash", &"owner_equity", 2_000_000_000, &"test", w.clock.game_seconds, &"FIN_MEMO_STARTING_CAPITAL")
	for m: StringName in BusinessData.shared().module_ids():
		for i: int in 5:
			if w.business.depots.level(&"chakan", m) >= BusinessData.shared().module_max_level(m):
				break
			assert_true(w.execute(BusinessCommands.BuildDepotModule.new(&"chakan", m)).ok)
	assert_eq(w.execute(BusinessCommands.BuildDepotModule.new(&"chakan", &"parking")).error_key, &"ERR_BIZ_MODULE_MAX")


func test_fuel_station_discount_and_faster_loading() -> void:
	var w: SimWorld = FleetFixture.company()
	var base: int = FleetSim.fuel_price(w, &"desh", &"solapur")
	var c: Contract = FleetFixture.contract(w, &"solapur", &"pune", 5000)
	var load_before: int = FleetSim._loading_s(w, c)
	w.execute(BusinessCommands.AcquireDepot.new(&"solapur_midc", true))
	w.execute(BusinessCommands.BuildDepotModule.new(&"solapur_midc", &"fuel"))
	w.execute(BusinessCommands.BuildDepotModule.new(&"solapur_midc", &"loading"))
	assert_lt(FleetSim.fuel_price(w, &"desh", &"solapur"), base, "depot diesel is cheaper")
	assert_lt(FleetSim._loading_s(w, c), load_before, "loading bays cut loading time")


func test_driver_returns_to_home_depot() -> void:
	var w: SimWorld = FleetFixture.company()
	w.execute(BusinessCommands.AcquireDepot.new(&"solapur_midc", true))
	var t: FleetTruck = FleetFixture.add_truck(w, &"lp1109", &"solapur")
	var d: Driver = FleetFixture.add_driver(w, t, 6)
	assert_true(w.execute(BusinessCommands.SetHomeDepot.new(d.id, &"solapur_midc")).ok)
	assert_eq(DepotRules.based_here(w, &"solapur_midc"), 1)
	FleetFixture.start(w, t, d, FleetFixture.contract(w, &"solapur", &"pune", 5000))
	_days(w, 5)
	assert_true(w.business.trips.is_empty())
	assert_eq(t.location, &"solapur", "the truck comes home")
	var by: Dictionary = _by(w, &"solapur_midc")
	assert_gt(int(by.get(&"fuel", 0)), 0, "trip costs carry the home depot dimension")


func test_depot_loan_and_closing_sale() -> void:
	var w: SimWorld = FleetFixture.company()
	w.execute(BusinessCommands.AcquireDepot.new(&"bhiwandi", true))
	var book: int = int(w.business.depots.get_depot(&"bhiwandi")["book"])
	var limit: int = BusinessViews.loan_limit(w, &"depot", &"bhiwandi")
	var step: int = BusinessLoans.step_paise(&"depot")
	assert_eq(limit, int(float(book) * 0.7 / 100.0) * 100 / step * step, "70 % of book value, in whole loan steps")
	var r: SimResult = w.execute(BusinessCommands.TakeLoan.new(&"depot", limit, 36, &"bhiwandi"))
	assert_true(r.ok, str(r.error_key))
	assert_eq(BusinessViews.loan_limit(w, &"depot", &"bhiwandi"), 0, "one loan per depot")
	_days(w, SimClock.DAYS_PER_MONTH + 1)
	var cash: int = w.ledger.balance(&"cash")
	var l: TruckLoan = DepotRules.loan_for_depot(w, &"bhiwandi")
	var owed: int = l.payoff_paise()
	assert_true(w.execute(BusinessCommands.CloseDepot.new(&"bhiwandi")).ok)
	var proceeds: int = int(roundf(float(book) * DepotRules.SALE_SHARE / 100.0)) * 100
	assert_eq(w.ledger.balance(&"cash") - cash, proceeds - owed)
	assert_eq(w.ledger.balance(&"depot_property"), 0)
	assert_null(DepotRules.loan_for_depot(w, &"bhiwandi"))
	assert_gt(int((w.ledger.day_pl(0, w.clock.day())["by_account"] as Dictionary).get(&"asset_disposal", 0)), 0, "the 10 % haircut is a loss")
	assert_eq(w.ledger.reconcile(), [] as Array[StringName])


func test_depot_views() -> void:
	var w: SimWorld = FleetFixture.company()
	w.execute(BusinessCommands.AcquireDepot.new(&"solapur_midc", false))
	var rows: Array[Dictionary] = BusinessViews.depot_rows(w)
	assert_eq(rows.size(), BusinessData.shared().depot_ids().size())
	var mine: int = 0
	for r: Dictionary in rows:
		if bool(r["mine"]):
			mine += 1
			assert_eq(StringName(r["state_key"]), &"BIZ_DEPOT_LEASED")
	assert_eq(mine, 1)
	var det: Dictionary = BusinessViews.depot_detail(w, &"solapur_midc")
	assert_eq((det["modules"] as Array).size(), BusinessData.shared().module_ids().size())
	# The table's fast paths (ledger day index, one driver walk) match the
	# full P&L and DepotRules.based_here.
	_days(w, 3)
	for r: Dictionary in BusinessViews.depot_rows(w):
		var pl: Dictionary = BusinessViews.pl_days(w, 30, &"depot", StringName(r["id"])) if bool(r["mine"]) else {"profit": 0}
		assert_eq(int(r["profit_30"]), int(pl["profit"]), "depot %s profit" % r["id"])
		assert_eq(int(r["based"]), DepotRules.based_here(w, StringName(r["id"])), "depot %s based drivers" % r["id"])
		if bool(r["mine"]):
			assert_lt(int(r["profit_30"]), 0, "running costs posted")


func _company_offers(w: SimWorld, place: StringName) -> Array[Contract]:
	var out: Array[Contract] = []
	for c: Contract in w.contracts.offers(place):
		if c.has_tag(&"company"):
			out.append(c)
	return out


func test_dispatch_office_brings_company_contracts() -> void:
	var w: SimWorld = FleetFixture.company()
	var r: Dictionary = DepotRules.rules()
	w.contracts.refresh_board(w, &"solapur")
	assert_eq(_company_offers(w, &"solapur").size(), 0, "no depot, no company contracts")
	assert_true(w.execute(BusinessCommands.AcquireDepot.new(&"solapur_midc", false)).ok)
	w.contracts.boards.erase(&"solapur")
	w.contracts.refresh_board(w, &"solapur")
	var base: int = int(r["company_contracts_base"])
	assert_eq(_company_offers(w, &"solapur").size(), base, "a depot canvasses a few loads")
	assert_true(w.execute(BusinessCommands.BuildDepotModule.new(&"solapur_midc", &"dispatch")).ok)
	w.contracts.boards.erase(&"solapur")
	w.contracts.refresh_board(w, &"solapur")
	var offers: Array[Contract] = _company_offers(w, &"solapur")
	assert_eq(offers.size(), base + int(r["company_contracts_per_dispatch_level"]), "more per dispatch-office level")
	var reach: int = int(r["company_contract_reach_km"])
	for c: Contract in offers:
		assert_true(c.origin_place == &"solapur" or ContractRoutes.econ_km(&"solapur", c.origin_place) <= reach,
			"from shippers within the office's reach")
	# Company contracts do not crowd out the public board.
	var public: int = w.contracts.offers(&"solapur").size() - offers.size()
	assert_true(public >= ContractGenerator.board_size(w.profile) / 2, "public offers stay on the board")
	_clean_check(w)


func _clean_check(w: SimWorld) -> void:
	assert_eq(w.ledger.trial_balance_difference(), 0)
