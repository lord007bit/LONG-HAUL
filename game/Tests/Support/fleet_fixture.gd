class_name FleetFixture
extends RefCounted
## Builds company worlds for the Stage 5 tests and benchmarks: a registered
## company with N trucks, N drivers and N contracts on real road routes.

const PLACES: Array[StringName] = [&"dharashiv", &"solapur", &"pune", &"chakan", &"bhiwandi", &"nashik", &"latur",
	&"jalgaon", &"kolhapur", &"nagpur", &"hyderabad", &"beed"]


static func company(seed_value: int = 4242, cash_paise: int = 500_000_000) -> SimWorld:
	var w: SimWorld = SimWorld.new(seed_value, 6 * SimClock.SECONDS_PER_HOUR)
	w.execute(FleetCommands.SetupStarterCareer.new())
	w.profile.level = 10
	w.ledger.post(&"cash", &"owner_equity", cash_paise, &"test", w.clock.game_seconds, &"FIN_MEMO_STARTING_CAPITAL")
	var r: SimResult = w.execute(BusinessCommands.RegisterCompany.new())
	assert(r.ok)
	return w


## Adds a truck of `model` at `place` (book value = new price, no loan).
static func add_truck(w: SimWorld, model: StringName, place: StringName) -> FleetTruck:
	var cat: TruckCatalog = TruckCatalog.shared()
	var t: FleetTruck = FleetTruck.new()
	t.id = w.ids.allocate(&"veh")
	t.model = model
	t.plate = "MH 25 T %04d" % w.fleet.trucks.size()
	var bodies: Array = cat.truck_data(model).get("bodies", [])
	t.body_id = &"open_highside" if bodies.has("open_highside") else (StringName(bodies[0]) if not bodies.is_empty() else &"")
	t.purchase_price_paise = FleetPricing.new_price_paise(cat, model)
	t.book_value_paise = t.purchase_price_paise
	t.purchased_day = w.clock.day()
	t.location = place
	t.fuel_l = t.tank_l(cat)
	w.fleet.trucks[t.id] = t
	return t


## Adds a hired driver (deterministic stats) assigned to `truck`.
static func add_driver(w: SimWorld, truck: FleetTruck, level: int = 5) -> Driver:
	var d: Driver = Driver.new()
	d.id = w.ids.allocate(&"driver")
	d.name = "Driver %d" % w.business.drivers.size()
	d.level = level
	d.salary_month_paise = BusinessRules.salary_for_level(level)
	d.expectation_month_paise = d.salary_month_paise
	d.truck = truck.id
	d.place = truck.location
	d.hired_day = w.clock.day()
	w.business.add_driver(d)
	return d


## A plain bulk contract between two places (weight fits the truck).
static func contract(w: SimWorld, origin: StringName, dest: StringName, weight_kg: int, deadline_h: float = 72.0) -> Contract:
	var c: Contract = Contract.new()
	c.id = w.ids.allocate(&"contract")
	var cd: CareerData = CareerData.shared()
	var src: Array[StringName] = cd.industries_at(origin)
	var dst: Array[StringName] = cd.industries_at(dest)
	c.origin = src[0] if not src.is_empty() else &"dharashiv_sugar"
	c.dest = dst[0] if not dst.is_empty() else c.origin
	c.origin_place = origin
	c.dest_place = dest
	c.cargo = &"grain_bags"
	c.cargo_class = &"bulk"
	c.weight_kg = weight_kg
	c.econ_km = ContractRoutes.econ_km(origin, dest)
	c.deadline_h = deadline_h
	c.reward = maxi(c.econ_km, 50) * 6000
	c.state = Contract.OFFERED
	c.offered_at = w.clock.game_seconds
	c.expires_at = w.clock.game_seconds + 24 * 3600
	return c


## Starts a trip directly (bypassing the board) and returns it.
static func start(w: SimWorld, t: FleetTruck, d: Driver, c: Contract) -> FleetTrip:
	var e: Dictionary = FleetSim.estimate(w, t, d, c)
	assert(not e.is_empty())
	return FleetSim.start_trip(w, c, t, d, e["legs"], e)


## Gives the owner management capacity for `drivers` (Business attribute,
## Fleet Management 3 and depot dispatch offices), as a grown company has.
static func staff_office(w: SimWorld, drivers: int) -> void:
	w.profile.attributes[&"business"] = 10
	w.profile.skills[&"fleet_management"] = 3
	for id: StringName in BusinessData.shared().depot_ids():
		if BusinessRules.management_capacity(w) >= drivers:
			return
		if not DepotRules.region_allowed(w, id):
			continue
		w.execute(BusinessCommands.AcquireDepot.new(id, false))
		w.execute(BusinessCommands.BuildDepotModule.new(id, &"dispatch"))
		w.execute(BusinessCommands.BuildDepotModule.new(id, &"dispatch"))


## A company with n trucks + drivers, each on a trip between fixture places.
static func busy_company(n: int, seed_value: int = 4242) -> SimWorld:
	var w: SimWorld = company(seed_value)
	for i: int in n:
		var a: StringName = PLACES[i % PLACES.size()]
		var b: StringName = PLACES[(i * 5 + 3) % PLACES.size()]
		if a == b:
			b = PLACES[(i + 1) % PLACES.size()]
		var t: FleetTruck = add_truck(w, &"lp1109" if i % 3 != 0 else &"signa_3523", a)
		var d: Driver = add_driver(w, t, 1 + i % 12)
		var payload: int = 6000 if t.model == &"lp1109" else 14000
		start(w, t, d, contract(w, a, b, payload))
	return w
