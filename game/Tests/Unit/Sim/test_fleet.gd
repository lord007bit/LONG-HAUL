extends GutTest
## Stage 3 fleet: starter career, truck finance (EMI, daily accrual, missed
## EMIs, repossession), dealer (new, used, trade-in), workshop (inspection,
## misdiagnosis, repair, full service), upgrades that change real parameters,
## customisation, wear write-back, save v3 + migration, determinism.
## Every test also checks the ledger invariants.

const SEED: int = 20261129


func _world(seed_value: int = SEED) -> SimWorld:
	var w: SimWorld = SimWorld.new(seed_value, 6 * SimClock.SECONDS_PER_HOUR)
	var r: SimResult = w.execute(FleetCommands.SetupStarterCareer.new())
	assert_true(r.ok, "starter career: %s" % r.error_key)
	return w


func _cat() -> TruckCatalog:
	return TruckCatalog.shared()


func _invariants(w: SimWorld, label: String = "") -> void:
	assert_eq(w.ledger.trial_balance_difference(), 0, "%s trial balance" % label)
	assert_eq(w.ledger.reconcile().size(), 0, "%s reconcile" % label)
	assert_eq(w.ledger.balance(&"vehicles"), w.fleet.total_book_value(), "%s vehicles == Σ book value" % label)
	assert_eq(w.ledger.balance(&"loans"), w.fleet.total_outstanding(), "%s loans == Σ outstanding" % label)


func _days(w: SimWorld, n: int) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	for i: int in n:
		out.append_array(w.tick(SimClock.SECONDS_PER_DAY))
	return out


func _types(events: Array[SimEvent]) -> Array[StringName]:
	var t: Array[StringName] = []
	for e: SimEvent in events:
		t.append(e.type)
	return t


func _capital(w: SimWorld, rupees: int) -> void:
	assert_true(w.execute(LedgerCommands.InjectCapital.new(Money.rupees(rupees))).ok)


# --- starter + pricing ----------------------------------------------------------

func test_starter_career_matches_finance_data() -> void:
	var w: SimWorld = _world()
	var s: Dictionary = _cat().finance()["starter"]
	assert_eq(w.ledger.balance(&"cash"), Money.rupees(int(s["cash_inr"])), "starter cash in hand")
	assert_eq(w.fleet.trucks.size(), 1)
	var t: FleetTruck = w.fleet.active()
	assert_not_null(t)
	assert_eq(t.model, &"lp1109")
	assert_eq(t.model_year, 2010)
	assert_almost_eq(t.condition.odometer_km, 720000.0, 0.1)
	assert_almost_eq(t.condition.get_c(&"engine"), 0.62, 0.001)
	assert_true(t.plate.begins_with("MH 25 "), "Dharashiv RTO plate: %s" % t.plate)
	var l: TruckLoan = w.fleet.loan_for(t.id)
	assert_not_null(l)
	assert_eq(l.principal_paise, Money.rupees(250000))
	assert_eq(l.apr_bp, 1400)
	assert_eq(l.tenure_months, 15)
	assert_eq(l.emi_paise, 1826431, "annuity EMI (independent reference)")
	assert_almost_eq(float(l.emi_paise) * 12.0 / 365.0 / 100.0, 600.0, 15.0, "business-economy: Ch1 EMI ≈ ₹600/day")
	assert_eq(w.fleet.dealer_listings(&"dharashiv").size(), 5)
	_invariants(w, "starter")


func test_market_value_reproduces_starter_price() -> void:
	var cat: TruckCatalog = _cat()
	var value: int = FleetPricing.market_value(cat, &"lp1109", 2010, 720000.0, 0.62, 2026)
	var list: int = FleetPricing.dealer_price_used(cat, value)
	assert_almost_eq(float(list) / 100.0, 380000.0, 380000.0 * 0.03, "dealer list price of the starter (±3 %%): %d" % (list / 100))
	assert_lt(FleetPricing.trade_in_price(cat, value), value, "trade-in below market")
	assert_gt(FleetPricing.market_value(cat, &"lp1109", 2020, 200000.0, 0.9, 2026), value, "newer, fewer km, better → worth more")
	assert_eq(FleetPricing.year_at_day(0), 2026)
	assert_eq(FleetPricing.year_at_day(3 * SimClock.DAYS_PER_MONTH), 2027, "Oct → Jan crosses the year")


# --- loans ---------------------------------------------------------------------

func test_loan_amortises_over_tenure_with_daily_accrual() -> void:
	var w: SimWorld = _world()
	_capital(w, 400000)
	var t: FleetTruck = w.fleet.active()
	var l: TruckLoan = w.fleet.loan_for(t.id)
	var emi: int = l.emi_paise
	var closed_day: int = -1
	var paid: int = 0
	for d: int in 600:
		for e: SimEvent in w.tick(SimClock.SECONDS_PER_DAY):
			if e.type == &"emi_paid":
				paid += int(e.payload["amount"])
			if e.type == &"loan_closed":
				closed_day = w.clock.day()
			assert_ne(e.type, &"emi_missed", "funded career never misses")
		if closed_day >= 0:
			break
	var tenure_days: float = 15.0 * 365.0 / 12.0
	assert_gt(closed_day, 0, "loan closed")
	assert_almost_eq(float(closed_day), tenure_days, float(SimClock.DAYS_PER_MONTH) * 1.5, "closes at the tenure")
	assert_almost_eq(float(paid), float(emi) * 15.0, float(emi) * 15.0 * 0.01, "total paid ≈ 15 × EMI (daily vs monthly compounding, ±1 %%)")
	assert_eq(t.loan_id, &"")
	assert_eq(w.ledger.balance(&"loans"), 0)
	_invariants(w, "after payoff")


## Spends all cash and the whole cash-credit limit, so instalments miss.
func _drain(w: SimWorld) -> void:
	assert_true(w.execute(LedgerCommands.RecordExpense.new(&"food_rest", w.ledger.balance(&"cash"), &"test_drain")).ok)
	# An unavoidable cost on the road (as a roadside repair would post).
	assert_true(w.ledger.post(&"maintenance", &"cash", w.credit.limit_paise, &"test_drain", w.clock.game_seconds).ok)
	w.credit.settle(w)
	assert_eq(w.ledger.balance(&"cash"), 0, "cash never stays below zero")
	assert_eq(CreditLine.drawn(w), w.credit.limit_paise, "the shortfall is drawn on the credit line")


func _truck_misses(events: Array[SimEvent]) -> int:
	var n: int = 0
	for e: SimEvent in events:
		if e.type == &"emi_missed" and String(e.payload.get("kind", "truck")) == "truck":
			n += 1
	return n


## business-economy §11: missed EMIs are penalised, but the original truck is
## never repossessed without the owner's consent; the bank holds and waits.
func test_missed_emis_penalise_but_never_take_the_original_truck() -> void:
	var w: SimWorld = _world()
	var t: StringName = w.fleet.active_truck
	assert_eq(w.fleet.original_truck, t, "the starter is the original truck")
	_drain(w)
	var events: Array[SimEvent] = _days(w, SimClock.DAYS_PER_MONTH * 3 + 1)
	var types: Array[StringName] = _types(events)
	assert_eq(_truck_misses(events), 3, "three missed EMIs")
	assert_eq(types.count(&"truck_repossessed"), 0, "the original truck is not taken")
	assert_eq(types.count(&"repossession_held"), 1, "the bank holds and asks for a decision")
	assert_true(w.fleet.trucks.has(t))
	assert_true(w.fleet.repossession_held(w.fleet.loan_for(t)))
	assert_gt(w.ledger.balance(&"fines"), 0, "missed-EMI penalties posted")
	_invariants(w, "after the hold")
	# Handing it over is an explicit command (the garage confirms it first).
	var r: SimResult = w.execute(FleetCommands.SurrenderTruck.new(t))
	assert_true(r.ok, str(r.error_key))
	assert_eq(w.fleet.trucks.size(), 0)
	assert_eq(w.fleet.active_truck, &"")
	_invariants(w, "after surrender")


# --- dealer --------------------------------------------------------------------

func test_buy_new_validates_finance_and_tags_truck_dimension() -> void:
	var w: SimWorld = _world()
	_capital(w, 3000000)
	var price: int = FleetPricing.new_price_paise(_cat(), &"pro_2819")
	var r1: SimResult = w.execute(FleetCommands.BuyNewTruck.new(&"dharashiv", &"pro_2819", &"", &"", price / 20, 36))
	assert_false(r1.ok)
	assert_eq(r1.error_key, &"ERR_FLEET_DOWN_PAYMENT")
	assert_eq(w.execute(FleetCommands.BuyNewTruck.new(&"dharashiv", &"pro_2819", &"", &"", price / 5, 7)).error_key, &"ERR_FLEET_BAD_TENURE")
	assert_eq(w.execute(FleetCommands.BuyNewTruck.new(&"dharashiv", &"lp1109")).error_key, &"ERR_FLEET_NOT_SOLD_NEW", "LP1109 is used-only")
	assert_eq(w.execute(FleetCommands.BuyNewTruck.new(&"dharashiv", &"pro_2819", &"tipper_rock")).error_key, &"ERR_FLEET_BODY_NOT_OFFERED")
	var r2: SimResult = w.execute(FleetCommands.BuyNewTruck.new(&"dharashiv", &"pro_2819", &"container", &"ganga_blue", price / 5, 36))
	assert_true(r2.ok, str(r2.error_key))
	assert_eq(w.fleet.trucks.size(), 2)
	var t: FleetTruck = w.fleet.truck(w.fleet.truck_ids()[1])
	assert_eq(t.body_id, &"container")
	assert_eq(t.paint, &"ganga_blue")
	assert_eq(t.model_year, 2026)
	var l: TruckLoan = w.fleet.loan_for(t.id)
	assert_eq(l.apr_bp, 1050, "new-vehicle APR")
	var tagged: int = 0
	for p: LedgerPosting in w.ledger.postings():
		if p.dims.get(&"truck", &"") == t.id:
			tagged += 1
	assert_eq(tagged, 3, "purchase, loan drawdown and processing fee carry the truck dimension")
	_invariants(w, "after new purchase")


func test_buy_used_listing_and_trade_in() -> void:
	var w: SimWorld = _world()
	_capital(w, 2000000)
	var items: Array = w.fleet.dealer_listings(&"dharashiv")
	var item: Dictionary = items[0]
	var cash0: int = w.ledger.balance(&"cash")
	var r: SimResult = w.execute(FleetCommands.BuyUsedTruck.new(&"dharashiv", int(item["listing"])))
	assert_true(r.ok, str(r.error_key))
	assert_eq(w.ledger.balance(&"cash"), cash0 - int(item["price"]), "cash purchase at list price")
	assert_eq(w.fleet.dealer_listings(&"dharashiv").size(), 4, "listing sold")
	assert_eq(w.execute(FleetCommands.BuyUsedTruck.new(&"dharashiv", int(item["listing"]))).error_key, &"ERR_FLEET_LISTING_GONE")
	var bought: FleetTruck = w.fleet.truck(w.fleet.truck_ids()[1])
	assert_eq(String(bought.model), String(item["model"]))
	assert_almost_eq(bought.condition.odometer_km, float(item["odometer_km"]), 1.0)
	# Selling the starter (with its loan) at trade-in.
	var starter: StringName = w.fleet.truck_ids()[0]
	var payoff: int = w.fleet.loan_for(starter).payoff_paise()
	var cash1: int = w.ledger.balance(&"cash")
	var r2: SimResult = w.execute(FleetCommands.SellTruck.new(starter))
	assert_true(r2.ok, str(r2.error_key))
	var proceeds: int = int(r2.events[0].payload["proceeds"])
	assert_eq(w.ledger.balance(&"cash"), cash1 + proceeds - payoff, "cash = proceeds − loan payoff")
	assert_eq(w.fleet.active_truck, bought.id, "active truck moves to the remaining truck")
	assert_eq(w.execute(FleetCommands.SellTruck.new(bought.id)).error_key, &"ERR_FLEET_LAST_TRUCK")
	_invariants(w, "after trade-in")


func test_listings_refresh_weekly_and_are_seeded() -> void:
	var a: SimWorld = _world()
	var b: SimWorld = _world()
	assert_eq(JSON.stringify(a.fleet.dealer_listings(&"dharashiv")), JSON.stringify(b.fleet.dealer_listings(&"dharashiv")), "same seed, same stock")
	var before: String = JSON.stringify(a.fleet.dealer_listings(&"dharashiv"))
	_days(a, int(_cat().finance()["listing_refresh_days"]))
	assert_ne(JSON.stringify(a.fleet.dealer_listings(&"dharashiv")), before, "new stock after a week")
	var year: int = FleetPricing.year_at_day(a.clock.day())
	for item: Dictionary in a.fleet.dealer_listings(&"dharashiv"):
		var d: Dictionary = _cat().truck_data(StringName(item["model"]))
		assert_gte(int(item["year"]), int(d["year_intro"]), "no truck older than its model")
		assert_lte(int(item["year"]), year - 1)
		assert_gt(int(item["price"]), int(item["value"]), "dealer margin")


# --- workshop ------------------------------------------------------------------

func test_inspection_noise_and_misdiagnosis_scale_with_tier() -> void:
	var phantoms: Dictionary = {1: 0, 3: 0}
	var err: Dictionary = {1: 0.0, 3: 0.0}
	var n: int = 120
	for tier: int in [1, 3]:
		var w: SimWorld = _world(SEED + tier)
		var t: FleetTruck = w.fleet.active()
		for i: int in n:
			assert_true(w.execute(FleetCommands.InspectTruck.new(t.id, tier)).ok)
			if String(t.last_inspection["phantom"]) != "":
				phantoms[tier] += 1
			else:
				for c: StringName in VehicleCondition.COMPONENTS:
					err[tier] += absf(float(t.last_inspection["reported"][String(c)]) - t.condition.get_c(c))
	var rate1: float = float(phantoms[1]) / float(n)
	var rate3: float = float(phantoms[3]) / float(n)
	assert_almost_eq(rate1, 0.25, 0.10, "mistri misdiagnosis ≈ 25 %%")
	assert_lt(rate3, 0.07, "authorised workshop misdiagnosis ≈ 2 %%")
	assert_gt(err[1] / maxf(float(n - phantoms[1]), 1.0), 2.0 * err[3] / maxf(float(n - phantoms[3]), 1.0), "low tiers report noisier conditions")


func test_repair_requires_inspection_and_restores_component() -> void:
	var w: SimWorld = _world()
	_capital(w, 500000)
	var t: FleetTruck = w.fleet.active()
	assert_eq(w.execute(FleetCommands.RepairComponent.new(t.id, &"clutch", 3)).error_key, &"ERR_WORKSHOP_INSPECT_FIRST")
	assert_true(w.execute(FleetCommands.InspectTruck.new(t.id, 3)).ok)
	var before: float = t.condition.get_c(&"clutch")
	var maint0: int = w.ledger.balance(&"maintenance")
	var r: SimResult = w.execute(FleetCommands.RepairComponent.new(t.id, &"clutch", 3, true))
	assert_true(r.ok, str(r.error_key))
	assert_gt(t.condition.get_c(&"clutch"), before + 0.15, "replacement restores the clutch")
	assert_eq(w.ledger.balance(&"maintenance") - maint0, int(r.events[0].payload["cost"]))
	var q1: int = FleetPricing.component_quote(_cat(), &"lp1109", &"engine", 1, 0.5, false)
	var q3: int = FleetPricing.component_quote(_cat(), &"lp1109", &"engine", 3, 0.5, false)
	assert_lt(q1, q3, "mistri is cheaper than the authorised workshop")
	assert_lt(FleetPricing.component_quote(_cat(), &"lp1109", &"engine", 2, 0.5, false),
		FleetPricing.component_quote(_cat(), &"lp1109", &"engine", 2, 0.5, true), "repair is cheaper than replace")
	_invariants(w, "after repair")


func test_full_service_resets_intervals() -> void:
	var w: SimWorld = _world()
	var t: FleetTruck = w.fleet.active()
	t.condition.km_since_service[&"engine"] = 25000.0
	var r: SimResult = w.execute(FleetCommands.FullService.new(t.id, 2))
	assert_true(r.ok, str(r.error_key))
	assert_eq(float(t.condition.km_since_service[&"engine"]), 0.0)
	assert_gt(t.condition.get_c(&"engine"), 0.62)
	# Stage 4: the price goes through Maintenance Planning and the khalasi
	# (default background) mentor discount; the base quote is the Stage 3 figure.
	assert_eq(int(r.events[0].payload["cost"]), FleetCommands.full_service_cost(w, _cat(), 2))
	assert_lt(FleetCommands.full_service_cost(w, _cat(), 2), FleetPricing.full_service_quote(_cat(), 2), "mentor discount")
	_invariants(w, "after service")


# --- upgrades + customisation ---------------------------------------------------

func test_upgrades_change_real_parameters() -> void:
	var w: SimWorld = _world()
	_capital(w, 1500000)
	var t: FleetTruck = w.fleet.active()
	var base: TruckSpec = t.build_spec(_cat())
	assert_false(base.has_abs, "a 2010 truck predates ABS (abs_from_year 2016)")
	var book0: int = t.book_value_paise
	for u: StringName in [&"ecu_remap", &"gearbox_6speed", &"abs_retrofit", &"speed_limiter", &"hd_brake_liners", &"cooling_upgrade", &"radial_tyres"]:
		var r: SimResult = w.execute(FleetCommands.InstallUpgrade.new(t.id, u))
		assert_true(r.ok, "%s: %s" % [u, r.error_key])
	var s: TruckSpec = t.build_spec(_cat())
	assert_almost_eq(s.engine.full_load_torque(1600.0), base.engine.full_load_torque(1600.0) * 1.1, 1.0, "ECU remap +10 %% torque")
	assert_eq(s.gearbox.gear_count(), base.gearbox.gear_count() + 1, "6-speed adds overdrive")
	assert_almost_eq(s.gearbox.forward_ratios[s.gearbox.gear_count() - 1], 0.8, 0.0001)
	assert_true(s.has_abs, "ABS retrofit")
	assert_eq(int(s.get_meta(&"limiter_kmh")), 80)
	assert_almost_eq(float(s.get_meta(&"fade_start_add")), 60.0, 0.01)
	assert_eq(s.tyre.tyre_type, &"radial_highway")
	assert_lt(s.tyre.rolling_resistance, base.tyre.rolling_resistance, "radials roll easier")
	assert_gt(s.kerb_mass_kg, base.kerb_mass_kg, "upgrade mass is carried")
	assert_almost_eq(t.condition.cooling_mul, 1.3, 0.001)
	assert_almost_eq(float(t.condition.wear_mul[&"engine"]), 1.15, 0.001, "remap wears the engine faster")
	assert_gt(t.book_value_paise, book0, "upgrades are capitalised")
	assert_eq(w.execute(FleetCommands.InstallUpgrade.new(t.id, &"ecu_remap")).error_key, &"ERR_UPGRADE_ALREADY_FITTED")
	assert_eq(w.execute(FleetCommands.InstallUpgrade.new(t.id, &"retarder")).error_key, &"ERR_UPGRADE_INCOMPATIBLE", "retarder needs ≥ 18.5 t GVW")
	assert_true(w.execute(FleetCommands.InstallUpgrade.new(t.id, &"final_drive_torque")).ok)
	assert_eq(w.execute(FleetCommands.InstallUpgrade.new(t.id, &"final_drive_economy")).error_key, &"ERR_UPGRADE_CONFLICT")
	var eng0: float = t.condition.get_c(&"engine")
	assert_true(w.execute(FleetCommands.InstallUpgrade.new(t.id, &"engine_overhaul")).ok)
	assert_gt(t.condition.get_c(&"engine"), eng0, "overhaul restores the engine")
	assert_false(t.upgrades.has(&"engine_overhaul"), "overhaul is a one-shot job, not a fitted part")
	_invariants(w, "after upgrades")


func test_customisation_and_body_builder() -> void:
	var w: SimWorld = _world()
	_capital(w, 300000)
	var t: FleetTruck = w.fleet.active()
	var c0: int = w.ledger.balance(&"customisation")
	assert_true(w.execute(FleetCommands.Customise.new(t.id, &"paint", &"highway_green")).ok)
	assert_eq(t.paint, &"highway_green")
	assert_eq(t.paint_hex(_cat()), "1f6b45")
	assert_eq(w.execute(FleetCommands.Customise.new(t.id, &"paint", &"highway_green")).error_key, &"ERR_CUSTOMISE_ALREADY")
	assert_true(w.execute(FleetCommands.Customise.new(t.id, &"decal", &"horn_ok_please")).ok)
	assert_true(w.execute(FleetCommands.Customise.new(t.id, &"accessory", &"air_horn")).ok)
	assert_eq(w.execute(FleetCommands.Customise.new(t.id, &"accessory", &"air_horn")).error_key, &"ERR_CUSTOMISE_ALREADY")
	assert_eq(w.execute(FleetCommands.Customise.new(t.id, &"paint", &"neon_pink")).error_key, &"ERR_CUSTOMISE_UNKNOWN")
	var expect: int = FleetPricing.paint_cost(_cat(), &"lp1109") + Money.rupees(1500) + Money.rupees(6500)
	assert_eq(w.ledger.balance(&"customisation") - c0, expect)
	var kerb0: float = t.build_spec(_cat()).kerb_mass_kg
	assert_true(w.execute(FleetCommands.ChangeBody.new(t.id, &"container")).ok)
	assert_eq(t.body_id, &"container")
	assert_gt(t.build_spec(_cat()).kerb_mass_kg, kerb0, "container body is heavier than the open high-side")
	assert_eq(w.execute(FleetCommands.ChangeBody.new(t.id, &"tipper_rock")).error_key, &"ERR_FLEET_BODY_NOT_OFFERED")
	_invariants(w, "after customisation")


# --- driving write-back, save, determinism ----------------------------------------

func test_record_truck_use_only_accepts_wear() -> void:
	var w: SimWorld = _world()
	var t: FleetTruck = w.fleet.active()
	var c: VehicleCondition = VehicleCondition.deserialize(t.condition.serialize())
	c.odometer_km += 42.0
	c.condition[&"tyres"] = c.get_c(&"tyres") - 0.01
	var r: SimResult = w.execute(FleetCommands.RecordTruckUse.new(t.id, c.serialize()))
	assert_true(r.ok, str(r.error_key))
	assert_almost_eq(float(r.events[0].payload["km"]), 42.0, 0.01)
	assert_almost_eq(t.condition.odometer_km, 720042.0, 0.01)
	var better: VehicleCondition = VehicleCondition.deserialize(t.condition.serialize())
	better.condition[&"engine"] = 1.0
	assert_eq(w.execute(FleetCommands.RecordTruckUse.new(t.id, better.serialize())).error_key, &"ERR_FLEET_USE_INVALID", "no free repairs")
	var back: VehicleCondition = VehicleCondition.deserialize(t.condition.serialize())
	back.odometer_km -= 10.0
	assert_eq(w.execute(FleetCommands.RecordTruckUse.new(t.id, back.serialize())).error_key, &"ERR_FLEET_USE_INVALID", "no odometer rollback")


func test_save_roundtrip_and_v2_migration() -> void:
	var w: SimWorld = _world()
	_capital(w, 200000)
	var t: FleetTruck = w.fleet.active()
	assert_true(w.execute(FleetCommands.InstallUpgrade.new(t.id, &"ecu_remap")).ok)
	assert_true(w.execute(FleetCommands.InspectTruck.new(t.id, 2)).ok)
	_days(w, 10)
	var codec: SaveCodec = SaveCodec.new()
	var r: Dictionary = codec.decode(codec.encode(w.serialize()))
	assert_true(bool(r["ok"]))
	var w2: SimWorld = SimWorld.deserialize(r["payload"])
	assert_eq(w2.state_hash(), w.state_hash(), "fleet survives a save/load")
	_days(w, 20)
	_days(w2, 20)
	assert_eq(w2.state_hash(), w.state_hash(), "and continues identically")
	# A Stage 2 (v2) save: no fleet, no Stage 3 accounts.
	var old: Dictionary = SimWorld.new(3).serialize()
	old.erase("fleet")
	old["version"] = 2
	var accounts: Array = (old["ledger"] as Dictionary)["accounts"]
	for i: int in range(accounts.size() - 1, -1, -1):
		if [&"depreciation", &"customisation", &"asset_disposal"].has(StringName((accounts[i] as Dictionary)["id"])):
			accounts.remove_at(i)
	var r2: Dictionary = codec.decode(codec.encode(old))
	assert_true(bool(r2["ok"]), str(r2.get("error_key", "")))
	var m: SimWorld = SimWorld.deserialize(r2["payload"])
	assert_eq(m.fleet.trucks.size(), 0)
	assert_eq(m.ledger.account_ids().size(), Ledger.DEFAULT_ACCOUNTS.size(), "Stage 3 accounts added on load")
	assert_true(m.execute(FleetCommands.SetupStarterCareer.new()).ok, "a migrated career can take the starter truck")


## First path where two serialized states differ ("" = identical).
static func _first_diff(a: Variant, b: Variant, path: String = "") -> String:
	if typeof(a) != typeof(b):
		return "%s: %s vs %s" % [path, a, b]
	if a is Dictionary:
		var da: Dictionary = a
		var db: Dictionary = b
		var keys: Array = da.keys()
		for k: Variant in db.keys():
			if not keys.has(k):
				keys.append(k)
		keys.sort()
		for k: Variant in keys:
			var d: String = _first_diff(da.get(k), db.get(k), "%s/%s" % [path, k])
			if d != "":
				return d
		return ""
	if a is Array:
		var aa: Array = a
		var ab: Array = b
		if aa.size() != ab.size():
			return "%s: size %d vs %d" % [path, aa.size(), ab.size()]
		for i: int in aa.size():
			var d2: String = _first_diff(aa[i], ab[i], "%s[%d]" % [path, i])
			if d2 != "":
				return d2
		return ""
	return "" if a == b else "%s: %s vs %s" % [path, a, b]


func test_same_seed_same_commands_same_state() -> void:
	var hashes: Array[String] = []
	var states: Array[Dictionary] = []
	for i: int in 2:
		var w: SimWorld = _world()
		_capital(w, 2500000)
		var item: Dictionary = w.fleet.dealer_listings(&"dharashiv")[2]
		assert_true(w.execute(FleetCommands.BuyUsedTruck.new(&"dharashiv", int(item["listing"]), int(item["price"]) / 2, 24)).ok)
		assert_true(w.execute(FleetCommands.InspectTruck.new(w.fleet.active_truck, 1)).ok)
		assert_true(w.execute(FleetCommands.RepairComponent.new(w.fleet.active_truck, &"brakes", 1)).ok)
		_days(w, 40)
		_invariants(w, "run %d" % i)
		hashes.append(w.state_hash())
		states.append(w.serialize())
	assert_eq(hashes[0], hashes[1], "first difference: " + _first_diff(states[0], states[1]))


func test_sim_sort_orders_string_names_by_text() -> void:
	# Interned in reverse order on purpose: pointer order would differ from text order.
	var names: Array = [&"veh.zz_last", &"veh.000002", &"veh.000010", &"veh.000001"]
	SimSort.by_text(names)
	assert_eq(String(names[0]), "veh.000001")
	assert_eq(String(names[1]), "veh.000002")
	assert_eq(String(names[2]), "veh.000010")
	assert_true(String(names[3]).begins_with("veh.zz_"))


## A missed EMI can be paid at once (business-economy §11): arrears and the
## missed count clear, so the bank's three strikes start again and the truck
## is kept even after more missed months than the limit in total.
func test_pay_arrears_resets_the_strikes() -> void:
	var w: SimWorld = _world()
	var l: TruckLoan = w.fleet.loans.values()[0]
	assert_false(w.execute(FleetCommands.PayArrears.new(l.id)).ok, "nothing overdue yet")
	_drain(w)
	_days(w, SimClock.DAYS_PER_MONTH * 2 + 1)
	assert_eq(l.missed, 2)
	var owed: int = l.arrears_paise
	assert_gt(owed, 0)
	w.ledger.post(&"cash", &"freight_income", owed, &"test", w.clock.game_seconds, &"FIN_MEMO_STORY_REWARD")
	var out0: int = l.outstanding_paise
	var r: SimResult = w.execute(FleetCommands.PayArrears.new(l.id))
	assert_true(r.ok, str(r.error_key))
	assert_eq(l.missed, 0)
	assert_eq(l.arrears_paise, 0)
	assert_eq(l.outstanding_paise, out0 - owed)
	assert_eq(w.ledger.balance(&"cash"), 0)
	_days(w, SimClock.DAYS_PER_MONTH * 2)
	assert_eq(w.fleet.trucks.size(), 1, "two more misses: still under the limit")
	_invariants(w, "after paying arrears")
