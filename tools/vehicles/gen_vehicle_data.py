from pathlib import Path
import json
D = str(Path(__file__).resolve().parents[2] / "game/Data/Vehicles") + "/"
def dump(name, doc):
    open(D + name, "w").write(json.dumps(doc, indent=1, ensure_ascii=False) + "\n")
bodies = [
 {"id": "open_highside", "name_key": "VEH_BODY_OPEN_HIGHSIDE", "base_kg": 250, "kg_per_m": 110, "h": 1.8, "cda_add": 1.2,
  "classes": ["secured_rigid", "bulk", "fragile"], "closed": False, "price_inr_per_m": 26000},
 {"id": "half_body", "name_key": "VEH_BODY_HALF", "base_kg": 150, "kg_per_m": 70, "h": 0.9, "cda_add": 0.4,
  "classes": ["secured_rigid", "bulk"], "closed": False, "price_inr_per_m": 16000},
 {"id": "container", "name_key": "VEH_BODY_CONTAINER", "base_kg": 350, "kg_per_m": 180, "h": 2.3, "cda_add": 0.0,
  "classes": ["secured_rigid", "fragile"], "closed": True, "price_inr_per_m": 52000},
 {"id": "reefer", "name_key": "VEH_BODY_REEFER", "base_kg": 900, "kg_per_m": 230, "h": 2.3, "cda_add": 0.1,
  "classes": ["reefer", "fragile"], "closed": True, "reefer_unit": True, "price_inr_per_m": 140000},
 {"id": "tipper_box", "name_key": "VEH_BODY_TIPPER_BOX", "base_kg": 900, "kg_per_m": 450, "h": 1.35, "cda_add": 0.6,
  "classes": ["bulk"], "closed": False, "tipper": True, "price_inr_per_m": 90000},
 {"id": "tipper_rock", "name_key": "VEH_BODY_TIPPER_ROCK", "base_kg": 1100, "kg_per_m": 560, "h": 1.25, "cda_add": 0.6,
  "classes": ["bulk"], "closed": False, "tipper": True, "price_inr_per_m": 110000},
 {"id": "tanker_single", "name_key": "VEH_BODY_TANKER_SINGLE", "base_kg": 600, "kg_per_m": 300, "h": 1.9, "cda_add": 0.3,
  "classes": ["liquid"], "closed": True, "compartments": 1, "baffles": False, "price_inr_per_m": 85000},
 {"id": "tanker_multi", "name_key": "VEH_BODY_TANKER_MULTI", "base_kg": 700, "kg_per_m": 340, "h": 1.9, "cda_add": 0.3,
  "classes": ["liquid"], "closed": True, "compartments": 3, "baffles": True, "price_inr_per_m": 105000},
 {"id": "bulker", "name_key": "VEH_BODY_BULKER", "base_kg": 800, "kg_per_m": 320, "h": 2.2, "cda_add": 0.5,
  "classes": ["bulk"], "closed": True, "price_inr_per_m": 95000},
]
dump("bodies.json", {"_comment": "Swappable rigid-truck bodies (vehicles-physics section 2). Body mass = base_kg + kg_per_m x the truck's body_length; height above the deck is capped so deck + body stays within the 3.8 m CMVR limit. (cal)", "version": 1, "bodies": bodies})

def tax(off, dual=True, track=1.85, susp="leaf_bogie", bogie=0, steer=False, lift=False):
    return {"offset": off, "dual": dual, "track": track, "susp": susp, "bogie": bogie, "steer": steer, "lift": lift}
trailers = [
 {"id": "skeletal_20ft", "name_key": "VEH_TRAILER_SKELETAL_20", "length": 8.30, "width": 2.50, "kingpin_from_front": 0.90,
  "plate_height": 1.25, "deck_height": 1.35, "body_h": 2.6, "kerb_kg": 3900, "max_payload_kg": 24000, "cda_add": 2.0,
  "axles": [tax(5.30), tax(6.61)], "legs_from_kingpin": 2.0, "classes": ["secured_rigid", "fragile"], "price_inr": 750000,
  "src": "20 ft ISO container skeletal semi: L 8.2-8.5 m, tandem"},
 {"id": "skeletal_40ft", "name_key": "VEH_TRAILER_SKELETAL_40", "length": 12.40, "width": 2.50, "kingpin_from_front": 1.00,
  "plate_height": 1.25, "deck_height": 1.35, "body_h": 2.6, "kerb_kg": 5200, "max_payload_kg": 30500, "cda_add": 2.5,
  "axles": [tax(8.00), tax(9.31), tax(10.62)], "legs_from_kingpin": 2.2, "classes": ["secured_rigid", "fragile"], "price_inr": 1100000,
  "src": "40 ft ISO container skeletal semi: L 12.2-12.6 m, tridem 1.31 m spacing"},
 {"id": "flatbed_40ft", "name_key": "VEH_TRAILER_FLATBED_40", "length": 12.20, "width": 2.50, "kingpin_from_front": 1.00,
  "plate_height": 1.25, "deck_height": 1.45, "body_h": 0.0, "kerb_kg": 6200, "max_payload_kg": 30000, "cda_add": 1.5,
  "axles": [tax(7.80), tax(9.11), tax(10.42)], "legs_from_kingpin": 2.2, "classes": ["secured_rigid", "bulk", "odc"], "price_inr": 1200000,
  "src": "40 ft flatbed semi: L 12.2 m, tridem"},
 {"id": "lowbed_3axle", "name_key": "VEH_TRAILER_LOWBED_3", "length": 13.00, "width": 2.50, "kingpin_from_front": 0.90,
  "plate_height": 1.30, "deck_height": 0.90, "body_h": 0.0, "kerb_kg": 9000, "max_payload_kg": 35000, "cda_add": 1.5,
  "axles": [tax(9.00), tax(10.31), tax(11.62)], "legs_from_kingpin": 2.0, "classes": ["secured_rigid", "odc"], "price_inr": 1800000,
  "src": "3-axle low-bed semi: L 13 m, gooseneck, deck 0.9 m"},
 {"id": "car_carrier", "name_key": "VEH_TRAILER_CAR_CARRIER", "length": 13.50, "width": 2.50, "kingpin_from_front": 1.00,
  "plate_height": 1.25, "deck_height": 0.75, "body_h": 3.35, "kerb_kg": 8500, "max_payload_kg": 12000, "cda_add": 3.5,
  "axles": [tax(9.20), tax(10.51)], "legs_from_kingpin": 2.2, "classes": ["secured_rigid"], "price_inr": 2200000,
  "src": "2-level car carrier semi: L 13.5 m, overall height 4.1 m"},
 {"id": "cement_bulker", "name_key": "VEH_TRAILER_CEMENT_BULKER", "length": 10.50, "width": 2.50, "kingpin_from_front": 0.90,
  "plate_height": 1.25, "deck_height": 1.10, "body_h": 2.5, "kerb_kg": 7000, "max_payload_kg": 29000, "cda_add": 2.5,
  "axles": [tax(6.60), tax(7.91), tax(9.22)], "legs_from_kingpin": 2.0, "classes": ["bulk"], "price_inr": 1700000,
  "src": "Cement bulker semi (V-tank): L 10.5 m, 28-32 m3"},
 {"id": "reefer_semi", "name_key": "VEH_TRAILER_REEFER", "length": 13.00, "width": 2.50, "kingpin_from_front": 1.00,
  "plate_height": 1.25, "deck_height": 1.30, "body_h": 2.7, "kerb_kg": 9000, "max_payload_kg": 26000, "cda_add": 2.0,
  "axles": [tax(8.40), tax(9.71), tax(11.02)], "legs_from_kingpin": 2.2, "classes": ["reefer", "fragile"], "reefer_unit": True,
  "price_inr": 3200000, "src": "Reefer semi: L 13 m, overall height 4.0 m, diesel reefer unit"},
 {"id": "tanker_semi", "name_key": "VEH_TRAILER_TANKER", "length": 11.50, "width": 2.50, "kingpin_from_front": 0.90,
  "plate_height": 1.25, "deck_height": 1.20, "body_h": 2.2, "kerb_kg": 7500, "max_payload_kg": 28000, "cda_add": 1.8,
  "axles": [tax(7.40), tax(8.71), tax(10.02)], "legs_from_kingpin": 2.0, "classes": ["liquid"], "compartments": 3, "baffles": True,
  "price_inr": 2400000, "src": "Liquid tanker semi: L 11.5 m, 3 compartments, 30 kL"},
 {"id": "modular_hydraulic", "name_key": "VEH_TRAILER_MODULAR", "length": 15.00, "width": 3.00, "kingpin_from_front": 1.00,
  "plate_height": 1.30, "deck_height": 1.10, "body_h": 0.0, "kerb_kg": 21000, "max_payload_kg": 60000, "cda_add": 1.5,
  "axles": [tax(5.4, track=2.4, bogie=0), tax(6.9, track=2.4, bogie=0), tax(8.4, track=2.4, bogie=0), tax(9.9, track=2.4, bogie=0),
            tax(11.4, track=2.4, bogie=0), tax(12.9, track=2.4, bogie=0)],
  "legs_from_kingpin": 2.0, "classes": ["odc"], "odc": True, "requires_gcw_kg": 55000, "price_inr": 9500000,
  "src": "Modular hydraulic trailer, 6 axle lines (ODC, exempt from axle caps under MoRTH 2018)"},
]
dump("trailers.json", {"_comment": "Semi-trailers (vehicles-physics sections 2 and 3.9). Axle offsets are metres behind the kingpin; plate_height is the kingpin plate height that must match the tractor fifth wheel within CouplingRules tolerance. Each trailer is a separate RigidBody3D joined at the kingpin. (cal)", "version": 1, "trailers": trailers})

cargo = [
 {"id": "steel_coil", "name_key": "CARGO_STEEL_COIL", "class": "secured_rigid", "density": 7850, "block_h": 1.3, "securing_g": 0.80, "value_inr_per_t": 62000},
 {"id": "machinery", "name_key": "CARGO_MACHINERY", "class": "secured_rigid", "density": 1600, "block_h": 1.6, "securing_g": 0.50, "value_inr_per_t": 180000},
 {"id": "fmcg_pallets", "name_key": "CARGO_FMCG_PALLETS", "class": "secured_rigid", "density": 350, "block_h": 1.8, "securing_g": 0.40, "value_inr_per_t": 90000},
 {"id": "cars", "name_key": "CARGO_CARS", "class": "secured_rigid", "density": 120, "block_h": 1.5, "securing_g": 0.70, "value_inr_per_t": 650000},
 {"id": "sand", "name_key": "CARGO_SAND", "class": "bulk", "density": 1600, "heap": 0.35, "value_inr_per_t": 1200, "cover_required": True},
 {"id": "aggregate", "name_key": "CARGO_AGGREGATE", "class": "bulk", "density": 1500, "heap": 0.30, "value_inr_per_t": 900, "cover_required": False},
 {"id": "coal", "name_key": "CARGO_COAL", "class": "bulk", "density": 850, "heap": 0.35, "value_inr_per_t": 6500, "cover_required": True},
 {"id": "grain_bags", "name_key": "CARGO_GRAIN_BAGS", "class": "bulk", "density": 700, "heap": 0.15, "value_inr_per_t": 24000, "cover_required": True},
 {"id": "cement", "name_key": "CARGO_CEMENT", "class": "bulk", "density": 1400, "heap": 0.0, "value_inr_per_t": 7000, "cover_required": True},
 {"id": "milk", "name_key": "CARGO_MILK", "class": "liquid", "density": 1030, "value_inr_per_t": 45000},
 {"id": "water", "name_key": "CARGO_WATER", "class": "liquid", "density": 1000, "value_inr_per_t": 300},
 {"id": "edible_oil", "name_key": "CARGO_EDIBLE_OIL", "class": "liquid", "density": 920, "value_inr_per_t": 110000},
 {"id": "diesel_bulk", "name_key": "CARGO_DIESEL_BULK", "class": "liquid", "density": 835, "value_inr_per_t": 105000},
 {"id": "electronics", "name_key": "CARGO_ELECTRONICS", "class": "fragile", "density": 250, "block_h": 1.8, "securing_g": 0.40, "fragility_g": 0.35, "value_inr_per_t": 900000},
 {"id": "glass", "name_key": "CARGO_GLASS", "class": "fragile", "density": 900, "block_h": 1.6, "securing_g": 0.45, "fragility_g": 0.25, "value_inr_per_t": 70000},
 {"id": "ceramic_tiles", "name_key": "CARGO_CERAMIC_TILES", "class": "fragile", "density": 1300, "block_h": 1.2, "securing_g": 0.45, "fragility_g": 0.40, "value_inr_per_t": 35000},
 {"id": "dairy", "name_key": "CARGO_DAIRY", "class": "reefer", "density": 600, "block_h": 1.8, "securing_g": 0.40, "temp_min_c": 2, "temp_max_c": 6, "value_inr_per_t": 160000},
 {"id": "frozen_food", "name_key": "CARGO_FROZEN_FOOD", "class": "reefer", "density": 550, "block_h": 1.8, "securing_g": 0.40, "temp_min_c": -22, "temp_max_c": -15, "value_inr_per_t": 220000},
 {"id": "pharma", "name_key": "CARGO_PHARMA", "class": "reefer", "density": 300, "block_h": 1.8, "securing_g": 0.40, "temp_min_c": 2, "temp_max_c": 8, "value_inr_per_t": 1500000},
 # Stage 4: agricultural, construction and consumer cargo for contracts
 # (contracts-cargo section 1). Hazardous cargo (diesel) is not generated
 # until a hazardous-goods certification exists.
 {"id": "soybean", "name_key": "CARGO_SOYBEAN", "class": "bulk", "density": 720, "heap": 0.15, "value_inr_per_t": 46000, "cover_required": True},
 {"id": "tur", "name_key": "CARGO_TUR", "class": "bulk", "density": 760, "heap": 0.15, "value_inr_per_t": 72000, "cover_required": True},
 {"id": "onions", "name_key": "CARGO_ONIONS", "class": "bulk", "density": 600, "heap": 0.2, "value_inr_per_t": 18000, "cover_required": False},
 {"id": "sugarcane", "name_key": "CARGO_SUGARCANE", "class": "bulk", "density": 380, "heap": 0.4, "value_inr_per_t": 3400, "cover_required": False},
 {"id": "sugar_bags", "name_key": "CARGO_SUGAR_BAGS", "class": "bulk", "density": 850, "heap": 0.0, "value_inr_per_t": 38000, "cover_required": True},
 {"id": "fly_ash", "name_key": "CARGO_FLY_ASH", "class": "bulk", "density": 1100, "heap": 0.2, "value_inr_per_t": 800, "cover_required": True},
 {"id": "limestone", "name_key": "CARGO_LIMESTONE", "class": "bulk", "density": 1500, "heap": 0.3, "value_inr_per_t": 1100, "cover_required": False},
 {"id": "salt", "name_key": "CARGO_SALT", "class": "bulk", "density": 1200, "heap": 0.25, "value_inr_per_t": 2500, "cover_required": True},
 {"id": "cotton_bales", "name_key": "CARGO_COTTON_BALES", "class": "secured_rigid", "density": 420, "block_h": 1.6, "securing_g": 0.45, "value_inr_per_t": 160000},
 {"id": "jaggery", "name_key": "CARGO_JAGGERY", "class": "secured_rigid", "density": 900, "block_h": 1.2, "securing_g": 0.45, "value_inr_per_t": 45000},
 {"id": "steel_rebar", "name_key": "CARGO_STEEL_REBAR", "class": "secured_rigid", "density": 7850, "block_h": 0.5, "securing_g": 0.7, "value_inr_per_t": 58000},
 {"id": "auto_parts", "name_key": "CARGO_AUTO_PARTS", "class": "secured_rigid", "density": 450, "block_h": 1.6, "securing_g": 0.5, "value_inr_per_t": 250000},
 {"id": "textiles", "name_key": "CARGO_TEXTILES", "class": "secured_rigid", "density": 300, "block_h": 1.8, "securing_g": 0.4, "value_inr_per_t": 220000},
 {"id": "chemical_drums", "name_key": "CARGO_CHEMICAL_DRUMS", "class": "secured_rigid", "density": 1000, "block_h": 1.0, "securing_g": 0.55, "value_inr_per_t": 85000},
 {"id": "parcels", "name_key": "CARGO_PARCELS", "class": "fragile", "density": 180, "block_h": 1.8, "securing_g": 0.4, "fragility_g": 0.45, "value_inr_per_t": 300000},
 {"id": "grapes", "name_key": "CARGO_GRAPES", "class": "reefer", "density": 400, "block_h": 1.8, "securing_g": 0.4, "temp_min_c": 0, "temp_max_c": 4, "value_inr_per_t": 90000},
 # Stage 6: campaign cargo (story-characters sections 3 and 5). Alphonso
 # mangoes travel in straw-packed crates on open trucks; Ganesh murtis from
 # the Pen workshops are wrapped and padded; oxygen cylinders are racked.
 {"id": "mangoes", "name_key": "CARGO_MANGOES", "class": "fragile", "density": 420, "block_h": 1.4, "securing_g": 0.4, "fragility_g": 0.4, "value_inr_per_t": 140000},
 {"id": "murti", "name_key": "CARGO_MURTI", "class": "fragile", "density": 260, "block_h": 1.8, "securing_g": 0.45, "fragility_g": 0.3, "value_inr_per_t": 120000},
 {"id": "oxygen_cylinders", "name_key": "CARGO_OXYGEN_CYLINDERS", "class": "secured_rigid", "density": 900, "block_h": 1.5, "securing_g": 0.6, "value_inr_per_t": 70000},
 {"id": "relief_kits", "name_key": "CARGO_RELIEF_KITS", "class": "secured_rigid", "density": 380, "block_h": 1.6, "securing_g": 0.4, "value_inr_per_t": 40000},
 {"id": "transformer", "name_key": "CARGO_TRANSFORMER", "class": "odc", "mass_kg": 48000, "dims": [3.0, 3.6, 7.5], "securing_g": 0.60, "value_inr_per_t": 400000},
 {"id": "wind_blade", "name_key": "CARGO_WIND_BLADE", "class": "odc", "mass_kg": 12000, "dims": [3.2, 3.0, 48.0], "securing_g": 0.60, "value_inr_per_t": 900000},
 {"id": "boiler_drum", "name_key": "CARGO_BOILER_DRUM", "class": "odc", "mass_kg": 30000, "dims": [3.4, 3.4, 11.0], "securing_g": 0.60, "value_inr_per_t": 300000},
]
dump("cargo.json", {"_comment": "Cargo types by behaviour class (vehicles-physics section 4). Livestock is intentionally not included. Values (cal).",
  "version": 1, "classes": ["secured_rigid", "bulk", "liquid", "fragile", "reefer", "odc"], "cargo": cargo})

components = [
 {"id": "engine", "name_key": "VEH_COMP_ENGINE", "part_share": 0.16, "labour_h": 18, "service_km": 20000, "diy_skill": 4},
 {"id": "cooling", "name_key": "VEH_COMP_COOLING", "part_share": 0.015, "labour_h": 3, "service_km": 40000, "diy_skill": 2},
 {"id": "clutch", "name_key": "VEH_COMP_CLUTCH", "part_share": 0.012, "labour_h": 6, "service_km": 0, "diy_skill": 3},
 {"id": "gearbox", "name_key": "VEH_COMP_GEARBOX", "part_share": 0.05, "labour_h": 10, "service_km": 60000, "diy_skill": 4},
 {"id": "brakes", "name_key": "VEH_COMP_BRAKES", "part_share": 0.012, "labour_h": 4, "service_km": 15000, "diy_skill": 1},
 {"id": "tyres", "name_key": "VEH_COMP_TYRES", "part_share": 0.06, "labour_h": 2, "service_km": 0, "diy_skill": 1},
 {"id": "suspension", "name_key": "VEH_COMP_SUSPENSION", "part_share": 0.02, "labour_h": 5, "service_km": 30000, "diy_skill": 2},
 {"id": "chassis", "name_key": "VEH_COMP_CHASSIS", "part_share": 0.10, "labour_h": 24, "service_km": 0, "diy_skill": 5},
 {"id": "electrical", "name_key": "VEH_COMP_ELECTRICAL", "part_share": 0.01, "labour_h": 3, "service_km": 0, "diy_skill": 2},
 {"id": "body", "name_key": "VEH_COMP_BODY", "part_share": 0.04, "labour_h": 8, "service_km": 0, "diy_skill": 2},
]
tiers = [
 {"tier": 1, "name_key": "SHOP_TIER_MISTRI", "labour_inr_h": 250, "multiplier": 0.80, "misdiagnosis": 0.25, "parts_quality": 0.85, "noise": 0.25},
 {"tier": 2, "name_key": "SHOP_TIER_GARAGE", "labour_inr_h": 450, "multiplier": 1.00, "misdiagnosis": 0.10, "parts_quality": 0.95, "noise": 0.12},
 {"tier": 3, "name_key": "SHOP_TIER_AUTHORISED", "labour_inr_h": 900, "multiplier": 1.35, "misdiagnosis": 0.02, "parts_quality": 1.00, "noise": 0.04},
]
dump("maintenance.json", {"_comment": "Wear components (vehicles-physics section 5) and workshop tiers (business-economy: repairs = (parts + labour) x workshop tier; misdiagnosis risk at low tiers). Part price = part_share x the model's new price. (cal)",
  "version": 1, "components": components, "workshop_tiers": tiers,
  "repair_restore": 0.85, "replace_restore": 1.0, "full_service_labour_h": 4, "full_service_parts_inr": 6500, "diy_quality_per_skill": 0.07})

upgrades = [
 {"id": "engine_overhaul", "name_key": "UPG_ENGINE_OVERHAUL", "cost_share": 0.08, "kg": 0, "effect": {"restore": "engine"}},
 {"id": "ecu_remap", "name_key": "UPG_ECU_REMAP", "cost_inr": 35000, "kg": 0, "effect": {"torque_mul": 1.10, "bsfc_mul": 1.04, "engine_wear_mul": 1.15}},
 {"id": "gearbox_6speed", "name_key": "UPG_GEARBOX_6SPEED", "cost_inr": 145000, "kg": 35, "effect": {"add_overdrive": 0.80}, "only_gears": 5},
 {"id": "final_drive_torque", "name_key": "UPG_FINAL_DRIVE_TORQUE", "cost_inr": 48000, "kg": 0, "effect": {"final_mul": 1.12}},
 {"id": "final_drive_economy", "name_key": "UPG_FINAL_DRIVE_ECONOMY", "cost_inr": 48000, "kg": 0, "effect": {"final_mul": 0.90}},
 {"id": "diff_lock", "name_key": "UPG_DIFF_LOCK", "cost_inr": 42000, "kg": 12, "effect": {"diff_lock": True}},
 {"id": "hd_brake_liners", "name_key": "UPG_HD_BRAKE_LINERS", "cost_inr": 22000, "kg": 0, "effect": {"fade_start_add": 60.0, "brake_wear_mul": 0.85}},
 {"id": "exhaust_brake", "name_key": "UPG_EXHAUST_BRAKE", "cost_inr": 38000, "kg": 8, "effect": {"exhaust_brake_mul": 1.6}},
 {"id": "retarder", "name_key": "UPG_RETARDER", "cost_inr": 320000, "kg": 75, "effect": {"retarder_nm": 2500}, "min_gvw_kg": 18500},
 {"id": "hd_leaf_pack", "name_key": "UPG_HD_LEAF_PACK", "cost_inr": 45000, "kg": 60, "effect": {"spring_mul": 1.25, "susp_wear_mul": 0.8}},
 {"id": "air_suspension", "name_key": "UPG_AIR_SUSPENSION", "cost_inr": 260000, "kg": 90, "effect": {"rear_susp": "air"}, "min_gvw_kg": 11000},
 {"id": "chassis_reinforce", "name_key": "UPG_CHASSIS_REINFORCE", "cost_inr": 85000, "kg": 180, "effect": {"chassis_wear_mul": 0.6}},
 {"id": "radial_tyres", "name_key": "UPG_RADIAL_TYRES", "cost_share": 0.07, "kg": 0, "effect": {"tyre_type": "radial_highway"}},
 {"id": "fuel_tank_300", "name_key": "UPG_FUEL_TANK_300", "cost_inr": 38000, "kg": 45, "effect": {"fuel_tank_l": 300}},
 {"id": "cooling_upgrade", "name_key": "UPG_COOLING", "cost_inr": 32000, "kg": 10, "effect": {"cooling_mul": 1.3}},
 {"id": "ac_retrofit", "name_key": "UPG_AC_RETROFIT", "cost_inr": 55000, "kg": 25, "effect": {"ac": True}},
 {"id": "air_seat", "name_key": "UPG_AIR_SEAT", "cost_inr": 28000, "kg": 12, "effect": {"fatigue_mul": 0.85}},
 {"id": "sleeper_berth", "name_key": "UPG_SLEEPER_BERTH", "cost_inr": 90000, "kg": 70, "effect": {"sleeper": True}},
 {"id": "abs_retrofit", "name_key": "UPG_ABS_RETROFIT", "cost_inr": 95000, "kg": 6, "effect": {"abs": True}},
 {"id": "led_lamps", "name_key": "UPG_LED_LAMPS", "cost_inr": 18000, "kg": 0, "effect": {"lamp_range_mul": 1.5}},
 {"id": "speed_limiter", "name_key": "UPG_SPEED_LIMITER", "cost_inr": 12000, "kg": 1, "effect": {"limiter_kmh": 80}},
 {"id": "gps_navigator", "name_key": "UPG_GPS", "cost_inr": 9000, "kg": 0, "effect": {"gps": True}},
]
cosmetics = {
 "paints": [{"id": "sahyadri_orange", "name_key": "COS_PAINT_SAHYADRI_ORANGE", "hex": "c4623a"}, {"id": "highway_green", "name_key": "COS_PAINT_HIGHWAY_GREEN", "hex": "1f6b45"}, {"id": "ganga_blue", "name_key": "COS_PAINT_GANGA_BLUE", "hex": "1e4f9a"},
            {"id": "mustard", "name_key": "COS_PAINT_MUSTARD", "hex": "d6a21d"}, {"id": "maroon", "name_key": "COS_PAINT_MAROON", "hex": "7a1f2b"}, {"id": "cream", "name_key": "COS_PAINT_CREAM", "hex": "e8dcc0"},
            {"id": "ivory_white", "name_key": "COS_PAINT_IVORY_WHITE", "hex": "f2f2f0"}, {"id": "slate", "name_key": "COS_PAINT_SLATE", "hex": "4a4f57"}],
 "decals": [{"id": "none", "name_key": "COS_DECAL_NONE", "cost_inr": 0}, {"id": "horn_ok_please", "name_key": "COS_DECAL_HORN_OK_PLEASE", "cost_inr": 1500},
            {"id": "lotus_border", "name_key": "COS_DECAL_LOTUS", "cost_inr": 4500}, {"id": "peacock", "name_key": "COS_DECAL_PEACOCK", "cost_inr": 8000},
            {"id": "use_dipper", "name_key": "COS_DECAL_USE_DIPPER", "cost_inr": 1200}],
 "accessories": [{"id": "air_horn", "name_key": "COS_ACC_AIR_HORN", "cost_inr": 6500}, {"id": "mud_flaps", "name_key": "COS_ACC_MUD_FLAPS", "cost_inr": 2200},
                 {"id": "chrome_bumper", "name_key": "COS_ACC_CHROME_BUMPER", "cost_inr": 9500}, {"id": "roof_lights", "name_key": "COS_ACC_ROOF_LIGHTS", "cost_inr": 7000},
                 {"id": "tassels", "name_key": "COS_ACC_TASSELS", "cost_inr": 900}],
 "paint_cost_inr_per_m": 3500,
}
dump("upgrades.json", {"_comment": "Upgrades change real parameters (vehicles-physics section 6) and cosmetics (paint, truck-art decals, accessories). Costs (cal).",
  "version": 1, "upgrades": upgrades, "cosmetics": cosmetics})

finance = {
 "_comment": "Truck finance and dealer pricing (business-economy: truck finance by EMI, daily-accrued interest; Ch1 EMI about Rs 600/day). Rates (cal; research log section 7.4).",
 "version": 1,
 "new_apr": 0.105, "used_apr": 0.14, "tenures_months": [12, 15, 24, 36, 48, 60], "min_down_new": 0.10, "min_down_used": 0.25,
 "processing_fee": 0.01, "missed_emi_penalty_inr": 1500, "repossess_after_missed": 3,
 "depreciation_per_year": 0.08, "depreciation_floor": 0.15, "km_factor_per_lakh_km": 0.025, "condition_weight": 0.35,
 "dealer_margin_used": 0.10, "trade_in_factor": 0.88, "private_sale_factor": 0.93,
 "used_listings_per_dealer": 5, "listing_refresh_days": 7, "used_age_years": [2, 16], "km_per_year": [45000, 85000],
 "starter": {"model": "lp1109", "year": 2010, "odometer_km": 720000, "price_inr": 380000, "cash_inr": 40000, "loan_inr": 250000,
             "apr": 0.14, "tenure_months": 15, "condition": 0.62, "body": "open_highside", "paint": "sahyadri_orange"},
}
dump("finance.json", finance)
print("ok")
