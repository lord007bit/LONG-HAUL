#!/usr/bin/env python3
"""Generates game/Data/Career/*.json (Stage 4 RPG & contract systems) and the
English rows for every key the data uses (MasterText.csv upsert).

Sources: docs/design/rpg-progression.md (attributes, backgrounds, XP, levels,
five skill trees, specialisations, reputation, achievements, fatigue),
contracts-cargo.md (contract types, pricing, scoring, lifecycle),
business-economy.md (industries, seasonality, diesel, cost model) and
story-characters.md (Chapter 1 quest-engine core). All numbers are (cal):
the Monte-Carlo balance runner (tools/balance) tunes them.

Deterministic: the same script always writes byte-identical files.
    python3 tools/career/gen_career_data.py
"""
from __future__ import annotations

# Stage 5 income-band correction (Stage 4 balance median 822,506 paise/day
# was above the 300k-800k Ch1 band centre; target ~650-750k).
FREIGHT_SCALE = 0.68

import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "game" / "Data" / "Career"
sys.path.insert(0, str(ROOT / "tools" / "loc"))
from upsert_rows import upsert  # noqa: E402

ROWS: list[tuple] = []


def row(key: str, en: str, ctx: str, tone: str = "neutral", max_len: int = 40, note: str = "") -> str:
    ROWS.append((key, en, ctx, tone, max_len, note))
    return key


def dump(name: str, data: dict) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / name).write_text(json.dumps(data, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")


# ----------------------------------------------------------------------------
# Progression: attributes, backgrounds, XP, levels, reputation, fatigue
# ----------------------------------------------------------------------------

ATTRS = [
    ("driving", "Driving", "Fewer fatigue control errors; driving aids at 3, 5 and 7."),
    ("endurance", "Endurance", "Slower fatigue, less heat penalty, better rest."),
    ("logistics", "Logistics", "More job offers, wider phone board, better cargo securing."),
    ("negotiation", "Negotiation", "Wider counter-offers, better dealer and loan terms, faster trust."),
    ("mechanical", "Mechanical knowledge", "Better inspections and DIY repairs, earlier failure warnings."),
    ("business", "Business management", "Larger management capacity, lower admin cost."),
]
attributes = []
for aid, name, desc in ATTRS:
    attributes.append({"id": aid, "name_key": row(f"RPG_ATTR_{aid.upper()}", name, "Attribute name", max_len=24),
                       "desc_key": row(f"RPG_ATTR_{aid.upper()}_DESC", desc, "Attribute tooltip", max_len=90)})

BACKGROUNDS = [
    ("khalasi", "Khalasi se Driver", "Years as a khalasi (helper) on a long-haul truck before getting a licence.",
     [3, 3, 1, 1, 3, 1], {"puncture_time_mul": 0.75, "mentor_known": 1},
     "Puncture changes 25 % faster; Anwar, your mentor, services your truck 10 % cheaper."),
    ("shetkari", "Shetkari Kutumb", "Grew up on a Marathwada farm; knows the mandis and the traders.",
     [2, 3, 2, 2, 2, 1], {"mandi_pay_mul": 1.05, "extra_contact": 1},
     "Better offers at APMC mandis; one extra customer contact."),
    ("commerce", "Commerce graduate", "B.Com from a Latur college, then a job at a transport office.",
     [1, 1, 3, 2, 2, 3], {"aid_exact_estimates": 1, "loan_apr_add_bp": -50},
     "Exact route cost estimates from the start; slightly better loan terms."),
]
backgrounds = []
for bid, name, story, pts, perk, perk_text in BACKGROUNDS:
    backgrounds.append({
        "id": bid, "name_key": row(f"RPG_BG_{bid.upper()}_NAME", name, "Background name", max_len=28),
        "desc_key": row(f"RPG_BG_{bid.upper()}_DESC", story, "Background story line", max_len=110),
        "perk_key": row(f"RPG_BG_{bid.upper()}_PERK", perk_text, "Background starting perk", max_len=90),
        "attributes": dict(zip([a[0] for a in ATTRS], pts)), "perk": perk})

REP_TIERS = [(0, "NAYA", "Naya (new)"), (20, "BHAROSEMAND", "Bharosemand (reliable)"), (40, "ANUBHAVI", "Anubhavi (experienced)"),
             (60, "USTAD", "Ustad (master)"), (80, "LEGEND", "Legend")]

progression = {
    "_comment": "RPG progression (rpg-progression.md sections 2-5, 7, 9). Values (cal), tuned by tools/balance.",
    "version": 1,
    "attributes": attributes,
    "attribute_max": 10,
    "attribute_point_every_levels": 2,
    "skill_points_per_level": 1,
    "backgrounds": backgrounds,
    "default_background": "khalasi",
    "xp": {
        "curve": {"base": 1700, "k": 255, "exp": 1.5, "soft_cap": 50},
        "delivery_base": 15, "delivery_per_km": 1.6,
        "quality_min": 0.5, "quality_max": 1.5,
        "bonus_first_customer": 150,
        "bonus_night": 0.10, "bonus_rain": 0.15, "bonus_ghat": 0.10, "bonus_zero_damage": 0.10, "bonus_early": 0.05,
        "explore_new_town": 100, "explore_region_first": 500, "explore_new_business": 60,
        "diy_repair": 40, "negotiation_success": 30,
        "repeat_window_days": 2, "repeat_factor": 0.9,
    },
    "contract_tier_levels": [1, 6, 15, 25, 35],
    "contract_tier_reputation": [0, 15, 35, 55, 75],
    "specialisation_levels": [15, 30],
    "reputation": {
        "start_professional": 10, "baseline_professional": 10, "decay_per_day": 0.01,
        "customer_decay_per_day": 0.02, "regional_decay_per_day": 0.005,
        "tiers": [{"min": m, "key": row(f"RPG_REP_TIER_{k}", en, "Professional reputation tier", max_len=24)} for m, k, en in REP_TIERS],
        "deltas": {"on_time": 2, "late": -3, "damaged": -2, "failed": -8, "cancelled": -3, "fine": -3,
                   "customer_success": 5, "customer_late": -6, "customer_failed": -12, "customer_cancelled": -10,
                   "regional_success": 2, "regional_failed": -3},
        "recurring_min": 30, "exclusive_min": 60, "trusted_min": 60,
    },
    "fatigue": {
        "gain_per_hour": 8.0, "night_mul": 1.35, "deep_night_mul": 1.6, "heat_mul": 1.25,
        "endurance_per_point": 0.04, "heat_endurance_per_point": 0.08, "rest_endurance_per_point": 0.05,
        "warn": 70.0, "severe": 80.0, "microsleep": 92.0, "advise_continuous_h": 5.0, "advise_daily_h": 8.0,
        "rests": {
            "tea": {"minutes": 15, "cost_inr": 30, "recover": 8.0, "key": row("RPG_REST_TEA", "Tea break (15 min)", "Rest option", max_len=28)},
            "meal": {"minutes": 60, "cost_inr": 180, "recover": 22.0, "key": row("RPG_REST_MEAL", "Dhaba meal (1 h)", "Rest option", max_len=28)},
            "sleep_bed": {"minutes": 480, "cost_inr": 112, "recover": 100.0, "key": row("RPG_REST_SLEEP_BED", "Sleep in a bed (8 h)", "Rest option", max_len=28)},
            "sleep_cab": {"minutes": 480, "cost_inr": 0, "recover": 70.0, "key": row("RPG_REST_SLEEP_CAB", "Sleep in the cab (8 h)", "Rest option", max_len=28)},
        },
    },
}

# Achievements (rpg-progression section 8): Stage 4 set, data-driven by profile stats.
ACH = [
    ("pehla_safar", "Pehla Safar", "Complete your first delivery.", "deliveries", 1, 100),
    ("deliveries_10", "Regular on the Road", "Complete 10 deliveries.", "deliveries", 10, 600),
    ("deliveries_50", "Fifty Loads", "Complete 50 deliveries.", "deliveries", 50, 1500),
    ("deliveries_100", "Century of Loads", "Complete 100 deliveries.", "deliveries", 100, 2500),
    ("km_1000", "First Thousand", "Deliver over 1,000 km in total.", "econ_km", 1000, 300),
    ("km_10000", "Ten Thousand Kilometres", "Deliver over 10,000 km in total.", "econ_km", 10000, 1000),
    ("km_100000", "Lakh Kilometre Club", "Deliver over 1,00,000 km in total.", "econ_km", 100000, 2500),
    ("tonnes_100", "Hundred Tonnes", "Deliver 100 tonnes of cargo.", "tonnes", 100, 500),
    ("tonnes_1000", "Thousand Tonnes", "Deliver 1,000 tonnes of cargo.", "tonnes", 1000, 1500),
    ("damage_free_10", "Gentle Hands", "Ten deliveries in a row without cargo damage.", "damage_free_streak_best", 10, 800),
    ("on_time_25", "Like Clockwork", "Deliver 25 loads on time.", "on_time", 25, 800),
    ("regions_3", "Beyond Marathwada", "Deliver into 3 regions.", "regions_delivered", 3, 600),
    ("regions_6", "Many Indias, One Road", "Deliver into all 6 regions.", "regions_delivered", 6, 2000),
    ("kasara_climber", "Kasara Climber", "Deliver a near-full load over a ghat without brake fade.", "ghat_full_clean", 1, 1000),
    ("monsoon_veteran", "Monsoon Veteran", "Complete 50 deliveries in the rain.", "rain_deliveries", 50, 2000),
    ("night_owl", "Night Owl", "Complete 20 deliveries at night.", "night_deliveries", 20, 1200),
    ("cargo_classes", "Jack of All Loads", "Deliver every cargo class.", "cargo_classes", 6, 1500),
    ("diy_10", "Spanner in the Cab", "Do 10 DIY repairs.", "diy_repairs", 10, 800),
    ("level_10", "Anubhav", "Reach level 10.", "level", 10, 0),
    ("level_25", "Seasoned Hand", "Reach level 25.", "level", 25, 0),
    ("thali_trail", "Thali Trail", "Eat a dhaba meal in every region.", "meal_regions", 6, 1000),
    ("trusted_customer", "A Name They Trust", "Reach trusted standing with a customer.", "trusted_customers", 1, 800),
    ("loan_free", "Free and Clear", "Pay off a truck loan.", "loans_closed", 1, 1500),
    ("long_haul_1000", "Thousand-Kilometre Run", "Complete a single delivery of 1,000 km or more.", "longest_delivery_km", 1000, 1200),
]
progression["achievements"] = [{"id": a, "title_key": row(f"ACH_{a.upper()}_TITLE", t, "Achievement title", max_len=32),
                                 "desc_key": row(f"ACH_{a.upper()}_DESC", d, "Achievement description", max_len=80),
                                 "stat": s, "target": n, "xp": x} for a, t, d, s, n, x in ACH]

# ----------------------------------------------------------------------------
# Skill trees (rpg-progression section 6). Effect ids: *_mul multiply, *_add
# sum, aid_/unlock_/cert_/option_ flags. "stage" = where the gameplay consumer
# lives (4 = this stage, 5 = business stage; value tested and shown now).
# ----------------------------------------------------------------------------

TREES = [("driver", "Professional Driver"), ("heavy", "Heavy Transport Specialist"), ("logistics", "Logistics Specialist"),
         ("mechanic", "Mechanic"), ("entrepreneur", "Entrepreneur")]
TIER_GATES = {1: {"level": 1, "tree_points": 0}, 2: {"level": 5, "tree_points": 3}, 3: {"level": 12, "tree_points": 8}}

# (tree, id, name, desc, ranks, tier, attr_min, effects{id: [per rank]}, stage)
NODES = [
    ("driver", "smooth_operator", "Smooth Operator", "Gentler handling: less cargo damage from jerks; smoothness meter.", 3, 1, {},
     {"cargo_damage_mul": [0.85, 0.70, 0.55], "aid_smoothness": [1, 1, 1]}, 4),
    ("driver", "eco_driving", "Eco Driving", "Eco coach on the tachometer and fuel-saving habits.", 3, 1, {},
     {"fuel_mul": [0.97, 0.94, 0.91], "aid_eco_band": [1, 1, 1]}, 4),
    ("driver", "brake_master", "Brake Master", "Brake temperature gauge; exhaust-brake blending; less brake wear.", 3, 1, {},
     {"aid_brake_gauge": [1, 1, 1], "option_exhaust_blend": [0, 1, 1], "brake_wear_mul": [1.0, 1.0, 0.85]}, 4),
    ("driver", "cornering", "Cornering", "Rollover-margin indicator, then off-tracking guide lines.", 2, 2, {},
     {"aid_rollover": [1, 1], "aid_offtrack": [0, 1]}, 4),
    ("driver", "reverse_park", "Reverse and Park", "Reversing trajectory; docking bonus; precision-dock clients.", 3, 2, {},
     {"aid_reverse_path": [1, 1, 1], "dock_bonus_add": [0.0, 0.05, 0.05], "unlock_precision_dock": [0, 0, 1]}, 4),
    ("driver", "rough_roads", "Rough Roads", "Better line choice on bad roads; ghat endorsement.", 2, 2, {},
     {"rough_wear_mul": [0.8, 0.8], "cert_ghat": [0, 1]}, 4),
    ("driver", "defensive", "Defensive Driving", "Cues for cut-ins and hazards; lower cargo insurance premium.", 2, 2, {},
     {"aid_hazard_cues": [1, 1], "insurance_mul": [1.0, 0.92]}, 4),
    ("driver", "long_haul", "Long Haul", "45 min more safe driving, less night fatigue, legend contracts.", 1, 3, {},
     {"safe_drive_add_min": [45], "night_fatigue_mul": [0.8], "unlock_legend": [1]}, 4),

    ("heavy", "heavy_loads", "Heavy Loads", "Contracts over 25 t; heavier blocks secured better.", 2, 1, {"driving": 2},
     {"unlock_heavy": [1, 1], "securing_mul": [1.1, 1.2]}, 4),
    ("heavy", "trailer_handling", "Trailer Handling", "Coupling alignment guide; tractor-trailer certification.", 2, 1, {"driving": 3},
     {"aid_coupling": [1, 1], "cert_tractor_trailer": [0, 1]}, 4),
    ("heavy", "multi_axle", "Multi-Axle Mastery", "Lift-axle tyre saving; 14- and 16-wheeler contracts.", 2, 2, {},
     {"lift_tyre_wear_mul": [0.85, 0.85], "unlock_mav": [0, 1]}, 4),
    ("heavy", "load_stability", "Load Stability", "Slosh and load-shift indicator; tanker contracts.", 2, 2, {},
     {"aid_slosh": [1, 1], "unlock_tanker": [0, 1]}, 4),
    ("heavy", "difficult_terrain", "Difficult Terrain", "Diff-lock advisor; quarry and mine contracts.", 2, 2, {},
     {"aid_diff_lock": [1, 1], "unlock_mine": [0, 1]}, 4),
    ("heavy", "oversized", "Oversized Cargo", "Route envelope planner; ODC certification.", 2, 2, {},
     {"aid_route_envelope": [1, 1], "cert_odc": [0, 1]}, 4),
    ("heavy", "specialized", "Specialized Transport", "Project cargo on modular trailers.", 1, 3, {},
     {"unlock_project_cargo": [1]}, 4),

    ("logistics", "route_planning", "Route Planning", "Planner modes; exact toll and fuel estimates.", 2, 1, {},
     {"aid_planner_modes": [1, 2], "aid_exact_estimates": [0, 1]}, 4),
    ("logistics", "cargo_scheduling", "Cargo Scheduling", "Two contracts at once; return-load suggestions.", 2, 1, {},
     {"max_active_add": [1, 1], "aid_return_loads": [0, 1]}, 4),
    ("logistics", "contract_negotiation", "Contract Negotiation", "Counter-offer on rate.", 3, 1, {},
     {"negotiation_window_add": [0.05, 0.10, 0.15]}, 4),
    ("logistics", "multi_stop", "Multi-Stop Deliveries", "Multi-drop distribution contracts.", 2, 2, {"logistics": 4},
     {"max_drops_add": [2, 5], "unlock_free_order": [0, 1]}, 4),
    ("logistics", "time_critical", "Time-Critical Freight", "Express contracts; one deadline extension per contract.", 2, 2, {"logistics": 6},
     {"unlock_express": [1, 1], "extensions_add": [0, 1]}, 4),
    ("logistics", "logistics_optimization", "Logistics Optimization", "Part-load offers; fleet empty km lower.", 2, 2, {},
     {"unlock_part_load": [1, 1], "fleet_empty_km_mul": [0.9, 0.8]}, 4),
    ("logistics", "customer_management", "Customer Management", "Two more recurring slots; trust decays half as fast.", 1, 3, {},
     {"recurring_slots_add": [2], "rel_decay_mul": [0.5]}, 4),

    ("mechanic", "engine_knowledge", "Engine Knowledge", "Engine diagnostics; DIY oil service (parts only).", 2, 1, {},
     {"aid_engine_diag": [1, 1], "unlock_diy_service": [0, 1]}, 4),
    ("mechanic", "tyre_care", "Tyre Care", "Tyre wear lower; puncture change twice as fast.", 2, 1, {},
     {"tyre_wear_mul": [0.9, 0.8], "puncture_time_mul": [0.5, 0.5]}, 4),
    ("mechanic", "repair_proficiency", "Repair Proficiency", "DIY repair of components; faster repairs.", 3, 1, {"mechanical": 2},
     {"diy_level_add": [1, 2, 3], "diy_time_mul": [1.0, 0.85, 0.7]}, 4),
    ("mechanic", "troubleshooting", "Troubleshooting", "Spots workshop misdiagnosis and upsells.", 2, 2, {"mechanical": 4},
     {"aid_detect_misdiagnosis": [1, 1], "misdiagnosis_mul": [1.0, 0.5]}, 4),
    ("mechanic", "maintenance_planning", "Maintenance Planning", "Predictive service calendar; cheaper full service.", 2, 2, {},
     {"aid_service_calendar": [1, 1], "service_cost_mul": [1.0, 0.9]}, 4),
    ("mechanic", "component_longevity", "Component Longevity", "Care habits: every component wears slower.", 2, 2, {},
     {"wear_mul": [0.95, 0.90]}, 4),
    ("mechanic", "roadside_rescue", "Roadside Rescue", "Temporary fixes (air leak, leaf clamp, hose) to limp home.", 1, 3, {},
     {"unlock_roadside_fix": [1]}, 4),

    ("entrepreneur", "recruitment", "Recruitment", "More driver candidates; reveal hidden traits.", 2, 1, {},
     {"candidates_add": [1, 2], "aid_reveal_traits": [0, 1]}, 5),
    ("entrepreneur", "business_negotiation", "Business Negotiation", "Better loan rates and new-truck discounts.", 2, 1, {"negotiation": 2},
     {"loan_apr_add_bp": [-50, -100], "new_truck_price_mul": [0.98, 0.96]}, 4),
    ("entrepreneur", "financial_planning", "Financial Planning", "Cash-flow forecast; no loan processing fee.", 2, 1, {},
     {"aid_cashflow": [1, 1], "processing_fee_mul": [1.0, 0.0]}, 4),
    ("entrepreneur", "driver_training", "Driver Training", "Training courses cheaper and faster.", 2, 2, {},
     {"training_cost_mul": [0.85, 0.7]}, 5),
    ("entrepreneur", "fleet_management", "Fleet Management", "Management capacity up; dispatch rules.", 3, 2, {"business": 3},
     {"management_capacity_add": [2, 4, 6]}, 5),
    ("entrepreneur", "depot_management", "Depot Management", "Depot modules cheaper; more depot capacity.", 2, 2, {},
     {"depot_cost_mul": [0.9, 0.8], "depot_capacity_mul": [1.1, 1.2]}, 5),
    ("entrepreneur", "company_expansion", "Company Expansion", "Open depots in new regions.", 1, 2, {},
     {"unlock_depot_regions": [1]}, 5),
    ("entrepreneur", "commercial_relationships", "Commercial Relationships", "Key-account clients and tender bidding.", 1, 3, {},
     {"unlock_key_accounts": [1]}, 5),
]

# Effect descriptions (tooltip lines). {value} is rendered by SkillViews.
EFFECT_TEXT = {
    "cargo_damage_mul": "Cargo damage {value}", "aid_smoothness": "Smoothness meter on the HUD",
    "fuel_mul": "Fuel use {value}", "aid_eco_band": "Eco band on the tachometer",
    "aid_brake_gauge": "Brake temperature gauge", "option_exhaust_blend": "Exhaust brake blends in automatically",
    "brake_wear_mul": "Brake wear {value}", "aid_rollover": "Rollover-margin indicator", "aid_offtrack": "Off-tracking guide lines",
    "aid_reverse_path": "Reversing trajectory overlay", "dock_bonus_add": "Docking bonus {value}",
    "unlock_precision_dock": "Precision-dock premium clients", "rough_wear_mul": "Wear on rough roads {value}",
    "cert_ghat": "Ghat endorsement (heavy ghat contracts)", "aid_hazard_cues": "Cut-in and hazard cues",
    "insurance_mul": "Cargo insurance premium {value}", "safe_drive_add_min": "Safe continuous driving {value} min",
    "night_fatigue_mul": "Night fatigue {value}", "unlock_legend": "Legend contracts over 1,000 km",
    "unlock_heavy": "Contracts over 25 t", "securing_mul": "Cargo securing rating {value}",
    "aid_coupling": "Coupling alignment guide", "cert_tractor_trailer": "Tractor-trailer certification",
    "lift_tyre_wear_mul": "Tyre wear with a lifted axle {value}", "unlock_mav": "14- and 16-wheeler contracts",
    "aid_slosh": "Slosh and load-shift indicator", "unlock_tanker": "Tanker contracts",
    "aid_diff_lock": "Diff-lock advisor", "unlock_mine": "Quarry and mine contracts",
    "aid_route_envelope": "Route envelope planner (avoids hairpin ghats)", "cert_odc": "ODC certification",
    "unlock_project_cargo": "Project cargo contracts", "aid_planner_modes": "Route planner modes (rank 1 shortest, rank 2 cheapest)",
    "aid_exact_estimates": "Exact toll and fuel estimates", "max_active_add": "Concurrent contracts {value}",
    "aid_return_loads": "Return-load suggestions", "negotiation_window_add": "Counter-offer window {value}",
    "max_drops_add": "Extra drops per contract {value}", "unlock_free_order": "Drops in any order",
    "unlock_express": "Express contracts", "extensions_add": "Deadline extensions per contract {value}",
    "unlock_part_load": "Part-load offers", "fleet_empty_km_mul": "Fleet empty kilometres {value} (business stage)",
    "recurring_slots_add": "Recurring contract slots {value}", "rel_decay_mul": "Customer trust decay {value}",
    "aid_engine_diag": "Engine diagnostics (DIY inspection)", "unlock_diy_service": "DIY oil service, parts only",
    "tyre_wear_mul": "Tyre wear {value}", "puncture_time_mul": "Puncture change time {value}",
    "diy_level_add": "DIY repair level {value}", "diy_time_mul": "DIY repair time {value}",
    "aid_detect_misdiagnosis": "Flags suspected workshop misdiagnosis", "misdiagnosis_mul": "Workshop misdiagnosis chance {value}",
    "aid_service_calendar": "Predictive maintenance calendar", "service_cost_mul": "Full-service cost {value}",
    "wear_mul": "Wear on every component {value}", "unlock_roadside_fix": "Roadside temporary fixes",
    "candidates_add": "Driver candidates {value} (business stage)", "aid_reveal_traits": "Reveals hidden traits (business stage)",
    "loan_apr_add_bp": "Truck loan rate {value}", "new_truck_price_mul": "New-truck price {value}",
    "aid_cashflow": "Cash-flow forecast", "processing_fee_mul": "Loan processing fee {value}",
    "training_cost_mul": "Training cost {value} (business stage)", "management_capacity_add": "Management capacity {value} (business stage)",
    "depot_cost_mul": "Depot module cost {value} (business stage)", "depot_capacity_mul": "Depot capacity {value} (business stage)",
    "unlock_depot_regions": "Depots in new regions (business stage)", "unlock_key_accounts": "Key accounts and tenders (business stage)",
    # Specialisations and backgrounds.
    "ghat_pay_mul": "Ghat contract pay {value}", "aid_fade_early": "Earlier brake-fade warning",
    "reefer_tolerance_add": "Reefer temperature tolerance {value} °C", "unlock_pharma": "Pharma clients",
    "odc_loading_mul": "ODC permit and loading time {value}", "diy_quality_add": "DIY repair quality {value}",
    "depot_workshop_tier_add": "Depot workshop tier {value} (business stage)", "fleet_route_eff_mul": "Fleet route efficiency {value} (business stage)",
    "agri_season_pay_mul": "In-season agricultural pay {value}", "mandi_pay_mul": "APMC mandi pay {value}",
    "mentor_known": "Mentor's discount: full service 10 % cheaper", "extra_contact": "One extra customer contact",
}
for eid, en in EFFECT_TEXT.items():
    row(f"RPG_EFFECT_{eid.upper()}", en, "Skill effect line in a tooltip; {value} is a signed percentage or number", max_len=70)

skills_nodes = []
tree_entries = []
for tid, tname in TREES:
    tree_entries.append({"id": tid, "name_key": row(f"RPG_TREE_{tid.upper()}", tname, "Skill tree name", max_len=30)})
per_tier: dict[tuple[str, int], int] = {}
for tree, nid, name, desc, ranks, tier, amin, effects, stage in NODES:
    for eid, vals in effects.items():
        assert len(vals) == ranks, (nid, eid)
        assert eid in EFFECT_TEXT, eid
    i = per_tier.get((tree, tier), 0)
    per_tier[(tree, tier)] = i + 1
    skills_nodes.append({
        "id": nid, "tree": tree, "ranks": ranks, "tier": tier, "attr_min": amin, "stage": stage,
        "name_key": row(f"RPG_SKILL_{nid.upper()}", name, "Skill node name", max_len=28),
        "desc_key": row(f"RPG_SKILL_{nid.upper()}_DESC", desc, "Skill node description", max_len=90),
        "pos": [24 + 250 * (tier - 1), 20 + 96 * i], "effects": effects})

SPECS = [
    ("ghat_ustad", "driver", "Ghat Ustad", "Ghat contracts pay 12 % more; brake fade warns earlier.", {"ghat_pay_mul": 1.12, "aid_fade_early": 1}, 4),
    ("cold_chain", "logistics", "Cold-Chain Expert", "Wider reefer tolerance; pharma clients.", {"reefer_tolerance_add": 2.0, "unlock_pharma": 1}, 4),
    ("project_cargo", "heavy", "Project Cargo Haulier", "ODC permits and loading take half the time.", {"odc_loading_mul": 0.5}, 4),
    ("master_mechanic", "mechanic", "Master Mechanic", "Better DIY work; depot workshops gain a tier.", {"diy_quality_add": 0.05, "depot_workshop_tier_add": 1}, 4),
    ("fleet_strategist", "entrepreneur", "Fleet Strategist", "AI drivers plan better routes.", {"fleet_route_eff_mul": 0.95}, 5),
    ("mandi_network", "logistics", "Mandi Network", "In-season agricultural loads pay 10 % more.", {"agri_season_pay_mul": 1.10}, 4),
]
specialisations = [{"id": s, "tree": t, "tree_points": 8, "stage": st,
                    "name_key": row(f"RPG_SPEC_{s.upper()}", n, "Specialisation title", max_len=30),
                    "desc_key": row(f"RPG_SPEC_{s.upper()}_DESC", d, "Specialisation perk", max_len=90),
                    "effects": e} for s, t, n, d, e, st in SPECS]

dump("skills.json", {
    "_comment": "Five skill trees (rpg-progression section 6) and specialisations (6.6). Effect ids ending _mul multiply, _add sum, aid_/unlock_/cert_/option_ are flags. stage = the stage whose gameplay consumes the effect (5 = business; the value is still computed, tested and shown). Values (cal).",
    "version": 1, "trees": tree_entries, "tier_gates": {str(k): v for k, v in TIER_GATES.items()},
    "nodes": skills_nodes, "specialisations": specialisations})
dump("progression.json", progression)

# ----------------------------------------------------------------------------
# Economy: industries (one per freight site / transport nagar), seasonality,
# diesel prices and the fuel index, freight rates and truck floors.
# ----------------------------------------------------------------------------

SEASONS = {  # month (1-12) multipliers; missing months = 1.0
    "sugarcane": {m: (1.0 if m in (10, 11, 12, 1, 2, 3) else 0.0) for m in range(1, 13)},
    "jaggery": {m: (1.3 if m in (11, 12, 1, 2, 3, 4) else 0.5) for m in range(1, 13)},
    "soybean": {m: (1.6 if m in (10, 11, 12) else 0.5) for m in range(1, 13)},
    "cotton_bales": {m: (1.5 if m in (10, 11, 12, 1) else 0.6) for m in range(1, 13)},
    "onions": {m: (1.3 if m in (11, 12, 1, 2, 3, 4, 5) else 0.6) for m in range(1, 13)},
    "grapes": {m: (1.0 if m in (2, 3, 4) else 0.0) for m in range(1, 13)},
    "tur": {m: (1.5 if m in (12, 1, 2) else 0.6) for m in range(1, 13)},
    "cement": {m: (0.6 if m in (6, 7, 8, 9) else 1.0) for m in range(1, 13)},
    "fmcg_pallets": {m: (1.4 if m in (10, 11) else 1.0) for m in range(1, 13)},
}
AGRI = ["soybean", "tur", "onions", "grapes", "cotton_bales", "sugarcane", "grain_bags", "jaggery"]

# site id -> (name_key, place, tags, outputs {cargo: t/day}, inputs {cargo: t/day})
SITES = [
    ("jnpa_gate", "MAP_SITE_JNPA_GATE", "jnpa", ["port"], {"machinery": 30, "electronics": 18, "steel_coil": 40, "edible_oil": 30, "transformer": 2, "boiler_drum": 2},
     {"cotton_bales": 30, "onions": 25, "auto_parts": 20, "textiles": 20, "sugar_bags": 25, "grapes": 15, "cars": 10}),
    ("mundra_gate", "MAP_SITE_MUNDRA_GATE", "mundra", ["port"], {"edible_oil": 40, "coal": 60, "steel_coil": 30, "machinery": 15},
     {"cotton_bales": 25, "ceramic_tiles": 25, "salt": 20, "wind_blade": 2}),
    ("kandla_gate", "MAP_SITE_KANDLA_GATE", "kandla", ["port"], {"edible_oil": 35, "coal": 40, "salt": 60},
     {"grain_bags": 30, "sugar_bags": 15}),
    ("hazira_gate", "MAP_SITE_HAZIRA_GATE", "hazira", ["port"], {"steel_coil": 50, "glass": 15, "chemical_drums": 20, "transformer": 2, "wind_blade": 2},
     {"textiles": 20, "salt": 20, "ceramic_tiles": 15}),
    ("dharashiv_sugar", "MAP_SITE_DHARASHIV_SUGAR", "dharashiv", ["factory", "agri"], {"sugar_bags": 40, "jaggery": 10},
     {"sugarcane": 120, "coal": 10}),
    ("dharashiv_midc", "MAP_SITE_DHARASHIV_MIDC", "dharashiv", ["factory"], {"auto_parts": 10, "fmcg_pallets": 12},
     {"steel_rebar": 12, "cement": 15, "chemical_drums": 5}),
    ("tuljapur_mandi", "MAP_SITE_TULJAPUR_MANDI", "tuljapur", ["mandi", "agri"], {"soybean": 50, "tur": 25, "onions": 25, "sugarcane": 60, "grain_bags": 20},
     {"fmcg_pallets": 10}),
    ("latur_dal_mill", "MAP_SITE_LATUR_DAL_MILL", "latur", ["factory", "agri"], {"grain_bags": 35},
     {"tur": 30, "soybean": 30}),
    ("solapur_textile", "MAP_SITE_SOLAPUR_TEXTILE", "solapur", ["factory"], {"textiles": 25},
     {"cotton_bales": 30, "chemical_drums": 4}),
    ("lasalgaon_apmc", "MAP_SITE_LASALGAON_APMC", "lasalgaon", ["mandi", "agri"], {"onions": 80, "grapes": 15},
     {"fmcg_pallets": 8}),
    ("chakan_auto", "MAP_SITE_CHAKAN_AUTO", "chakan", ["factory"], {"cars": 20, "auto_parts": 30},
     {"steel_coil": 30, "machinery": 10, "glass": 8}),
    ("butibori_midc", "MAP_SITE_BUTIBORI_MIDC", "butibori", ["factory"], {"steel_rebar": 30, "fmcg_pallets": 15},
     {"coal": 30, "steel_coil": 20, "transformer": 1}),
    ("chandrapur_coal", "MAP_SITE_CHANDRAPUR_COAL", "chandrapur", ["mine"], {"coal": 150, "fly_ash": 40, "limestone": 60},
     {"machinery": 6, "boiler_drum": 1}),
    ("wadi_cement", "MAP_SITE_WADI_CEMENT", "wadi", ["factory", "mine"], {"cement": 90, "aggregate": 60},
     {"coal": 40, "limestone": 50, "fly_ash": 30}),
    ("morbi_ceramics", "MAP_SITE_MORBI_CERAMICS", "morbi", ["factory"], {"ceramic_tiles": 60},
     {"coal": 25, "sand": 30}),
    ("ankleshwar_chemical", "MAP_SITE_ANKLESHWAR_CHEMICAL", "ankleshwar", ["factory"], {"chemical_drums": 35},
     {"salt": 30, "edible_oil": 5}),
    ("bhiwandi_warehouse", "MAP_SITE_BHIWANDI_WAREHOUSE", "bhiwandi", ["warehouse"], {"fmcg_pallets": 50, "parcels": 40, "electronics": 15},
     {"fmcg_pallets": 30, "textiles": 20, "electronics": 12, "edible_oil": 15}),
    ("vashi_apmc", "MAP_SITE_VASHI_APMC", "vashi", ["mandi", "agri"], {"grain_bags": 20},
     {"onions": 50, "grapes": 15, "soybean": 15, "sugar_bags": 25, "jaggery": 10, "tur": 15, "dairy": 10, "frozen_food": 8}),
    ("kolhapur_foundry", "MAP_SITE_KOLHAPUR_FOUNDRY", "kolhapur", ["factory"], {"machinery": 15, "auto_parts": 20, "dairy": 15, "milk": 25},
     {"steel_coil": 20, "coal": 15, "sand": 20}),
    ("jalgaon_cotton", "MAP_SITE_JALGAON_COTTON", "jalgaon", ["mandi", "agri"], {"cotton_bales": 45, "soybean": 15},
     {"fmcg_pallets": 8}),
    ("nashik_grapes", "MAP_SITE_NASHIK_GRAPES", "nashik", ["agri"], {"grapes": 30, "onions": 30},
     {"fmcg_pallets": 6, "glass": 4}),
    ("pandharpur_jaggery", "MAP_SITE_PANDHARPUR_JAGGERY", "pandharpur", ["factory", "agri"], {"jaggery": 20},
     {"sugarcane": 50}),
    ("beed_cotton", "MAP_SITE_BEED_COTTON", "beed", ["mandi", "agri"], {"cotton_bales": 35, "soybean": 25},
     {"fmcg_pallets": 6}),
    # Stage 6 (A3): Vidarbha & Khandesh trade loops, so a level-1 driver in
    # the east has short and regional loads (cotton belt -> spinning mills,
    # soy/tur -> dal and oil mills, Chandrapur coal -> Wardha steel ->
    # Butibori MIDC). Real district economies, fictional operators.
    ("amravati_cotton", "MAP_SITE_AMRAVATI_COTTON", "amravati", ["mandi", "agri"], {"cotton_bales": 40, "soybean": 30, "tur": 15},
     {"fmcg_pallets": 8}),
    ("akola_dal_oil", "MAP_SITE_AKOLA_DAL_OIL", "akola", ["factory", "agri"], {"grain_bags": 25, "edible_oil": 20},
     {"soybean": 35, "tur": 20}),
    ("hinganghat_spinning", "MAP_SITE_HINGANGHAT_SPINNING", "hinganghat", ["factory"], {"textiles": 20},
     {"cotton_bales": 35, "chemical_drums": 3}),
    ("wardha_steel", "MAP_SITE_WARDHA_STEEL", "wardha", ["factory"], {"steel_coil": 25, "steel_rebar": 15},
     {"coal": 30, "limestone": 10}),
    ("khamgaon_mandi", "MAP_SITE_KHAMGAON_MANDI", "khamgaon", ["mandi", "agri"], {"cotton_bales": 25, "edible_oil": 10},
     {"soybean": 20, "fmcg_pallets": 6}),
    ("dhule_textile", "MAP_SITE_DHULE_TEXTILE", "dhule", ["factory"], {"textiles": 15},
     {"cotton_bales": 25, "edible_oil": 4}),
    ("hyderabad_pharma", "MAP_SITE_HYDERABAD_PHARMA", "hyderabad", ["factory"], {"pharma": 12},
     {"glass": 10, "chemical_drums": 10}),
    ("tn_solapur", "MAP_SITE_TRANSPORT_NAGAR_SOLAPUR", "solapur", ["transport_nagar"], {"fmcg_pallets": 20, "parcels": 15, "steel_rebar": 10, "cement": 15},
     {"fmcg_pallets": 15, "cement": 20, "steel_rebar": 10, "parcels": 10, "frozen_food": 5, "milk": 10, "water": 30, "cars": 4}),
    ("tn_pune", "MAP_SITE_TRANSPORT_NAGAR_PUNE", "pune", ["transport_nagar"], {"fmcg_pallets": 25, "parcels": 25, "frozen_food": 10, "dairy": 10},
     {"fmcg_pallets": 20, "cement": 25, "steel_rebar": 20, "glass": 8, "parcels": 15, "electronics": 8, "milk": 15, "cars": 6}),
    ("tn_nagpur", "MAP_SITE_TRANSPORT_NAGAR_NAGPUR", "nagpur", ["transport_nagar"], {"fmcg_pallets": 20, "parcels": 15, "steel_rebar": 10},
     {"fmcg_pallets": 15, "cement": 20, "parcels": 10, "edible_oil": 10, "water": 20, "dairy": 6}),
    ("tn_bhiwandi", "MAP_SITE_TRANSPORT_NAGAR_BHIWANDI", "bhiwandi", ["transport_nagar"], {"parcels": 30, "fmcg_pallets": 20, "textiles": 10},
     {"parcels": 20, "ceramic_tiles": 15, "glass": 6, "frozen_food": 6, "milk": 10}),
    ("tn_ahmedabad", "MAP_SITE_TRANSPORT_NAGAR_AHMEDABAD", "ahmedabad", ["transport_nagar"], {"fmcg_pallets": 25, "textiles": 20, "edible_oil": 15},
     {"ceramic_tiles": 20, "cement": 20, "steel_rebar": 15, "parcels": 15, "water": 20, "cars": 5}),
    ("tn_hyderabad", "MAP_SITE_TRANSPORT_NAGAR_HYDERABAD", "hyderabad", ["transport_nagar"], {"fmcg_pallets": 20, "parcels": 20, "pharma": 4},
     {"cement": 20, "steel_rebar": 15, "cotton_bales": 10, "parcels": 10, "frozen_food": 5, "dairy": 6}),
]
industries = []
for sid, key, place, tags, outs, ins in SITES:
    industries.append({
        "id": sid, "name_key": key, "place": place, "tags": tags,
        "outputs": [{"cargo": c, "rate_t_day": r, "cap_t": r * 6} for c, r in outs.items()],
        "inputs": [{"cargo": c, "demand_t_day": r, "cap_t": r * 8} for c, r in ins.items()]})

economy = {
    "_comment": "Industrial and regional economy (business-economy section 3; contracts-cargo sections 4-5). Each industry is a freight site or a transport nagar from Data/World/sites.json (fictional operators). Rates in paise; (cal) anchored to Rs 3.78 per tonne-km [R12], truck per-km floors [R14], diesel Rs 97.83/L [R7].",
    "version": 1,
    "industries": industries,
    "seasonality": {c: {str(m): v for m, v in s.items()} for c, s in SEASONS.items()},
    "agri_cargo": AGRI,
    "diesel_paise_per_l": {"konkan": 9783, "desh": 9783, "marathwada": 9783, "vidarbha": 9783, "gujarat": 9250, "southern": 9560},
    "fuel_index": {"start": 1.0, "sigma_per_day": 0.004, "reversion": 0.05, "min": 0.85, "max": 1.2},
    # Stage 5: rates (and the per-km floors below) scaled by FREIGHT_SCALE so
    # the Ch1 balance median sits inside the income band (Stage 4 report §9.1).
    "rate_paise_per_tkm": {k: round(v * FREIGHT_SCALE) for k, v in
                           {"bulk": 320, "secured_rigid": 390, "fragile": 460, "liquid": 400, "reefer": 560, "odc": 900}.items()},
    "cargo_rate_paise_per_tkm": {k: round(v * FREIGHT_SCALE) for k, v in
                                 {"soybean": 420, "tur": 420, "onions": 400, "grain_bags": 380, "cotton_bales": 410, "sugarcane": 300}.items()},
    "haul_discount": {"from_km": 300, "to_km": 1000, "max": 0.15},
    "vehicle_classes": [
        {"id": "lcv_s", "max_gvw_kg": 3500, "floor_paise_per_km": round(3000 * FREIGHT_SCALE), "kmpl": [16.0, 20.0]},
        {"id": "lcv", "max_gvw_kg": 7500, "floor_paise_per_km": round(3800 * FREIGHT_SCALE), "kmpl": [9.0, 11.5]},
        {"id": "icv", "max_gvw_kg": 16000, "floor_paise_per_km": round(4800 * FREIGHT_SCALE), "kmpl": [5.0, 6.5]},
        {"id": "mcv", "max_gvw_kg": 25000, "floor_paise_per_km": round(6200 * FREIGHT_SCALE), "kmpl": [4.4, 5.6]},
        {"id": "hcv", "max_gvw_kg": 31000, "floor_paise_per_km": round(7500 * FREIGHT_SCALE), "kmpl": [3.6, 4.6]},
        {"id": "mav", "max_gvw_kg": 99000, "floor_paise_per_km": round(9500 * FREIGHT_SCALE), "kmpl": [3.0, 4.0]},
        {"id": "tractor", "max_gvw_kg": 0, "floor_paise_per_km": round(10500 * FREIGHT_SCALE), "kmpl": [2.6, 3.6]},
    ],
    "stock_starved_fraction": 0.2, "starved_premium": 1.15,
    "competition": [0.85, 1.1],
}
for vc in economy["vehicle_classes"]:
    row(f"CON_VCLASS_{vc['id'].upper()}", {"lcv_s": "Mini truck", "lcv": "Light truck", "icv": "Medium truck (ICV)", "mcv": "Heavy 2-axle truck",
                                             "hcv": "10-wheeler", "mav": "Multi-axle truck", "tractor": "Tractor-trailer"}[vc["id"]],
        "Vehicle class needed for a contract", max_len=28)
dump("economy.json", economy)

# ----------------------------------------------------------------------------
# Contracts: types/tags, gates, pricing modifiers, scoring
# ----------------------------------------------------------------------------

TAGS = [
    # id, name, tier, gate effect, extra
    ("short", "Short distance", 1, "", {"km": [0, 100], "difficulty": 0.9, "slack": [1.9, 2.5]}),
    ("regional", "Regional", 1, "", {"km": [100, 400], "difficulty": 1.0, "slack": [1.7, 2.3]}),
    ("long", "Long distance", 1, "", {"km": [400, 1000], "difficulty": 1.15, "slack": [1.6, 2.1], "level": 4}),
    ("legend", "Legend run", 3, "unlock_legend", {"km": [1000, 99999], "difficulty": 1.6, "slack": [1.5, 2.0], "pay_mul": 1.1}),
    ("express", "Express", 2, "unlock_express", {"chance": 0.18, "difficulty": 1.3, "slack": [1.15, 1.35], "pay_mul": [1.3, 1.6]}),
    ("fragile", "Fragile", 2, "aid_smoothness", {"difficulty": 1.3, "pay_mul": 1.1, "max_damage": 0.05}),
    ("reefer", "Refrigerated", 2, "", {"difficulty": 1.2}),
    ("tanker", "Tanker", 2, "unlock_tanker", {"difficulty": 1.25}),
    ("heavy", "Heavy haulage", 3, "unlock_heavy", {"min_kg": 25000, "difficulty": 1.4}),
    ("mav", "Multi-axle", 2, "unlock_mav", {"difficulty": 1.2}),
    ("mine", "Quarry / mine", 2, "unlock_mine", {"difficulty": 1.3}),
    ("odc", "Oversized (ODC)", 4, "cert_odc", {"difficulty": 2.0, "slack": [2.0, 2.6]}),
    ("project", "Project cargo", 4, "unlock_project_cargo", {"chance": 0.5, "difficulty": 2.2, "pay_mul": 1.5}),
    ("tractor", "Tractor-trailer", 2, "cert_tractor_trailer", {"difficulty": 1.2}),
    ("multi_stop", "Multi-stop", 1, "", {"chance": 0.22, "difficulty": 1.1, "pay_mul": 1.08}),
    ("part_load", "Part load", 1, "unlock_part_load", {"chance": 0.2, "difficulty": 0.9, "weight": [0.2, 0.45], "pay_mul": 1.25}),
    ("precision", "Precision dock", 2, "unlock_precision_dock", {"chance": 0.15, "difficulty": 1.2, "pay_mul": 1.15}),
    ("high_value", "High value", 3, "", {"min_value_inr": 4000000, "difficulty": 1.3, "insurance_required": True}),
    ("recurring", "Recurring customer", 1, "", {"min_relationship": 30}),
    ("overload", "Overloaded (broker)", 1, "", {"chance": 0.06, "weight": [1.15, 1.3], "pay_mul": 1.2, "difficulty": 1.0}),
    ("ghat_heavy", "Heavy ghat run", 2, "cert_ghat", {"min_kg": 16000, "difficulty": 1.3, "pay_mul": 1.1}),
    ("story", "Story", 1, "", {"difficulty": 1.0}),
    # Stage 5: loads your depot's dispatch office brings in (business-economy §8).
    ("company", "Company contract", 1, "", {"difficulty": 1.0, "pay_mul": 1.06}),
    ("pharma", "Pharma cold chain", 3, "unlock_pharma", {"chance": 0.3, "difficulty": 1.4, "pay_mul": 1.4}),
]
tags = []
for tid, name, tier, gate, extra in TAGS:
    d = {"id": tid, "name_key": row(f"CON_TAG_{tid.upper()}", name, "Contract type tag", max_len=24), "tier": tier, "gate": gate}
    d.update(extra)
    tags.append(d)

contracts = {
    "_comment": "Contract types and rules (contracts-cargo sections 2-7). Tags stack on one contract; the strictest tier and every gate apply. Values (cal).",
    "version": 1,
    "tags": tags,
    "board_target": 8, "board_size_base": 6, "phone_radius_km": [120, 45],
    "expiry_hours": [24, 72],
    "loading_hours": {"self": 1.0, "forklift": 1.5, "crane": 2.0, "manual_gang": 2.5},
    "gate_wait_h": [2.0, 12.0],
    "urgency": [1.0, 1.6], "risk": [1.0, 1.4], "relationship": [0.9, 1.15],
    "round_inr": 50, "toll_reimbursed_chance": 0.3, "min_deadline_h": 4,
    # Deadlines allow the driver's rest (Stage 5, carry-over 3): one rest per
    # `every_drive_h` of expected driving (router hours x drive_factor, as the
    # router assumes free flow at the limit).
    "rest": {"drive_factor": 1.2, "every_drive_h": 8.0, "allowance_h": 8.0},
    "max_drops_base": 1, "max_active_base": 1, "extensions_base": 0, "extension_hours_frac": 0.25,
    "scoring": {"early_bonus_max": 0.05, "late_penalty_per_h": 0.10, "late_penalty_cap": 0.5, "reject_after_late_h": 8.0,
                "damage_threshold": 0.10, "insurance_cover": 0.8, "insurance_premium": 0.003,
                "reefer_tolerance_per_point": 0.25},
    "cancel_fee": 0.10,
    "negotiation": {"safe_fraction": 0.5, "max_ask": 0.3},
    "overload": {"tolerance": 0.05, "fine_inr": 20000, "fine_per_tonne_inr": 2000},
}
dump("contracts.json", contracts)

# ----------------------------------------------------------------------------
# Story: quest-engine core with the Chapter 1 opening (story-characters 3-4)
# ----------------------------------------------------------------------------

def line(did: str, n: int, speaker: str, en: str, tone: str = "warm") -> str:
    return row(f"DLG_CH01_{did}_{n:03d}", en, f"Chapter 1 dialogue, speaker {speaker}", tone, 160,
               "Marathwada setting; keep it warm and plain.")


SPEAKERS = {"datta": "Datta (father)", "anwar": "Anwar Shaikh", "patil": "Patil Seth", "broker": "Mandi broker", "player": "You"}
for s, en in SPEAKERS.items():
    row(f"DLG_SPEAKER_{s.upper()}", en, "Dialogue speaker name", max_len=24)

dialogues = {
    "ch1_keys": {"start": "a", "nodes": {
        "a": {"speaker": "datta", "line": line("KEYS", 1, "datta", "Thirty years this truck fed us. Now it is yours. Treat her gently on the ghats."), "next": "b"},
        "b": {"speaker": "datta", "line": line("KEYS", 2, "datta", "The EMI comes at the end of the month. Kulkarni Seth at the MIDC has a small load for Tuljapur mandi. Start with that."), "next": "c",
              "effects": [{"story_contract": "pehla_load"}]},
        "c": {"speaker": "player", "line": line("KEYS", 3, "player", "I will, Baba. Pehla load, then the next."), "end": True}}},
    "ch1_mandi": {"start": "a", "nodes": {
        "a": {"speaker": "broker", "line": line("MANDI", 1, "broker", "New face? Everybody starts somewhere. Take a mandi load and do it on time."), "next": "b"},
        "b": {"speaker": "broker", "line": line("MANDI", 2, "broker", "Do two clean runs and the traders will start asking for you by name."), "end": True}}},
    "ch1_garage": {"start": "a", "nodes": {
        "a": {"speaker": "anwar", "line": line("GARAGE", 1, "anwar", "Datta-bhau's LP1109! Bring her to any workshop and fix what the report shows."), "next": "b"},
        "b": {"speaker": "anwar", "line": line("GARAGE", 2, "anwar", "A cheap mistri may find faults that are not there. Learn to tell the difference."), "end": True}}},
    "ch1_patil": {"start": "a", "nodes": {
        "a": {"speaker": "patil", "line": line("PATIL", 1, "patil", "I have a regular load for you. A little over the limit, but everyone does it. The money is good."), "next": "b"},
        "b": {"speaker": "player", "line": line("PATIL", 2, "player", "What do I tell Patil Seth?"), "choices": [
            {"text": row("DLG_CH01_PATIL_CHOICE_ACCEPT", "Accept the overloaded load", "Dialogue choice", "neutral", 60),
             "effects": [{"flag": "patil_accepted", "value": 1}, {"integrity": -10}, {"story_contract": "patil_overload"}], "next": "c"},
            {"text": row("DLG_CH01_PATIL_CHOICE_REFUSE", "Refuse: I run legal loads", "Dialogue choice", "neutral", 60),
             "effects": [{"flag": "patil_refused", "value": 1}, {"integrity": 10}], "next": "d"}]},
        "c": {"speaker": "patil", "line": line("PATIL", 3, "patil", "Good. Watch for the weighbridge at Solapur."), "end": True},
        "d": {"speaker": "patil", "line": line("PATIL", 4, "patil", "Honest and slow. Your father was the same. We will see."), "end": True}}},
    "ch1_emi": {"start": "a", "nodes": {
        "a": {"speaker": "datta", "line": line("EMI", 1, "datta", "The first EMI is paid. You can register as an owner-operator now. I am proud of you."), "end": True}}},
}

QUESTS = [
    ("ch1_pehla_load", "Pehla Load", [], "ch1_keys",
     [{"event": "contract_completed", "count": 1, "key": row("QST_CH1_PEHLA_LOAD_OBJ", "Deliver your first load", "Quest objective", max_len=60)}],
     {"xp": 250}),
    ("ch1_mandi_rules", "Mandi Rules", ["ch1_pehla_load"], "ch1_mandi",
     [{"event": "contract_completed", "where": {"origin_tag": "mandi"}, "count": 1,
       "key": row("QST_CH1_MANDI_RULES_OBJ", "Deliver a load from an APMC mandi", "Quest objective", max_len=60)}],
     {"xp": 700}),
    ("ch1_anwars_garage", "Anwar's Garage", ["ch1_pehla_load"], "ch1_garage",
     [{"event": "truck_repaired", "count": 1, "key": row("QST_CH1_GARAGE_OBJ", "Repair a component at a workshop", "Quest objective", max_len=60)}],
     {"xp": 600}),
    ("ch1_patil_offer", "Patil Seth's Offer", ["ch1_mandi_rules"], "ch1_patil",
     [{"event": "dialogue_finished", "where": {"dialogue": "ch1_patil"}, "count": 1,
       "key": row("QST_CH1_PATIL_OBJ", "Give Patil Seth your answer", "Quest objective", max_len=60)}],
     {"xp": 500}),
    ("ch1_the_emi", "The EMI", ["ch1_pehla_load"], "",
     [{"event": "emi_paid", "count": 1, "key": row("QST_CH1_EMI_OBJ", "Pay the month's EMI", "Quest objective", max_len=60)}],
     {"xp": 1000, "flags": {"ch1_complete": 1, "owner_operator": 1}, "end_dialogue": "ch1_emi"}),
]
quests = []
for qid, title, after, dlg, objectives, reward in QUESTS:
    quests.append({"id": qid, "chapter": 1, "title_key": row(f"QST_{qid.upper()}_TITLE", title, "Quest title", max_len=32),
                   "after": after, "start_dialogue": dlg, "objectives": objectives, "reward": reward})

dump("story.json", {
    "_comment": "Quest-engine core (story-characters section 4): quests are state machines advanced by typed Sim events; dialogue graphs are String IDs in MasterText.csv. Stage 4 ships the Chapter 1 opening; the full campaign is Stage 6.",
    "version": 1, "quests": quests, "dialogues": dialogues,
    "story_contracts": {"pehla_load": {"origin": "dharashiv_midc", "dest": "tuljapur_mandi", "cargo": "fmcg_pallets", "weight_frac": 0.6, "tags": ["story"], "pay_mul": 1.1},
                        "patil_overload": {"origin": "tn_solapur", "dest": "tn_pune", "cargo": "cement", "weight_frac": 1.2, "tags": ["story", "overload"], "pay_mul": 1.35}}})

a, u = upsert(ROWS)
print(f"career data written to {OUT.relative_to(ROOT)}; MasterText.csv: {a} added, {u} updated; {len(ROWS)} rows owned")
