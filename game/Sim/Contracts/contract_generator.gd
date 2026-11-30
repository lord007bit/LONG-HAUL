class_name ContractGenerator
extends RefCounted
## Seeded contract generation (contracts-cargo sections 2-4). Offers at a
## place come from the industries there (and, through the phone board, from
## industries within the Logistics phone radius): cargo is drawn from output
## stock, the consignee from industries that buy that cargo (starved buyers
## are likelier and pay more), the route from the road graph. Only the
## "contracts" RNG stream is used, so a board is reproducible by seed.

const MIN_STOCK_T: float = 1.0
## Distance at which a consignee's draw weight halves (gravity model).
const BUYER_KM_HALF: float = 250.0


static func cd() -> CareerData:
	return CareerData.shared()


## Phone-board radius in km (Logistics attribute widens it).
static func phone_radius_km(p: RpgProfile) -> int:
	var r: Array = cd().contracts["phone_radius_km"]
	return int(r[0]) + int(r[1]) * maxi(p.attr(&"logistics") - 1, 0)


## Number of offers a board holds (Logistics and the background contact).
static func board_size(p: RpgProfile) -> int:
	return int(cd().contracts["board_size_base"]) + p.attr(&"logistics") / 2 + int(RpgRules.effect(p, "extra_contact"))


## Industries whose offers appear on the board at `place`, in data order:
## local industries first, then phone-board industries by distance.
static func source_industries(world: SimWorld, place: StringName) -> Array[StringName]:
	var out: Array[StringName] = cd().industries_at(place)
	var radius: int = phone_radius_km(world.profile)
	var far: Array = []
	for id: StringName in cd().industry_ids():
		var ip: StringName = StringName(cd().industry(id)["place"])
		if ip == place:
			continue
		var km: int = ContractRoutes.econ_km(place, ip)
		if km >= 0 and km <= radius:
			far.append([km, String(id)])
	far.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]) or (int(a[0]) == int(b[0]) and String(a[1]) < String(b[1])))
	for f: Array in far:
		out.append(StringName(f[1]))
	return out


## Generates one offer from `origin` (null if it has nothing to ship).
## `fit` sizes the load for the player's active truck (the board guarantee).
## `company`: a company contract from a depot's dispatch office (tagged
## "company"; sized for any fleet class, not the player's truck).
static func generate(world: SimWorld, origin: StringName, rng: SimRng, fit: bool = false, company: bool = false) -> Contract:
	var ind: Dictionary = cd().industry(origin)
	var eco: EconomyState = world.economy
	var cat: TruckCatalog = TruckCatalog.shared()
	# Cargo weighted by output stock.
	var cands: Array = []
	var total: float = 0.0
	for o: Variant in ind.get("outputs", []):
		var c: StringName = StringName((o as Dictionary)["cargo"])
		var t: float = eco.output_t(origin, c)
		if t >= MIN_STOCK_T and _buyers(origin, c).size() > 0:
			cands.append([c, t])
			total += t
	if cands.is_empty():
		return null
	var pick: float = rng.next_float() * total
	var cargo: StringName = cands[0][0]
	for e: Array in cands:
		pick -= float(e[1])
		if pick <= 0.0:
			cargo = e[0]
			break
	var cdata: Dictionary = cat.cargo(cargo)
	var cls: StringName = StringName(cdata["class"])
	# Consignee weighted by how starved its input is.
	var buyers: Array[StringName] = _buyers(origin, cargo)
	if fit:
		buyers = _reachable_buyers(world, origin, buyers)
	var w: Array[float] = []
	var wsum: float = 0.0
	var op0: StringName = StringName(ind["place"])
	for b: StringName in buyers:
		var x: float = (1.0 - eco.input_fill(b, cargo)) + 0.1
		# Shippers prefer nearer consignees (gravity): a buyer BUYER_KM_HALF
		# away weighs half as much as one next door (Stage 6, A3).
		var km: int = ContractRoutes.econ_km(op0, StringName(cd().industry(b)["place"]))
		x /= 1.0 + float(maxi(km, 0)) / BUYER_KM_HALF
		w.append(x)
		wsum += x
	var bp: float = rng.next_float() * wsum
	var dest: StringName = buyers[0]
	for i: int in buyers.size():
		bp -= w[i]
		if bp <= 0.0:
			dest = buyers[i]
			break
	var op: StringName = StringName(ind["place"])
	var dp: StringName = StringName(cd().industry(dest)["place"])
	var r: RoadRoute = ContractRoutes.route(op, dp)
	if not r.found:
		return null
	var c2: Contract = Contract.new()
	c2.origin = origin
	c2.dest = dest
	c2.origin_place = op
	c2.dest_place = dp
	c2.cargo = cargo
	c2.cargo_class = cls
	c2.econ_km = maxi(roundi(r.real_km), 1)
	c2.route_hours = snappedf(r.hours, 0.01)
	c2.ghat = ContractRoutes.crosses_ghat(r)
	_weight_and_class(world, c2, cdata, eco.output_t(origin, cargo), rng, fit)
	_tags(world, c2, ind, cdata, r, rng)
	if company:
		c2.tags.append(&"company")
	_price_and_deadline(world, c2, rng)
	var now: int = world.clock.game_seconds
	var ex: Array = cd().contracts["expiry_hours"]
	c2.offered_at = now
	c2.expires_at = now + rng.next_int(int(ex[0]), int(ex[1])) * SimClock.SECONDS_PER_HOUR
	c2.toll_reimbursed = rng.next_float() < float(cd().contracts["toll_reimbursed_chance"])
	return c2


## Board-guarantee loads (`fit`) go to consignees the driver may run to:
## below the first distance band their level has not opened (e.g. "long",
## 400 km+, before level 4), when any such buyer exists (Stage 6, A3: a
## level-1 driver in Vidarbha otherwise drew 700 km runs and got nothing).
static func _reachable_buyers(world: SimWorld, origin: StringName, buyers: Array[StringName]) -> Array[StringName]:
	var max_km: int = 1 << 30
	for id: StringName in [&"short", &"regional", &"long", &"legend"]:
		var tag: Dictionary = cd().tag(id)
		var gate: String = String(tag.get("gate", ""))
		if int(tag.get("level", 0)) > world.profile.level or (gate != "" and not RpgRules.has_flag(world.profile, gate)):
			max_km = int((tag["km"] as Array)[0])
			break
	var op: StringName = StringName(cd().industry(origin)["place"])
	var near: Array[StringName] = []
	for b: StringName in buyers:
		var km: int = ContractRoutes.econ_km(op, StringName(cd().industry(b)["place"]))
		if km >= 0 and km < max_km:
			near.append(b)
	return near if not near.is_empty() else buyers


static func _buyers(origin: StringName, cargo: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	var op: StringName = StringName(cd().industry(origin)["place"])
	for id: StringName in cd().industry_ids():
		var ind: Dictionary = cd().industry(id)
		if StringName(ind["place"]) == op:
			continue
		for i: Variant in ind.get("inputs", []):
			if StringName((i as Dictionary)["cargo"]) == cargo:
				out.append(id)
	return out


## Weight: 70 % of offers are sized for the player's active truck, the rest
## for a random class up to the open contract tier. ODC cargo has its fixed
## mass on a tractor-trailer.
static func _weight_and_class(world: SimWorld, c: Contract, cdata: Dictionary, stock_t: float, rng: SimRng, fit: bool = false) -> void:
	if c.cargo_class == &"odc":
		c.weight_kg = int(cdata.get("mass_kg", 20000))
		c.vclass = &"tractor"
		return
	var cap_kg: float = 0.0
	var ft: FleetTruck = world.fleet.active()
	var cat: TruckCatalog = TruckCatalog.shared()
	var roll: float = rng.next_float()
	if ft != null and (fit or roll < 0.7):
		var s: TruckSpec = ft.build_spec(cat)
		cap_kg = s.max_payload_kg() if s != null else 6000.0
	else:
		var classes: Array = cd().economy["vehicle_classes"]
		var top: int = clampi(1 + RpgRules.contract_tier(world.profile), 1, classes.size() - 1)
		var vd: Dictionary = classes[rng.next_int(0, top)]
		cap_kg = float(vd["max_gvw_kg"]) * 0.62 if float(vd["max_gvw_kg"]) > 0.0 else 25000.0
	var frac: float = 0.55 + 0.45 * rng.next_float()
	var kg: float = minf(cap_kg * frac, stock_t * 1000.0)
	c.weight_kg = maxi(int(roundf(kg / 100.0)) * 100, 500)
	c.vclass = ContractPricing.class_for_weight(c.weight_kg)


static func _tags(world: SimWorld, c: Contract, ind: Dictionary, cdata: Dictionary, r: RoadRoute, rng: SimRng) -> void:
	var t: Array[StringName] = []
	for id: StringName in [&"short", &"regional", &"long", &"legend"]:
		var km: Array = cd().tag(id)["km"]
		if c.econ_km >= int(km[0]) and c.econ_km < int(km[1]):
			t.append(id)
	match c.cargo_class:
		&"fragile":
			t.append(&"fragile")
		&"reefer":
			t.append(&"reefer")
			if rng.next_float() < float(cd().tag(&"pharma")["chance"]):
				t.append(&"pharma")
		&"liquid":
			t.append(&"tanker")
		&"odc":
			t.append(&"odc")
			t.append(&"tractor")
			if rng.next_float() < float(cd().tag(&"project")["chance"]):
				t.append(&"project")
	if c.weight_kg >= int(cd().tag(&"heavy")["min_kg"]):
		t.append(&"heavy")
	if c.vclass == &"mav":
		t.append(&"mav")
	if (ind.get("tags", []) as Array).has("mine"):
		t.append(&"mine")
	if float(cdata.get("value_inr_per_t", 0)) * float(c.weight_kg) / 1000.0 >= float(cd().tag(&"high_value")["min_value_inr"]):
		t.append(&"high_value")
	if c.ghat and c.weight_kg >= int(cd().tag(&"ghat_heavy")["min_kg"]):
		t.append(&"ghat_heavy")
	if world.profile.customer_rel(c.origin) >= float(cd().tag(&"recurring")["min_relationship"]):
		t.append(&"recurring")
	for opt: StringName in [&"express", &"multi_stop", &"part_load", &"precision", &"overload"]:
		if c.cargo_class == &"odc":
			break
		if rng.next_float() < float(cd().tag(opt)["chance"]):
			t.append(opt)
	if t.has(&"part_load"):
		var wr: Array = cd().tag(&"part_load")["weight"]
		c.weight_kg = maxi(int(roundf(float(c.weight_kg) * lerpf(float(wr[0]), float(wr[1]), rng.next_float()) / 100.0)) * 100, 500)
		t.erase(&"overload")
	if t.has(&"overload"):
		var orr: Array = cd().tag(&"overload")["weight"]
		c.weight_kg = int(roundf(float(c.weight_kg) * lerpf(float(orr[0]), float(orr[1]), rng.next_float()) / 100.0)) * 100
	if t.has(&"multi_stop"):
		var stops: Array[StringName] = ContractRoutes.places_on(r)
		if stops.is_empty():
			t.erase(&"multi_stop")
		else:
			var n: int = mini(stops.size(), rng.next_int(1, 2))
			var step: float = float(stops.size()) / float(n + 1)
			for i: int in n:
				var s: StringName = stops[clampi(int(step * float(i + 1)), 0, stops.size() - 1)]
				if not c.drops.has(s):
					c.drops.append(s)
	c.tags = t
	c.tier = 1
	for id: StringName in t:
		c.tier = maxi(c.tier, int(cd().tag(id)["tier"]))


static func _price_and_deadline(world: SimWorld, c: Contract, rng: SimRng) -> void:
	var k: Dictionary = cd().contracts
	var urg: float = 1.0
	var slack_tag: StringName = &"regional"
	for id: StringName in [&"short", &"regional", &"long", &"legend"]:
		if c.has_tag(id):
			slack_tag = id
	var slack: Array = cd().tag(slack_tag)["slack"]
	var sl: float = lerpf(float(slack[0]), float(slack[1]), rng.next_float())
	var premium: float = 1.0
	var difficulty_risk: float = 1.0
	for id: StringName in c.tags:
		var td: Dictionary = cd().tag(id)
		var pm: Variant = td.get("pay_mul", 1.0)
		if pm is Array:
			var pa: Array = pm
			var u: float = lerpf(float(pa[0]), float(pa[1]), rng.next_float())
			if id == &"express":
				urg = u
			else:
				premium *= u
		else:
			premium *= float(pm)
		if td.has("slack") and (id == &"express" or id == &"odc"):
			var s2: Array = td["slack"]
			sl = lerpf(float(s2[0]), float(s2[1]), rng.next_float())
		difficulty_risk = maxf(difficulty_risk, float(td.get("difficulty", 1.0)))
	var risk: float = clampf(1.0 + (difficulty_risk - 1.0) * 0.4, float(k["risk"][0]), float(k["risk"][1]))
	if c.ghat:
		risk = minf(risk + 0.05, float(k["risk"][1]))
	var rel: float = world.profile.customer_rel(c.origin)
	var relm: float = lerpf(float(k["relationship"][0]), float(k["relationship"][1]), (rel + 100.0) / 200.0)
	var comp: Array = cd().economy["competition"]
	var compm: float = lerpf(float(comp[0]), float(comp[1]), rng.next_float())
	var demand: float = world.economy.demand_mul(c.dest, c.cargo)
	var p: RpgProfile = world.profile
	var month0: int = world.clock.month_of_year()
	if (cd().economy["agri_cargo"] as Array).has(String(c.cargo)):
		if (cd().industry(c.origin).get("tags", []) as Array).has("mandi"):
			premium *= RpgRules.effect(p, "mandi_pay_mul")
		if EconomyState.season_mul(c.cargo, month0) > 1.0:
			premium *= RpgRules.effect(p, "agri_season_pay_mul")
	if c.has_tag(&"ghat_heavy") or c.ghat:
		premium *= RpgRules.effect(p, "ghat_pay_mul")
	# World events: festival rush, flood relief, strike premiums.
	premium *= world.events.pay_mul(ContractRoutes.region_of(c.origin_place))
	c.reward = ContractPricing.price(c.econ_km, c.weight_kg, c.cargo, c.cargo_class, c.vclass,
		{"urgency": urg, "risk": risk, "relationship": relm, "competition": compm, "demand": demand, "premium": premium})
	var load_h: float = loading_hours(c.cargo, c.cargo_class) * 2.0
	var wq: Array = k["gate_wait_h"]
	var fill: float = world.economy.output_fill(c.origin, c.cargo)
	c.wait_h = snappedf(lerpf(float(wq[0]), float(wq[1]), clampf(1.0 - fill, 0.0, 1.0) * 0.5 + rng.next_float() * 0.5), 0.25)
	var rest: Dictionary = k.get("rest", {})
	var rest_h: float = 0.0
	if not rest.is_empty():
		rest_h = floorf(c.route_hours * float(rest["drive_factor"]) / float(rest["every_drive_h"])) * float(rest["allowance_h"])
	c.deadline_h = snappedf(maxf(c.route_hours * sl + load_h + c.wait_h + float(c.drops.size()) + rest_h, float(k["min_deadline_h"])), 0.25)


## Loading (= unloading) time in hours by handling method.
static func loading_hours(cargo: StringName, cargo_class: StringName) -> float:
	var lh: Dictionary = cd().contracts["loading_hours"]
	match cargo_class:
		&"odc":
			return float(lh["crane"]) * 2.0
		&"liquid":
			return float(lh["self"])
		&"bulk":
			return float(lh["manual_gang"]) if String(cargo).ends_with("bags") or cargo == &"onions" else float(lh["self"])
	if cargo == &"steel_coil" or cargo == &"steel_rebar" or cargo == &"machinery":
		return float(lh["crane"])
	return float(lh["forklift"])
