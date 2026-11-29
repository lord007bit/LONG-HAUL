class_name FleetPricing
extends RefCounted
## Pure pricing, finance and workshop arithmetic for the fleet (business-economy
## §3 "Repairs" / "Loans", vehicles-physics §5-6). All money is integer paise;
## floats appear only inside a single formula and are rounded once.
##
## Market value of a used truck (cal; reproduces the finance.json starter: a
## 2010 LP1109 with 7.2 lakh km at condition 0.62 lists at ~₹3.80 lakh):
##   value = new_price
##         × max(depreciation_floor, (1 − depreciation_per_year)^age)
##         × max(0.4, 1 − km_factor_per_lakh_km × odometer/1e5)
##         × (1 − condition_weight × (1 − condition))
## Dealer list price = value × (1 + dealer_margin_used); trade-in = value ×
## trade_in_factor. EMI is the standard annuity on a monthly rate.

## Calendar year at day 0 of a career (the starter's 16-year-old 2010 truck
## and its 7.2 lakh km at ~45,000 km/year both date the story to 2026).
const BASE_YEAR: int = 2026
const DAYS_PER_YEAR: int = 365


## Calendar year at a game day (12 compressed months of SimClock.DAYS_PER_MONTH).
static func year_at_day(day: int) -> int:
	return BASE_YEAR + (SimClock.START_MONTH + day / SimClock.DAYS_PER_MONTH) / 12


static func rupees_to_paise(r: float) -> int:
	return int(roundf(r)) * 100


static func new_price_paise(cat: TruckCatalog, model: StringName) -> int:
	return int(cat.truck_data(model).get("price_new_inr", 0)) * 100


## Market value (paise) of a truck: model, model year, odometer, condition.
static func market_value(cat: TruckCatalog, model: StringName, model_year: int, odometer_km: float,
		condition: float, at_year: int) -> int:
	var f: Dictionary = cat.finance()
	var age: int = maxi(at_year - model_year, 0)
	var dep: float = maxf(float(f["depreciation_floor"]), pow(1.0 - float(f["depreciation_per_year"]), float(age)))
	var km: float = maxf(0.4, 1.0 - float(f["km_factor_per_lakh_km"]) * odometer_km / 100000.0)
	var cond: float = 1.0 - float(f["condition_weight"]) * (1.0 - clampf(condition, 0.0, 1.0))
	return rupees_to_paise(float(new_price_paise(cat, model)) / 100.0 * dep * km * cond)


static func dealer_price_used(cat: TruckCatalog, value_paise: int) -> int:
	return rupees_to_paise(float(value_paise) / 100.0 * (1.0 + float(cat.finance()["dealer_margin_used"])))


static func trade_in_price(cat: TruckCatalog, value_paise: int) -> int:
	return rupees_to_paise(float(value_paise) / 100.0 * float(cat.finance()["trade_in_factor"]))


## Monthly EMI (paise) for a principal at an APR in basis points.
static func emi(principal_paise: int, apr_bp: int, tenure_months: int) -> int:
	if principal_paise <= 0 or tenure_months <= 0:
		return 0
	var r: float = float(apr_bp) / 10000.0 / 12.0
	if r <= 0.0:
		return ceili(float(principal_paise) / float(tenure_months))
	var k: float = pow(1.0 + r, float(tenure_months))
	return ceili(float(principal_paise) * r * k / (k - 1.0))


static func apr_bp(cat: TruckCatalog, used: bool) -> int:
	return int(roundf(float(cat.finance()["used_apr" if used else "new_apr"]) * 10000.0))


static func min_down_paise(cat: TruckCatalog, price_paise: int, used: bool) -> int:
	return ceili(float(price_paise) * float(cat.finance()["min_down_used" if used else "min_down_new"]))


static func processing_fee(cat: TruckCatalog, principal_paise: int) -> int:
	return rupees_to_paise(float(principal_paise) / 100.0 * float(cat.finance()["processing_fee"]))


# --- workshop ----------------------------------------------------------------

## Quote (paise) for one component at a workshop tier.
## replace: (part_share × new price + labour_h × rate) × tier multiplier.
## repair:  (part_share × new price × 0.5 × (1 − condition) + 0.6 × labour_h × rate)
##          × tier multiplier (cal). `condition` is what the shop *believes*
##          (its inspection report), so a misdiagnosis also misprices.
static func component_quote(cat: TruckCatalog, model: StringName, component: StringName, tier: int,
		condition: float, replace: bool) -> int:
	var comp: Dictionary = cat.component(component)
	var shop: Dictionary = cat.workshop_tier(tier)
	if comp.is_empty() or shop.is_empty():
		return 0
	var new_r: float = float(new_price_paise(cat, model)) / 100.0
	var labour: float = float(comp["labour_h"]) * float(shop["labour_inr_h"])
	var parts: float = float(comp["part_share"]) * new_r
	var total: float
	if replace:
		total = parts + labour
	else:
		total = parts * 0.5 * (1.0 - clampf(condition, 0.0, 1.0)) + labour * 0.6
	return rupees_to_paise(total * float(shop["multiplier"]))


static func full_service_quote(cat: TruckCatalog, tier: int) -> int:
	var m: Dictionary = cat.maintenance()
	var shop: Dictionary = cat.workshop_tier(tier)
	if shop.is_empty():
		return 0
	var r: float = float(m["full_service_labour_h"]) * float(shop["labour_inr_h"]) + float(m["full_service_parts_inr"])
	return rupees_to_paise(r * float(shop["multiplier"]))


## Upgrade price (paise): fixed cost_inr, or cost_share × the model's new price.
static func upgrade_cost(cat: TruckCatalog, model: StringName, upgrade_id: StringName) -> int:
	var u: Dictionary = cat.upgrade(upgrade_id)
	if u.is_empty():
		return 0
	if u.has("cost_inr"):
		return int(u["cost_inr"]) * 100
	return rupees_to_paise(float(new_price_paise(cat, model)) / 100.0 * float(u.get("cost_share", 0.0)))


## Body builder price (paise): price_inr_per_m × the truck's body length.
static func body_cost(cat: TruckCatalog, model: StringName, body_id: StringName) -> int:
	var b: Dictionary = cat.body(body_id)
	if b.is_empty():
		return 0
	var length: float = float((cat.truck_data(model).get("dims", {}) as Dictionary).get("body_length", 5.0))
	return rupees_to_paise(float(b.get("price_inr_per_m", 0)) * length)


static func paint_cost(cat: TruckCatalog, model: StringName) -> int:
	var length: float = float((cat.truck_data(model).get("dims", {}) as Dictionary).get("length", 7.0))
	return rupees_to_paise(float(cat.cosmetics()["paint_cost_inr_per_m"]) * length)


static func cosmetic_entry(cat: TruckCatalog, group: String, id: StringName) -> Dictionary:
	for e: Dictionary in cat.cosmetics().get(group, []):
		if StringName(e["id"]) == id:
			return e
	return {}
