extends GutTest
## Live-driving bridge (Stage 4: real cargo, fuel, tolls, weighbridges,
## rest): CareerDrive decides when the open world sends Sim commands. A real
## TruckBody is used (its powertrain and wheel rig exist once in the tree);
## no streamed world is needed.

const SEED: int = 4242
var body: TruckBody
var drive: CareerDrive


func before_each() -> void:
	SimHost.paused = true
	SimHost.new_career(SEED)
	var ft: FleetTruck = SimHost.world.fleet.active()
	body = TruckBody.new(ft.build_spec(TruckCatalog.shared()))
	add_child_autofree(body)
	drive = CareerDrive.new(ft.id)


func after_all() -> void:
	SimHost.paused = false


func _accept_first() -> Contract:
	var w: SimWorld = SimHost.world
	var place: StringName = w.fleet.active().location
	SimHost.execute(ContractCommands.OpenJobBoard.new(place))
	for vm: Dictionary in ContractViews.board(w, place):
		if bool(vm["eligible"]):
			var id: StringName = StringName(vm["id"])
			assert_true(SimHost.execute(ContractCommands.AcceptContract.new(id)).ok, "accepted")
			return w.contracts.get_active(id)
	return null


func test_body_gets_career_diesel_and_an_empty_deck() -> void:
	var ft: FleetTruck = SimHost.world.fleet.active()
	ft.fuel_l = 55.5
	drive.apply_to_body(SimHost.world, body)
	assert_almost_eq(body.powertrain.fuel_l, 55.5, 0.01, "gauge shows the career's diesel")
	assert_null(body.cargo, "no contract, empty deck")


func test_pickup_loads_real_cargo_and_delivery_pays() -> void:
	var w: SimWorld = SimHost.world
	var c: Contract = _accept_first()
	assert_not_null(c, "a contract")
	var t: Array = drive.arrive(w, c.origin_place, body, &"marathwada")
	assert_eq(c.state, Contract.IN_TRANSIT, "picked up on arrival")
	assert_not_null(body.cargo, "cargo on the deck")
	assert_almost_eq(body.cargo.mass_kg, float(c.loaded_kg), 0.5, "deck mass is the contract's load")
	assert_almost_eq(body.spec.payload_kg, float(c.loaded_kg), 0.5, "body payload follows")
	assert_eq(StringName(t[0][0]), &"HUD_CARGO_LOADED", "loaded toast")
	# Drops first (if any), then the consignee.
	for d: StringName in c.drops:
		drive.arrive(w, d, body, &"marathwada")
	var cash0: int = w.ledger.balance(&"cash")
	var t2: Array = drive.arrive(w, c.dest_place, body, &"marathwada")
	assert_null(w.contracts.get_active(c.id), "delivered")
	assert_gt(w.ledger.balance(&"cash"), cash0, "paid")
	assert_null(body.cargo, "deck empty after delivery")
	assert_eq(StringName(t2[t2.size() - 1][0]), &"JOB_TOAST_DELIVERED", "delivery toast")


func test_arrival_elsewhere_does_nothing() -> void:
	var c: Contract = _accept_first()
	var other: StringName = c.dest_place if c.dest_place != c.origin_place else &"latur"
	assert_eq(drive.arrive(SimHost.world, other, body, &"marathwada").size(), 0, "no step at a non-pickup town")
	assert_eq(c.state, Contract.ACCEPTED, "still waiting for pickup")


func test_toll_charged_once_per_pass() -> void:
	var w: SimWorld = SimHost.world
	var net: RoadNetwork = RoadNetwork.shared()
	var plazas: Array[RoadPoi] = net.pois_of_kind(RoadPoi.KIND_TOLL)
	assert_gt(plazas.size(), 0, "the world has toll plazas")
	var p: RoadPoi = plazas[0]
	var cash0: int = w.ledger.balance(&"cash")
	var t: Array = drive.roadside(w, net, p.pos, 15.0, body, &"marathwada")
	var paid: int = cash0 - w.ledger.balance(&"cash")
	assert_gt(paid, 0, "FASTag debited at the plaza")
	assert_eq(StringName(t[0][0]), &"HUD_TOLL_PAID", "toll toast")
	drive.roadside(w, net, p.pos + Vector2(5, 0), 15.0, body, &"marathwada")
	assert_eq(cash0 - w.ledger.balance(&"cash"), paid, "not charged twice on the same pass")
	drive.roadside(w, net, p.pos + Vector2(5000, 5000), 15.0, body, &"marathwada")
	drive.roadside(w, net, p.pos, 15.0, body, &"marathwada")
	assert_eq(cash0 - w.ledger.balance(&"cash"), paid * 2, "a later pass pays again")


func test_tolls_count_toward_the_loaded_contract() -> void:
	var w: SimWorld = SimHost.world
	var c: Contract = _accept_first()
	drive.arrive(w, c.origin_place, body, &"marathwada")
	var p: RoadPoi = RoadNetwork.shared().pois_of_kind(RoadPoi.KIND_TOLL)[0]
	drive.roadside(w, RoadNetwork.shared(), p.pos, 15.0, body, &"marathwada")
	assert_gt(int(drive.tolls_by_contract.get(c.id, 0)), 0, "plaza charge recorded for the report")


func test_fuel_station_fills_the_tank_when_stopped() -> void:
	var w: SimWorld = SimHost.world
	var net: RoadNetwork = RoadNetwork.shared()
	var pumps: Array[RoadPoi] = net.pois_of_kind(RoadPoi.KIND_FUEL)
	assert_gt(pumps.size(), 0, "the world has fuel stations")
	var ft: FleetTruck = w.fleet.active()
	ft.fuel_l = 40.0
	drive.apply_to_body(w, body)
	assert_eq(drive.roadside(w, net, pumps[0].pos, 10.0, body, &"marathwada").size(), 0, "no fill while rolling past")
	var cash0: int = w.ledger.balance(&"cash")
	var t: Array = drive.roadside(w, net, pumps[0].pos, 0.2, body, &"marathwada")
	# The rolling pass did not mark the pump handled, so stopping fills.
	assert_eq(StringName(t[0][0]), &"HUD_FUEL_BOUGHT", "fuel toast")
	assert_almost_eq(ft.fuel_l, ft.tank_l(TruckCatalog.shared()), 0.05, "tank full")
	assert_almost_eq(body.powertrain.fuel_l, ft.fuel_l, 0.05, "gauge follows")
	assert_lt(w.ledger.balance(&"cash"), cash0, "diesel paid")


func test_weighbridge_only_weighs_a_loaded_truck() -> void:
	var w: SimWorld = SimHost.world
	var net: RoadNetwork = RoadNetwork.shared()
	var wbs: Array[RoadPoi] = net.pois_of_kind(&"weighbridge")
	if wbs.is_empty():
		pending("no weighbridge sites in this world build")
		return
	assert_eq(drive.roadside(w, net, wbs[0].pos, 5.0, body, &"marathwada").size(), 0, "empty truck waved through")
	var c: Contract = _accept_first()
	drive.arrive(w, c.origin_place, body, &"marathwada")
	drive.roadside(w, net, wbs[0].pos + Vector2(9000, 9000), 5.0, body, &"marathwada")
	var t: Array = drive.roadside(w, net, wbs[0].pos, 5.0, body, &"marathwada")
	assert_eq(t.size(), 1, "loaded truck weighed")
	assert_true(StringName(t[0][0]) in [&"HUD_WEIGH_OK", &"HUD_WEIGH_FINED"], "weighbridge toast")


func test_use_report_and_rest() -> void:
	var w: SimWorld = SimHost.world
	drive.accumulate(30.0, 10.0)
	drive.accumulate(30.0, 0.0)
	var use: Dictionary = drive.take_use(body)
	assert_eq(int(use["drive_s"]), 30 * SimHost.TIME_SCALE, "only moving time counts, in game seconds")
	assert_eq(int(drive.take_use(body)["drive_s"]), 0, "consumed")
	w.profile.fatigue = 60.0
	assert_eq(StringName(drive.rest(w, RoadNetwork.shared(), Vector2(1e7, 1e7), 10.0, &"marathwada")[0][0]), &"HUD_REST_STOP_FIRST",
		"must stop to rest")
	var t0: int = w.clock.game_seconds
	var t: Array = drive.rest(w, RoadNetwork.shared(), Vector2(1e7, 1e7), 0.0, &"marathwada")
	assert_eq(StringName(t[0][0]), &"HUD_RESTED", "rested")
	assert_lt(w.profile.fatigue, 60.0, "fatigue recovered")
	assert_gt(w.clock.game_seconds, t0, "a cab sleep passes time")
