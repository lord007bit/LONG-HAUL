#!/usr/bin/env python3
"""Generates game/Data/Business/business.json (Stage 5 business & logistics)
and the English rows for every key the data uses (MasterText.csv upsert).

Source: docs/design/business-economy.md (company stages, employees, hours
policy, fleet simulation, dispatch, depots, finance, failure and recovery)
and rpg-progression.md (Entrepreneur tree). All numbers are (cal): the
Monte-Carlo balance runner (tools/balance, --fleet) tunes them.

Deterministic: the same script always writes byte-identical files.
    python3 tools/business/gen_business_data.py
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "game" / "Data" / "Business"
sys.path.insert(0, str(ROOT / "tools" / "loc"))
from upsert_rows import upsert  # noqa: E402

ROWS: list[tuple] = []


def row(key: str, en: str, ctx: str, tone: str = "neutral", max_len: int = 40, note: str = "") -> str:
    ROWS.append((key, en, ctx, tone, max_len, note))
    return key


# ----------------------------------------------------------------------------
# Company registration and business stages (business-economy §5)
# ----------------------------------------------------------------------------
COMPANY = {
    "registration_fee_inr": 15000,
    "registration_min_level": 5,
    "name_key": row("BIZ_COMPANY_NAME_DEFAULT", "{owner} Transport", "Default company name; {owner} is the player's career name", "neutral", 32,
                    "Keep the pattern '<name> Transport' natural in the target language."),
    # Registered companies get factory transport desks: better rates.
    "registered_rate_mul": 1.04,
    # A company invoices its fleet's loads at contract rates (regular
    # shippers, GST invoices, credit terms), above the spot rates on the
    # player's own job board (whose FREIGHT_SCALE is tuned for Chapter 1-3
    # pacing). Stage 5 probe, 40 trucks / 6 depots: legal hours ~break-even,
    # extended hours ~Rs 1.5 L/day profit (Chapter 5 band Rs 1-3 L).
    "contract_rate_mul": 1.20,
}

STAGES = []
for sid, en, desc, crit in [
    (1, "Independent driver", "One truck, you behind the wheel.", {}),
    (2, "Registered owner-operator", "Your proprietorship is registered: company ledger and factory desks.", {"registered": 1}),
    (3, "Small transport business", "Two trucks and your first hired driver.", {"registered": 1, "trucks": 2, "drivers": 1}),
    (4, "Multi-truck fleet", "Five trucks and a business reputation of 30.", {"registered": 1, "trucks": 5, "drivers": 2, "business_rep": 30}),
    (5, "Regional logistics company", "Your first depot and ten trucks.", {"registered": 1, "trucks": 10, "depots": 1, "business_rep": 30}),
    (6, "Multi-depot network", "Three depots in two regions.", {"registered": 1, "trucks": 10, "depots": 3, "depot_regions": 2, "business_rep": 50}),
    (7, "Major logistics enterprise", "Eight depots, fifty trucks, reputation 75.", {"registered": 1, "trucks": 50, "depots": 8, "business_rep": 75}),
]:
    STAGES.append({"id": sid, "criteria": crit,
                   "name_key": row(f"BIZ_STAGE_{sid}_NAME", en, "Business stage name (company dashboard)", "neutral", 32),
                   "desc_key": row(f"BIZ_STAGE_{sid}_DESC", desc, "Business stage description", "neutral", 90)})

# ----------------------------------------------------------------------------
# Drivers (business-economy §6)
# ----------------------------------------------------------------------------
NAMES = {
    # Generated person names are data (proper nouns), not UI text; Stage L
    # adds Devanagari forms (see the report).
    "given_m": ["Santosh", "Ganesh", "Rajesh", "Mahesh", "Vitthal", "Dnyaneshwar", "Balaji", "Sachin", "Prakash", "Dattatray",
                "Sunil", "Anil", "Ramesh", "Bharat", "Shivaji", "Tukaram", "Imran", "Salim", "Harpreet", "Gurmeet",
                "Rakesh", "Mukesh", "Nilesh", "Kiran", "Raju", "Mohan", "Prabhu", "Basavaraj", "Mallikarjun", "Ravi",
                "Jignesh", "Bhavesh", "Kantilal", "Ashok", "Yusuf", "Amol", "Vijay", "Suresh", "Narayan", "Pandurang"],
    "given_f": ["Sunita", "Lata", "Kavita", "Manisha", "Savita", "Rekha", "Asha", "Sangita", "Yogita", "Parveen",
                "Jaspreet", "Lakshmi", "Shobha", "Meena", "Rupali"],
    "family": ["Patil", "Jadhav", "Pawar", "Shinde", "More", "Kale", "Gaikwad", "Deshmukh", "Kulkarni", "Chavan",
               "Bhosale", "Mane", "Salunkhe", "Shaikh", "Pathan", "Sayyed", "Gill", "Sandhu", "Yadav", "Singh",
               "Reddy", "Naik", "Hiremath", "Patel", "Desai", "Solanki", "Rathod", "Wankhede", "Thakare", "Kamble"],
    "female_share": 0.08,
}

TRAITS = []
for tid, en, desc, eff in [
    ("cautious", "Cautious", "Slower, but rarely has an accident.", {"pace_mul": 0.95, "accident_mul": 0.6}),
    ("speed_lover", "Speed-lover", "Fast trips, more fuel and more accidents.", {"pace_mul": 1.06, "accident_mul": 1.5, "fuel_mul": 1.05}),
    ("family_home", "Family first", "Happier on routes that end near home.", {"home_morale_add": 1.0, "away_morale_add": -0.5}),
    ("night_owl", "Night owl", "Drives well at night.", {"night_accident_mul": 0.7}),
    ("mentor", "Mentor", "Other drivers learn faster with him in the company.", {"company_xp_mul": 1.05}),
    ("hot_headed", "Hot-headed", "Morale swings hard; may quarrel at gates.", {"morale_swing_mul": 1.6, "delay_mul": 1.2}),
    ("frugal", "Frugal", "Careful with diesel.", {"fuel_mul": 0.94}),
    ("mechanic_hands", "Good with spanners", "Fixes small breakdowns on the road.", {"roadside_time_mul": 0.6}),
]:
    TRAITS.append({"id": tid, "effects": eff,
                   "name_key": row(f"BIZ_TRAIT_{tid.upper()}", en, "Driver personality trait (HR screen)", "neutral", 24),
                   "desc_key": row(f"BIZ_TRAIT_{tid.upper()}_DESC", desc, "Driver trait tooltip", "neutral", 80)})

DRIVERS = {
    "level_max": 20,
    # Monthly salary band by level (₹18k–60k, [R8]); expectation = lerp.
    "salary_month_inr": [18000, 60000],
    "bhatta_per_trip_day_inr": 500,
    "start_morale": 70.0,
    "morale_quit_below": 15.0,
    "morale_quit_days": 5,
    "morale_raise_below": 35.0,
    "raise_step": 0.10,
    "notice_days_pay": 15,
    "probation_days": 14,
    "xp_per_km": 1.0,
    "xp_per_delivery": 120,
    "xp_curve": {"base": 600, "k": 180, "exp": 1.4},
    "skill_per_level": 0.025,
    "candidate_places": ["dharashiv", "solapur", "pune", "chakan", "bhiwandi", "nagpur", "chh_sambhajinagar", "hubballi", "surat", "gandhidham"],
    "candidates_per_place": 3,
    "candidate_refresh_days": 7,
    "candidate_level_range": [1, 9],
    "age_range": [22, 58],
    "fatigue_per_drive_h": 6.0,
    "fatigue_rest_per_h": 12.0,
    "morale_daily": {"base": 0.0, "salary_gap_per_10pct": 1.0, "idle_day": -0.3, "rest_house": 0.6, "trip_success": 1.5,
                      "trip_late": -2.0, "accident": -6.0, "warning": -8.0, "raise": 12.0, "over_capacity": -1.0},
}

POLICIES = []
for pid, en, desc, p in [
    ("legal", "Legal (8 h/day)", "Rest after 5 h of driving; 8 h a day. Slowest, safest, happiest drivers.",
     {"daily_h": 8.0, "cont_h": 5.0, "break_min": 30, "morale_day": 0.5, "risk_mul": 1.0, "rep_day": 0.02}),
    ("extended", "Extended (10 h/day)", "10 h a day. Faster, a bit riskier.",
     {"daily_h": 10.0, "cont_h": 5.0, "break_min": 30, "morale_day": -0.3, "risk_mul": 1.3, "rep_day": 0.0}),
    ("push", "Push (no limit)", "Drive until the job is done. More money until it isn't.",
     {"daily_h": 15.0, "cont_h": 8.0, "break_min": 15, "morale_day": -1.5, "risk_mul": 2.2, "rep_day": -0.05}),
]:
    POLICIES.append({"id": pid, **p,
                     "name_key": row(f"BIZ_POLICY_{pid.upper()}", en, "Company driving-hours policy", "neutral", 28),
                     "desc_key": row(f"BIZ_POLICY_{pid.upper()}_DESC", desc, "Driving-hours policy explanation", "neutral", 110)})

COURSES = []
for cid, en, desc, cost, days, eff in [
    ("defensive", "Defensive driving course", "Fewer accidents; better cargo care.", 12000, 3, {"skill_add": 0.06, "care_add": 0.08}),
    ("eco", "Eco-driving course", "Uses less diesel.", 9000, 2, {"fuel_eff_add": 0.08}),
    ("ghat", "Ghat driving course", "Safer and quicker on ghats.", 10000, 2, {"ghat_add": 0.15}),
    ("reefer", "Reefer certificate", "Allows cold-chain and pharma jobs.", 15000, 3, {"cert": "reefer"}),
    ("odc", "ODC certificate", "Allows over-dimensional cargo.", 22000, 4, {"cert": "odc"}),
    ("tanker", "Hazmat tanker certificate", "Allows tanker jobs.", 18000, 3, {"cert": "tanker"}),
]:
    COURSES.append({"id": cid, "cost_inr": cost, "days": days, "effects": eff,
                    "name_key": row(f"BIZ_COURSE_{cid.upper()}", en, "Driver training course", "neutral", 32),
                    "desc_key": row(f"BIZ_COURSE_{cid.upper()}_DESC", desc, "Training course effect", "neutral", 80)})

MANAGEMENT = {
    # Drivers you can manage without penalty: base + business attribute / 2
    # + Fleet Management. No hard cap (business-economy §5): each driver over
    # capacity slows every dispatch and costs morale.
    "base_capacity": 2,
    "per_business_point": 0.5,
    "over_capacity_delay_h": 0.75,
    # ...up to this much per dispatch (a swamped office is slow, not frozen).
    "over_capacity_delay_max_h": 6.0,
}

# ----------------------------------------------------------------------------
# Fleet macro simulation (business-economy §7)
# ----------------------------------------------------------------------------
FLEET = {
    "step_s": 600,
    "wear_every_steps": 6,
    "refuel_below": 0.25,
    "time_traffic_mul": 1.12,
    "fuel_traffic_mul": 1.06,
    "loading_wait_mul": 1.0,
    # Accident risk per 100,000 km at skill 0.5, sober, dry, flat (cal).
    "accident_per_100k_km": 2.5,
    "accident_skill_slope": 1.6,
    "accident_fatigue_mul": 2.5,
    "accident_rain_mul": 1.6,
    "accident_ghat_mul": 1.8,
    "accident_night_mul": 1.25,
    "accident_damage": [0.04, 0.25],
    "accident_cargo_damage": [0.02, 0.2],
    "accident_delay_h": [2.0, 10.0],
    "checkpoint_per_100_km": 0.15,
    "checkpoint_delay_min": [10, 30],
    "breakdown_delay_h": [1.5, 6.0],
    "roadside_cost_mul": 1.5,
    "puncture_delay_h": [0.5, 1.5],
    "puncture_cost_inr": 1200,
    "return_to_depot": True,
    "service_below_default": 0.4,
    "auto_dispatch_max_km": 450,
    # Each Fleet Management rank above 1 adds this to the dispatch radius; the
    # rules also look at boards in towns within auto_dispatch_board_km.
    "auto_dispatch_km_per_rank": 225,
    # The dispatch rules only take a job whose estimate × this fits the deadline.
    "dispatch_eta_margin": 1.04,
    # A truck idle this long with no feasible job (and no depot to return to,
    # or already there) deadheads to the board town within reposition_max_km
    # with the most jobs it can take - if it beats home by reposition_min_gain.
    "reposition_after_h": 12.0,
    "reposition_max_km": 300,
    "reposition_min_gain": 2,
    # Still stuck after this long (e.g. at a port whose outbound loads are
    # all long express runs): look as far as reposition_far_km.
    "reposition_far_after_h": 24.0,
    "reposition_far_km": 800,
    "auto_dispatch_board_km": 130,
    "promotion_radius_m": 900.0,
    # Rest per the hours policy: a break at a dhaba, a night at a Vishram
    # Ghar (Rs 112 per 8 h bed, business-economy §4) plus the driver's bhatta.
    "rest_h": 8.0,
    "rest_cost_inr": 112,
    "break_cost_inr": 60,
    "fatigue_rest_below": 75.0,
    # Planning estimate of service/repair spend per km (matches the measured
    # fleet maintenance after the Stage 5 wear retune).
    "wear_inr_per_km": {"lcv_s": 0.6, "lcv": 0.9, "icv": 1.4, "mcv": 1.8, "hcv": 2.2, "mav": 2.8, "tractor": 3.2},
    # Stage 6 (A1): running upkeep of a company truck per km - engine oil and
    # filter changes, greasing, tyre rotation/retreading, wheel alignment,
    # washing and the small running repairs a fleet manager books against
    # every km. The component wear model covers parts failing and periodic
    # servicing; this covers the consumables it does not, and brings fleet
    # maintenance to the design's 10-15 % of operating cost (business-economy
    # §8, rule of thumb). Tyres scale with axles, so heavier classes pay more.
    # The player's own truck pays these through workshop visits instead.
    "upkeep_inr_per_km": {"lcv_s": 1.1, "lcv": 1.5, "icv": 2.3, "mcv": 2.8, "hcv": 3.4, "mav": 4.2, "tractor": 4.8},
    # A careful driver (care 1.0) runs ~15 % cheaper than an average one
    # (0.5), a careless one (0.0) ~15 % dearer.
    "upkeep_care_slope": 0.3,
    # A depot workshop at the leg's start does the upkeep in-house at parts
    # cost: -8 % per workshop tier (1-3).
    "upkeep_workshop_disc_per_tier": 0.08,
    # A driver earns company reputation for clean deliveries.
    "rep_on_time": 0.15,
    "rep_late": -0.4,
    "rep_accident": -1.0,
    "rep_fire": -2.0,
    # Accidents damage these components (fractions drawn from accident_damage).
    "accident_components": ["body", "chassis", "suspension"],
    # Physical promotion: cap of promoted company trucks (traffic budget).
    "promotion_max": 6,
    # Outside-workshop tier used when no depot workshop is available.
    "outside_workshop_tier": 2,
    "history_limit": 60,
}

# ----------------------------------------------------------------------------
# Finance (business-economy §4, §9, §11)
# ----------------------------------------------------------------------------
FINANCE = {
    "insurance": {
        "comprehensive": {"premium_per_year": 0.025, "deductible": 0.10, "covers_own_damage": True,
                          "name_key": row("BIZ_INSURANCE_COMPREHENSIVE", "Comprehensive", "Vehicle insurance policy type", "neutral", 24)},
        "third_party": {"premium_flat_inr_year": 16000, "deductible": 1.0, "covers_own_damage": False,
                        "name_key": row("BIZ_INSURANCE_THIRD_PARTY", "Third party", "Vehicle insurance policy type", "neutral", 24)},
        "none": {"premium_flat_inr_year": 0, "deductible": 1.0, "covers_own_damage": False,
                 "name_key": row("BIZ_INSURANCE_NONE", "Uninsured", "No vehicle insurance", "neutral", 24)},
        "defensive_discount_per_rank": 0.05,
        "claims_loading": 0.15,
    },
    "loans": {
        # Stage 6 loan picker: amounts snap to step_inr between min_inr and the
        # limit; longer terms carry a small APR premium (term_apr_add_bp).
        "working_capital": {"apr_bp": 1500, "tenures": [6, 12, 18, 24], "term_apr_add_bp": {"6": 0, "12": 50, "18": 100, "24": 150},
                            "max_inr": 500000, "max_revenue_months": 2.0, "min_inr": 25000, "step_inr": 5000,
                            "name_key": row("BIZ_LOAN_WORKING_CAPITAL", "Working-capital loan", "Business loan type", "neutral", 32)},
        "depot": {"apr_bp": 1150, "tenures": [24, 36, 48, 60], "term_apr_add_bp": {"24": 0, "36": 50, "48": 100, "60": 150},
                  "ltv": 0.7, "min_inr": 100000, "step_inr": 25000,
                  "name_key": row("BIZ_LOAN_DEPOT", "Depot loan", "Business loan type", "neutral", 32)},
    },
    # Company debt cap: all loans (truck loans included) may not exceed this
    # share of total assets after the new loan.
    "max_debt_to_assets": 0.7,
    "tax": {"rate": 0.25, "period_months": 3},
    "restructure": {"tenure_add_months": 6, "apr_add_bp": 200},
    # Stage 6 follow-up: the bank's cash-credit (overdraft) line. Running
    # costs the owner cannot stop mid-trip (roadside and accident repairs,
    # fuel, tolls, wages, EMI auto-debits) are drawn on it instead of
    # pushing cash below zero; every rupee received sweeps it back first.
    # Limit: the larger of base_limit_inr and turnover_share (RBI Nayak
    # committee norm: 20 % of annual turnover for MSME working capital) of
    # the last 30 days' income annualised, capped at max_limit_inr. Interest
    # accrues daily on the amount drawn; the part over the limit pays
    # over_limit_add_bp more. After grace_days in a row over the limit the
    # bank converts the excess into a working-capital term loan
    # (term_months, apr_bp + conversion_add_bp): restructuring before any
    # asset is touched (business-economy §11).
    "overdraft": {"base_limit_inr": 50000, "turnover_share": 0.20, "max_limit_inr": 5000000,
                  "apr_bp": 1400, "over_limit_add_bp": 400, "grace_days": 7,
                  "term_months": 12, "conversion_add_bp": 300, "step_inr": 5000},
    # Bank recovery (business-economy §11): a forced sale fetches this share
    # of the dealer's trade-in price.
    "forced_sale_share": 0.85,
}

# ----------------------------------------------------------------------------
# Depots (business-economy §8; world-geography "10 purchasable depot plots")
# ----------------------------------------------------------------------------
DEPOTS = []
for did, place, en, price, lease in [
    ("solapur_midc", "solapur", "Solapur MIDC plot", 1800000, 22000),
    ("chakan", "chakan", "Chakan industrial plot", 3200000, 38000),
    ("bhiwandi", "bhiwandi", "Bhiwandi warehouse plot", 3800000, 45000),
    ("butibori", "butibori", "Butibori MIDC plot", 1600000, 20000),
    ("waluj", "chh_sambhajinagar", "Waluj MIDC plot", 2000000, 25000),
    ("nashik", "nashik", "Nashik Ambad plot", 2200000, 27000),
    ("hubballi", "hubballi", "Hubballi plot", 1500000, 19000),
    ("shamshabad", "hyderabad", "Shamshabad plot", 3000000, 36000),
    ("hazira", "hazira", "Hazira port plot", 2800000, 34000),
    ("gandhidham", "gandhidham", "Gandhidham plot", 2400000, 29000),
]:
    DEPOTS.append({"id": did, "place": place, "plot_price_inr": price, "lease_month_inr": lease,
                   "name_key": row(f"BIZ_DEPOT_{did.upper()}", en, "Depot plot name", "neutral", 32)})

MODULES = []
for mid, en, desc, levels in [
    ("parking", "Parking bays", "Trucks that can be based here; secure parking.",
     [{"value": 4, "cost_inr": 0, "upkeep_day_inr": 150}, {"value": 10, "cost_inr": 250000, "upkeep_day_inr": 300},
      {"value": 20, "cost_inr": 600000, "upkeep_day_inr": 550}, {"value": 40, "cost_inr": 1400000, "upkeep_day_inr": 1000}]),
    ("workshop", "Workshop", "In-house service at parts cost; tier sets what it can fix.",
     [{"value": 0, "cost_inr": 0, "upkeep_day_inr": 0}, {"value": 1, "cost_inr": 300000, "upkeep_day_inr": 700},
      {"value": 2, "cost_inr": 700000, "upkeep_day_inr": 1200}, {"value": 3, "cost_inr": 1500000, "upkeep_day_inr": 2000}]),
    ("fuel", "Fuel facility", "Bulk diesel at a discount.",
     [{"value": 0.0, "cost_inr": 0, "upkeep_day_inr": 0}, {"value": 0.03, "cost_inr": 400000, "upkeep_day_inr": 400},
      {"value": 0.05, "cost_inr": 900000, "upkeep_day_inr": 700}]),
    ("rest_house", "Driver rest house", "Full rest and better morale.",
     [{"value": 0, "cost_inr": 0, "upkeep_day_inr": 0}, {"value": 1, "cost_inr": 200000, "upkeep_day_inr": 300},
      {"value": 2, "cost_inr": 450000, "upkeep_day_inr": 500}, {"value": 3, "cost_inr": 900000, "upkeep_day_inr": 800}]),
    ("warehouse", "Warehouse", "Paid storage for local shippers (depot revenue).",
     [{"value": 0, "cost_inr": 0, "upkeep_day_inr": 0}, {"value": 200, "cost_inr": 500000, "upkeep_day_inr": 600},
      {"value": 500, "cost_inr": 1100000, "upkeep_day_inr": 1100}, {"value": 1200, "cost_inr": 2400000, "upkeep_day_inr": 2000}]),
    ("loading", "Loading equipment", "Faster loading for jobs from this town.",
     [{"value": 1.0, "cost_inr": 0, "upkeep_day_inr": 0}, {"value": 0.8, "cost_inr": 180000, "upkeep_day_inr": 200},
      {"value": 0.65, "cost_inr": 650000, "upkeep_day_inr": 450}, {"value": 0.5, "cost_inr": 1200000, "upkeep_day_inr": 700}]),
    ("dispatch", "Dispatch office", "Company contracts from this depot's region.",
     [{"value": 0, "cost_inr": 0, "upkeep_day_inr": 0}, {"value": 2, "cost_inr": 250000, "upkeep_day_inr": 500},
      {"value": 4, "cost_inr": 600000, "upkeep_day_inr": 900}]),
]:
    MODULES.append({"id": mid, "levels": levels,
                    "name_key": row(f"BIZ_MODULE_{mid.upper()}", en, "Depot module name", "neutral", 28),
                    "desc_key": row(f"BIZ_MODULE_{mid.upper()}_DESC", desc, "Depot module effect", "neutral", 90)})

DEPOT_RULES = {
    "staff_day_inr": 900,          # base: a watchman and a clerk
    "staff_per_module_level_inr": 250,
    "utilities_day_inr": 250,
    "home_regions": ["konkan", "desh", "marathwada", "vidarbha"],   # Maharashtra
    # Warehouse storage revenue: capacity (t) x utilisation x rate.
    "warehouse_rate_inr_t_day": 9,
    "warehouse_util_base": 0.45,
    "warehouse_util_per_industry": 0.06,
    "warehouse_util_max": 0.95,
    # Company contracts on a depot town's board (business-economy §8 "Dispatch
    # office: contracts originate from your depot"): a base number for any
    # depot plus more per dispatch-office level, from shippers within reach.
    # Their pay premium is the "company" contract tag (career data).
    "company_contracts_base": 2,
    "company_contracts_per_dispatch_level": 6,
    "company_contract_reach_km": 200,
    "service_parts_share": 0.55,
}

KEY_ACCOUNTS = {
    "min_customer_rep": 40.0,
    "rate_mul": 1.15,
    "per_board": 1,
}


def main() -> int:
    data = {
        "_comment": "Generated by tools/business/gen_business_data.py from docs/design/business-economy.md. Numbers are (cal).",
        "version": 1,
        "company": COMPANY,
        "stages": STAGES,
        "names": NAMES,
        "traits": TRAITS,
        "drivers": DRIVERS,
        "policies": POLICIES,
        "courses": COURSES,
        "management": MANAGEMENT,
        "fleet": FLEET,
        "finance": FINANCE,
        "depots": DEPOTS,
        "modules": MODULES,
        "depot_rules": DEPOT_RULES,
        "key_accounts": KEY_ACCOUNTS,
    }
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / "business.json").write_text(json.dumps(data, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
    a, u = upsert(ROWS)
    print(f"business.json written; MasterText: {a} added, {u} updated")
    return 0


if __name__ == "__main__":
    sys.exit(main())
