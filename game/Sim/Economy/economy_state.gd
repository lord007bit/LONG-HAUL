class_name EconomyState
extends RefCounted
## Industrial and regional economy (business-economy section 3): every
## freight site and transport nagar is an industry with output stockpiles
## (cargo it ships) and input stockpiles (cargo it buys). Stock moves daily by
## production and consumption with crop seasonality; contracts draw from
## outputs and deliveries fill inputs, so starved inputs pay a premium. A
## diesel price index walks with mean reversion. Pure and seeded ("economy").

## Stockpiles in tonnes: industry -> {"out": {cargo: t}, "in": {cargo: t}}.
var stock: Dictionary = {}
var fuel_index: float = 1.0
## Per-region diesel multipliers from world events (fuel shocks); derived
## from WorldEventState.active, not saved.
var event_diesel: Dictionary = {}  # StringName region -> float
var last_day: int = -1


static func cd() -> CareerData:
	return CareerData.shared()


## Fresh economy: every stockpile half full.
func init_stock() -> void:
	stock.clear()
	for id: StringName in cd().industry_ids():
		var ind: Dictionary = cd().industry(id)
		var outs: Dictionary = {}
		for o: Variant in ind["outputs"]:
			outs[String((o as Dictionary)["cargo"])] = snappedf(float((o as Dictionary)["cap_t"]) * 0.5, 0.001)
		var ins: Dictionary = {}
		for i: Variant in ind["inputs"]:
			ins[String((i as Dictionary)["cargo"])] = snappedf(float((i as Dictionary)["cap_t"]) * 0.5, 0.001)
		stock[String(id)] = {"out": outs, "in": ins}
	fuel_index = float(cd().economy["fuel_index"]["start"])


## Seasonal multiplier for a cargo in a month (0 = January).
static func season_mul(cargo: StringName, month0: int) -> float:
	var s: Dictionary = cd().economy["seasonality"]
	if not s.has(String(cargo)):
		return 1.0
	return float((s[String(cargo)] as Dictionary).get(str(month0 + 1), 1.0))


func output_t(industry: StringName, cargo: StringName) -> float:
	return float(((stock.get(String(industry), {}) as Dictionary).get("out", {}) as Dictionary).get(String(cargo), 0.0))


func input_t(industry: StringName, cargo: StringName) -> float:
	return float(((stock.get(String(industry), {}) as Dictionary).get("in", {}) as Dictionary).get(String(cargo), 0.0))


static func _entry(list: Array, cargo: StringName) -> Dictionary:
	for e: Variant in list:
		if StringName((e as Dictionary)["cargo"]) == cargo:
			return e
	return {}


## Input fill fraction (0 = starved, 1 = full) of a cargo at a buyer.
## Output stock as a fraction of its cap (1 when the industry has no such output).
func output_fill(industry: StringName, cargo: StringName) -> float:
	var e: Dictionary = _entry(cd().industry(industry).get("outputs", []), cargo)
	if e.is_empty():
		return 1.0
	return output_t(industry, cargo) / maxf(float(e.get("cap_t", 1.0)), 0.001)


func input_fill(industry: StringName, cargo: StringName) -> float:
	var e: Dictionary = _entry(cd().industry(industry).get("inputs", []), cargo)
	if e.is_empty():
		return 1.0
	return input_t(industry, cargo) / maxf(float(e["cap_t"]), 0.001)


## Demand premium a buyer pays when its input stock is starved.
func demand_mul(industry: StringName, cargo: StringName) -> float:
	var e: Dictionary = cd().economy
	return float(e["starved_premium"]) if input_fill(industry, cargo) < float(e["stock_starved_fraction"]) else 1.0


## Removes shipped tonnes from a seller's output stock.
func take_output(industry: StringName, cargo: StringName, t: float) -> void:
	var outs: Dictionary = (stock.get(String(industry), {}) as Dictionary).get("out", {})
	if outs.has(String(cargo)):
		outs[String(cargo)] = snappedf(maxf(float(outs[String(cargo)]) - t, 0.0), 0.001)


## Returns reserved tonnes to a seller (cancelled / failed before pickup).
func add_output_back(industry: StringName, cargo: StringName, t: float) -> void:
	var outs: Dictionary = (stock.get(String(industry), {}) as Dictionary).get("out", {})
	var e: Dictionary = _entry(cd().industry(industry).get("outputs", []), cargo)
	if outs.has(String(cargo)) and not e.is_empty():
		outs[String(cargo)] = snappedf(minf(float(outs[String(cargo)]) + t, float(e["cap_t"])), 0.001)


## Adds delivered tonnes to a buyer's input stock (capped).
func add_input(industry: StringName, cargo: StringName, t: float) -> void:
	var ins: Dictionary = (stock.get(String(industry), {}) as Dictionary).get("in", {})
	var e: Dictionary = _entry(cd().industry(industry).get("inputs", []), cargo)
	if ins.has(String(cargo)) and not e.is_empty():
		ins[String(cargo)] = snappedf(minf(float(ins[String(cargo)]) + t, float(e["cap_t"])), 0.001)


## Diesel price in a region today (paise per litre).
func diesel_paise(region: StringName) -> int:
	var base: Dictionary = cd().economy["diesel_paise_per_l"]
	return int(roundf(float(base.get(String(region), RoadRoute.DIESEL_PAISE_PER_LITRE)) * fuel_index * float(event_diesel.get(region, 1.0))))


## One game day: production with seasonality, consumption, diesel index.
## Routine; produces no events.
func daily(world: SimWorld, day: int) -> void:
	if day <= last_day:
		return
	last_day = day
	var rng: SimRng = world.rng.stream(&"economy")
	var month0: int = (day / SimClock.DAYS_PER_MONTH + SimClock.START_MONTH) % 12
	for id: StringName in cd().industry_ids():
		var ind: Dictionary = cd().industry(id)
		var st: Dictionary = stock.get(String(id), {})
		if st.is_empty():
			continue
		var outs: Dictionary = st["out"]
		for o: Variant in ind["outputs"]:
			var od: Dictionary = o
			var c: String = String(od["cargo"])
			var made: float = float(od["rate_t_day"]) * season_mul(StringName(c), month0) * (0.8 + 0.4 * rng.next_float())
			outs[c] = snappedf(clampf(float(outs.get(c, 0.0)) + made, 0.0, float(od["cap_t"])), 0.001)
		var ins: Dictionary = st["in"]
		for i: Variant in ind["inputs"]:
			var idd: Dictionary = i
			var c2: String = String(idd["cargo"])
			var used: float = float(idd["demand_t_day"]) * (0.8 + 0.4 * rng.next_float())
			ins[c2] = snappedf(clampf(float(ins.get(c2, 0.0)) - used, 0.0, float(idd["cap_t"])), 0.001)
	var fi: Dictionary = cd().economy["fuel_index"]
	var shock: float = (rng.next_float() + rng.next_float() - 1.0) * float(fi["sigma_per_day"]) * 2.0
	fuel_index += shock + (float(fi["start"]) - fuel_index) * float(fi["reversion"])
	fuel_index = snappedf(clampf(fuel_index, float(fi["min"]), float(fi["max"])), 0.0001)


func serialize() -> Dictionary:
	return {"stock": stock.duplicate(true), "fuel_index": fuel_index, "last_day": last_day}


static func deserialize(d: Dictionary) -> EconomyState:
	var e: EconomyState = EconomyState.new()
	if d.is_empty():
		e.init_stock()
		return e
	e.stock = (d.get("stock", {}) as Dictionary).duplicate(true)
	e.fuel_index = float(d.get("fuel_index", 1.0))
	e.last_day = int(d.get("last_day", -1))
	return e
