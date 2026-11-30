class_name BusinessRules
extends RefCounted
## Company rules (business-economy §5, §6, §9): stages, management capacity,
## recruitment, driver pay/morale/progression, vehicle insurance, quarterly
## business tax and the daily company tick. Pure functions over SimWorld.

const MEMO_SALARY: StringName = &"FIN_MEMO_DRIVER_SALARY"
const MEMO_BHATTA: StringName = &"FIN_MEMO_DRIVER_BHATTA"
const MEMO_INSURANCE: StringName = &"FIN_MEMO_VEHICLE_INSURANCE"
const MEMO_TAX: StringName = &"FIN_MEMO_BUSINESS_TAX"


static func bd() -> BusinessData:
	return BusinessData.shared()


static func inr(v: Variant) -> int:
	return int(roundf(float(v) * 100.0))


# --- stages and capacity --------------------------------------------------------

static func criteria_values(world: SimWorld) -> Dictionary:
	var b: BusinessState = world.business
	return {"registered": 1 if b.registered else 0, "trucks": world.fleet.trucks.size(), "drivers": b.drivers.size(),
		"depots": b.depots.depots.size(), "depot_regions": b.depots.regions().size(), "business_rep": b.business_rep}


static func stage_for(world: SimWorld) -> int:
	var v: Dictionary = criteria_values(world)
	var best: int = 1
	for s: Variant in bd().stages():
		var ok: bool = true
		var crit: Dictionary = (s as Dictionary).get("criteria", {})
		for k: String in crit:
			ok = ok and float(v.get(k, 0)) >= float(crit[k])
		if ok:
			best = maxi(best, int((s as Dictionary)["id"]))
	return best


static func update_stage(world: SimWorld) -> Array[SimEvent]:
	var s: int = stage_for(world)
	var out: Array[SimEvent] = []
	if s > world.business.stage:
		world.business.stage = s
		out.append(SimEvent.new(&"company_stage_reached", world.clock.game_seconds, {"stage": s}))
	return out


## Drivers the owner can manage well: base + Business attribute + Fleet
## Management ranks + depot dispatch offices.
static func management_capacity(world: SimWorld) -> int:
	var m: Dictionary = bd().section("management")
	var cap: float = float(m["base_capacity"]) + float(m["per_business_point"]) * float(world.profile.attr(&"business"))
	cap += RpgRules.effect(world.profile, "management_capacity_add")
	for id: StringName in world.business.depots.ids():
		cap += DepotRules.module_value(world, id, &"dispatch")
	return int(floorf(cap))


static func over_capacity(world: SimWorld) -> int:
	return maxi(world.business.drivers.size() - management_capacity(world), 0)


static func hours_policy(world: SimWorld) -> Dictionary:
	return bd().policy(world.business.hours_policy)


static func adjust_rep(world: SimWorld, delta: float) -> void:
	world.business.business_rep = clampf(world.business.business_rep + delta, 0.0, 100.0)


# --- recruitment -----------------------------------------------------------------

static func salary_for_level(level: int) -> int:
	var d: Dictionary = bd().drivers()
	var lo: float = float((d["salary_month_inr"] as Array)[0])
	var hi: float = float((d["salary_month_inr"] as Array)[1])
	var f: float = pow(float(clampi(level, 1, 20) - 1) / 19.0, 0.9)
	return inr(roundf((lo + (hi - lo) * f) / 500.0) * 500.0)


static func candidates_per_place(world: SimWorld) -> int:
	return int(bd().drivers()["candidates_per_place"]) + int(RpgRules.effect(world.profile, "candidates_add"))


## A generated candidate at `place` (deterministic from the recruitment
## stream). A rest house at a depot in that place attracts better drivers.
static func make_candidate(world: SimWorld, place: StringName, rng: SimRng) -> Driver:
	var dd: Dictionary = bd().drivers()
	var names: Dictionary = bd().section("names")
	var d: Driver = Driver.new()
	d.id = world.ids.allocate(&"driver")
	d.female = rng.next_int(0, 99) < 12
	var given: Array = names["given_f"] if d.female else names["given_m"]
	var family: Array = names["family"]
	d.name = "%s %s" % [given[rng.pick_index(given.size())], family[rng.pick_index(family.size())]]
	var ages: Array = dd["age_range"]
	d.age = rng.next_int(int(ages[0]), int(ages[1]))
	d.home_region = ContractRoutes.region_of(place)
	d.place = place
	var lr: Array = dd["candidate_level_range"]
	var bonus: int = 0
	var dep: StringName = world.business.depots.at_place(place)
	if dep != &"":
		bonus = int(DepotRules.module_value(world, dep, &"rest_house"))
	var span: int = int(lr[1]) - int(lr[0])
	d.level = clampi(int(lr[0]) + int(floorf(pow(rng.next_float(), 1.6) * float(span + 1))) + bonus, 1, int(dd["level_max"]))
	var base: float = 0.3 + float(dd["skill_per_level"]) * float(d.level - 1)
	d.driving = clampf(base + (rng.next_float() - 0.5) * 0.24, 0.05, 0.98)
	d.fuel_eff = clampf(base + (rng.next_float() - 0.5) * 0.24, 0.05, 0.98)
	d.care = clampf(base + (rng.next_float() - 0.5) * 0.24, 0.05, 0.98)
	d.ghat = clampf(base - 0.05 + (rng.next_float() - 0.5) * 0.3, 0.05, 0.98)
	d.reliability = clampf(0.45 + 0.02 * float(d.level) + (rng.next_float() - 0.5) * 0.3, 0.1, 0.98)
	d.potential = snappedf(rng.next_float(), 0.01)
	var ids: Array[StringName] = bd().trait_ids()
	var n_traits: int = rng.next_int(0, 2)
	for _i: int in n_traits:
		var t: StringName = ids[rng.pick_index(ids.size())]
		if d.traits.has(t) or (t == &"speed_lover" and d.traits.has(&"cautious")) or (t == &"cautious" and d.traits.has(&"speed_lover")):
			continue
		d.traits.append(t)
	var expect: float = float(salary_for_level(d.level)) * (0.92 + rng.next_float() * 0.18)
	d.expectation_month_paise = int(roundf(expect / 50000.0)) * 50000
	d.salary_month_paise = d.expectation_month_paise
	d.morale = float(dd["start_morale"])
	return d


static func refresh_candidates(world: SimWorld, place: StringName, force: bool = false) -> void:
	var b: BusinessState = world.business
	var day: int = world.clock.day()
	if not force and b.candidates.has(place) and day - int(b.candidates_day.get(place, -1000)) < int(bd().drivers()["candidate_refresh_days"]):
		return
	var rng: SimRng = world.rng.stream(&"recruitment")
	var arr: Array[Driver] = []
	for _i: int in candidates_per_place(world):
		arr.append(make_candidate(world, place, rng))
	b.candidates[place] = arr
	b.candidates_day[place] = day


static func candidate_places() -> Array[StringName]:
	var out: Array[StringName] = []
	for p: Variant in bd().drivers()["candidate_places"]:
		out.append(StringName(p))
	return out


## Towns with a job board (an industry), sorted by id.
static func board_places() -> Array[StringName]:
	var seen: Dictionary = {}
	var cd: CareerData = CareerData.shared()
	for id: StringName in cd.industry_ids():
		seen[StringName(cd.industry(id).get("place", ""))] = true
	var out: Array[StringName] = []
	for k: Variant in seen.keys():
		if StringName(k) != &"":
			out.append(StringName(k))
	SimSort.by_text(out)
	return out


# --- driver progression ----------------------------------------------------------

static func xp_to_next(level: int) -> int:
	var c: Dictionary = bd().drivers()["xp_curve"]
	return int(float(c["base"]) + float(c["k"]) * pow(float(maxi(level - 1, 0)), float(c["exp"])))


## Adds driver XP; level-ups raise skills by skill_per_level x (0.5 + potential).
static func add_driver_xp(world: SimWorld, d: Driver, amount: int) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	var dd: Dictionary = bd().drivers()
	d.xp += amount
	while d.level < int(dd["level_max"]) and d.xp >= xp_to_next(d.level):
		d.xp -= xp_to_next(d.level)
		d.level += 1
		var g: float = float(dd["skill_per_level"]) * (0.5 + d.potential)
		d.driving = minf(d.driving + g, 0.99)
		d.fuel_eff = minf(d.fuel_eff + g, 0.99)
		d.care = minf(d.care + g, 0.99)
		d.ghat = minf(d.ghat + g, 0.99)
		d.reliability = minf(d.reliability + g * 0.5, 0.99)
		d.expectation_month_paise = maxi(d.expectation_month_paise, int(float(salary_for_level(d.level)) * 0.95))
		out.append(SimEvent.new(&"driver_level_up", world.clock.game_seconds, {"driver": String(d.id), "level": d.level, "name": d.name}))
	return out


static func adjust_morale(d: Driver, delta: float) -> void:
	var mul: float = d.trait_effect("morale_swing_mul") if delta < 0.0 else 1.0
	d.morale = clampf(d.morale + delta * mul, 0.0, 100.0)


static func course_cost(world: SimWorld, course: StringName) -> int:
	var c: Dictionary = bd().course(course)
	if c.is_empty():
		return 0
	return int(roundf(float(c["cost_inr"]) * RpgRules.effect(world.profile, "training_cost_mul"))) * 100


# --- insurance -------------------------------------------------------------------

## Yearly vehicle premium for one truck under the company policy (paise).
static func insurance_year(world: SimWorld, t: FleetTruck, tier_id: StringName = &"") -> int:
	var fin: Dictionary = bd().finance()["insurance"]
	var tier: Dictionary = fin.get(String(world.business.insurance if tier_id == &"" else tier_id), {})
	if tier.is_empty():
		return 0
	var base: float
	if tier.has("premium_per_year"):
		base = float(t.book_value_paise) * float(tier["premium_per_year"])
	else:
		base = float(tier.get("premium_flat_inr_year", 0)) * 100.0
	var defensive: int = world.profile.rank(&"defensive_driving")
	base *= maxf(1.0 - float(fin["defensive_discount_per_rank"]) * float(defensive), 0.5)
	base *= 1.0 + float(fin["claims_loading"]) * float(mini(recent_claims(world), 3))
	return int(roundf(base))


static func recent_claims(world: SimWorld) -> int:
	var n: int = 0
	for d: int in world.business.claims_days:
		if world.clock.day() - d <= FleetPricing.DAYS_PER_YEAR:
			n += 1
	return n


static func deductible_share(world: SimWorld) -> float:
	var tier: Dictionary = (bd().finance()["insurance"] as Dictionary).get(String(world.business.insurance), {})
	if not bool(tier.get("covers_own_damage", false)):
		return 1.0
	return float(tier.get("deductible", 1.0))


# --- tax -------------------------------------------------------------------------

static func tax_period_s() -> int:
	return int(bd().finance()["tax"]["period_months"]) * SimClock.DAYS_PER_MONTH * SimClock.SECONDS_PER_DAY


## Quarterly business tax on the period's profit (registered companies only;
## losses pay nothing and are not carried forward, a stated simplification).
static func settle_tax(world: SimWorld) -> Array[SimEvent]:
	var b: BusinessState = world.business
	var now: int = world.clock.game_seconds
	var out: Array[SimEvent] = []
	if now - b.tax_period_start < tax_period_s():
		return out
	var from_day: int = b.tax_period_start / SimClock.SECONDS_PER_DAY
	var to_day: int = now / SimClock.SECONDS_PER_DAY - 1
	var pl: Dictionary = world.ledger.day_pl(from_day, to_day)
	var profit: int = int(pl["profit"]) + int((pl["by_account"] as Dictionary).get(&"business_tax", 0))
	var tax: int = 0
	if b.registered and profit > 0:
		tax = int(roundf(float(profit) * float(bd().finance()["tax"]["rate"]) / 100.0)) * 100
	if tax > 0:
		world.ledger.post(&"business_tax", &"cash", tax, &"business_tax", now, MEMO_TAX, {})
		b.tax_paid_total += tax
	b.last_tax = {"from_day": from_day, "to_day": to_day, "profit": profit, "tax": tax}
	b.tax_period_start = to_day * SimClock.SECONDS_PER_DAY + SimClock.SECONDS_PER_DAY
	out.append(SimEvent.new(&"business_tax_settled", now, {"profit": profit, "tax": tax}))
	return out


# --- the daily company tick ------------------------------------------------------

static func daily(world: SimWorld, day: int) -> Array[SimEvent]:
	var b: BusinessState = world.business
	var out: Array[SimEvent] = []
	var now: int = world.clock.game_seconds
	var month_end: bool = day % SimClock.DAYS_PER_MONTH == 0
	var dd: Dictionary = bd().drivers()
	var md: Dictionary = dd["morale_daily"]
	var pol: Dictionary = hours_policy(world)
	var over: int = over_capacity(world)
	var bhatta: int = inr(dd["bhatta_per_trip_day_inr"])
	for id: StringName in b.driver_ids():
		var d: Driver = b.drivers[id]
		d.accrue_day()
		if month_end and d.accrued_salary_paise > 0:
			world.ledger.post(&"salaries", &"cash", d.accrued_salary_paise, d.id, now, MEMO_SALARY, _dims(d))
			d.accrued_salary_paise = 0
		var on_trip: bool = d.status == Driver.ON_TRIP
		if on_trip:
			world.ledger.post(&"food_rest", &"cash", bhatta, d.id, now, MEMO_BHATTA, _dims(d))
			b.add_kpi("driver_trip_days", 1.0)
		# Morale drift.
		var gap: float = (float(d.salary_month_paise) / maxf(float(d.expectation_month_paise), 1.0) - 1.0) * 10.0
		var m: float = float(md["base"]) + float(md["salary_gap_per_10pct"]) * clampf(gap, -3.0, 3.0) + float(pol["morale_day"])
		if d.status == Driver.IDLE:
			m += float(md["idle_day"])
		if d.depot != &"":
			m += float(md["rest_house"]) * DepotRules.module_value(world, d.depot, &"rest_house")
		if d.has_trait(&"family_home"):
			var home: bool = ContractRoutes.region_of(d.place) == d.home_region
			m += d.trait_effect("home_morale_add", 0.0) if home and not on_trip else d.trait_effect("away_morale_add", 0.0)
		if over > 0:
			m += float(md["over_capacity"])
		adjust_morale(d, m)
		# Training.
		if d.status == Driver.TRAINING and d.training_until >= 0 and now >= d.training_until:
			out.append_array(_finish_training(world, d))
		# Quit / raise requests.
		if d.morale < float(dd["morale_quit_below"]):
			d.low_morale_days += 1
		else:
			d.low_morale_days = 0
		if d.morale < float(dd["morale_raise_below"]) and d.low_morale_days == 1:
			b.add_alert(&"raise_requested", now, {"driver": String(d.id), "name": d.name})
			out.append(SimEvent.new(&"driver_raise_requested", now, {"driver": String(d.id), "name": d.name}))
		if d.low_morale_days >= int(dd["morale_quit_days"]) and d.status != Driver.ON_TRIP:
			out.append_array(remove_driver(world, d, &"quit"))
	# Vehicle insurance (accrued daily as one company posting per truck at month end).
	if month_end:
		for tid: StringName in world.fleet.truck_ids():
			var t: FleetTruck = world.fleet.truck(tid)
			var prem: int = insurance_year(world, t) * SimClock.DAYS_PER_MONTH / FleetPricing.DAYS_PER_YEAR
			if prem > 0 and b.registered:
				world.ledger.post(&"insurance", &"cash", prem, tid, now, MEMO_INSURANCE, {"truck": tid})
	# Policy reputation drift (only once the company runs drivers).
	if not b.drivers.is_empty():
		adjust_rep(world, float(pol["rep_day"]))
	b.add_kpi("truck_days", float(world.fleet.trucks.size()))
	# Recruitment boards refresh weekly (only once registered).
	if b.registered:
		for p: StringName in candidate_places():
			if b.candidates.has(p):
				refresh_candidates(world, p)
	out.append_array(DepotRules.daily(world, day))
	out.append_array(settle_tax(world))
	out.append_array(update_stage(world))
	b.quantize()
	return out


static func _dims(d: Driver) -> Dictionary:
	var dims: Dictionary = {"driver": d.id}
	if d.truck != &"":
		dims["truck"] = d.truck
	if d.depot != &"":
		dims["depot"] = d.depot
	return dims


static func _finish_training(world: SimWorld, d: Driver) -> Array[SimEvent]:
	var c: Dictionary = bd().course(d.training_course)
	var eff: Dictionary = c.get("effects", {})
	d.driving = minf(d.driving + float(eff.get("skill_add", 0.0)), 0.99)
	d.care = minf(d.care + float(eff.get("care_add", 0.0)), 0.99)
	d.fuel_eff = minf(d.fuel_eff + float(eff.get("fuel_eff_add", 0.0)), 0.99)
	d.ghat = minf(d.ghat + float(eff.get("ghat_add", 0.0)), 0.99)
	if eff.has("cert") and not d.certs.has(StringName(eff["cert"])):
		d.certs.append(StringName(eff["cert"]))
	var course: StringName = d.training_course
	d.status = Driver.IDLE
	d.training_until = -1
	d.training_course = &""
	return [SimEvent.new(&"driver_trained", world.clock.game_seconds, {"driver": String(d.id), "course": String(course), "name": d.name})]


## Removes a driver (quit or fired): pays accrued salary, frees the truck.
static func remove_driver(world: SimWorld, d: Driver, why: StringName, notice_pay: int = 0) -> Array[SimEvent]:
	var now: int = world.clock.game_seconds
	var pay: int = d.accrued_salary_paise + notice_pay
	if pay > 0:
		world.ledger.post(&"salaries", &"cash", pay, d.id, now, MEMO_SALARY, _dims(d))
	world.business.erase_driver(d.id)
	world.business.add_alert(StringName("driver_" + String(why)), now, {"driver": String(d.id), "name": d.name})
	return [SimEvent.new(&"driver_left", now, {"driver": String(d.id), "name": d.name, "why": String(why)})]
