"""Stage 4 code / UI text rows (errors, memos, screens). Data-owned rows
(skills, achievements, tags, quests, dialogue) come from
tools/career/gen_career_data.py.

    python3 tools/loc/upsert_rows.py tools/loc/rows/stage4_text.py
Row: (key, en, context, tone, max_length[, translator note]).
"""

E = "Error"
ROWS = [
    # --- errors ---------------------------------------------------------------
    ("ERR_CON_ALREADY_LOADED", "The cargo is already loaded.", E, "neutral", 60),
    ("ERR_CON_ALREADY_NEGOTIATED", "You have already made a counter-offer on this load.", E, "neutral", 70),
    ("ERR_CON_BAD_ASK", "That counter-offer is not allowed.", E, "neutral", 60),
    ("ERR_CON_CANNOT_CANCEL", "A loaded contract cannot be cancelled. Deliver it.", E, "neutral", 70),
    ("ERR_CON_DROPS_PENDING", "Drop the part load at {place} first.", E, "neutral", 70),
    ("ERR_CON_DROP_ORDER", "Drops go in route order: next is {place}.", E, "neutral", 70),
    ("ERR_CON_EXPIRED", "This offer has expired.", E, "neutral", 50),
    ("ERR_CON_NEGOTIATION_LOCKED", "Counter-offers unlock with the Contract Negotiation skill.", E, "neutral", 70),
    ("ERR_CON_NOT_ACTIVE", "That contract is not active.", E, "neutral", 50),
    ("ERR_CON_NOT_ELIGIBLE", "You cannot take this load: {reason}", E, "neutral", 90),
    ("ERR_CON_NOT_LOADED", "Load the cargo at the pickup first.", E, "neutral", 60),
    ("ERR_CON_NO_EXTENSIONS", "No deadline extensions left on this contract.", E, "neutral", 60),
    ("ERR_CON_TOO_MANY", "You can run {count} contract(s) at a time.", E, "neutral", 60),
    ("ERR_CON_TRUCK_BUSY", "This truck is already on a contract.", E, "neutral", 60),
    ("ERR_CON_UNKNOWN", "That contract no longer exists.", E, "neutral", 50),
    ("ERR_CON_UNKNOWN_PLACE", "There is no job board here.", E, "neutral", 50),
    ("ERR_CON_WRONG_PLACE", "This has to be done at {place}.", E, "neutral", 60),
    ("ERR_DIY_LOCKED", "Learn {skill} to do this yourself.", E, "neutral", 60),
    ("ERR_DIY_NO_FAILURE", "Nothing has failed on that part.", E, "neutral", 50),
    ("ERR_DIY_SKILL_TOO_LOW", "Needs DIY level {need} (you have {have}).", E, "neutral", 60),
    ("ERR_FUEL_TANK_FULL", "The tank is already full.", E, "neutral", 40),
    ("ERR_RPG_ATTRIBUTE_MAXED", "That attribute is at its maximum.", E, "neutral", 50),
    ("ERR_RPG_BACKGROUND_LOCKED", "Your background is fixed after the first contract.", E, "neutral", 70),
    ("ERR_RPG_NO_ATTRIBUTE_POINTS", "No attribute points to spend.", E, "neutral", 50),
    ("ERR_RPG_NO_SKILL_POINTS", "No skill points to spend.", E, "neutral", 50),
    ("ERR_RPG_SKILL_LOCKED", "Skill locked: {reason}", E, "neutral", 80),
    ("ERR_RPG_SKILL_MAXED", "That skill is fully learned.", E, "neutral", 50),
    ("ERR_RPG_SPEC_ALREADY", "You already have that specialisation.", E, "neutral", 50),
    ("ERR_RPG_SPEC_LOCKED", "Specialisation locked: {reason}", E, "neutral", 80),
    ("ERR_RPG_UNKNOWN_ATTRIBUTE", "Unknown attribute.", E, "neutral", 40),
    ("ERR_RPG_UNKNOWN_BACKGROUND", "Unknown background.", E, "neutral", 40),
    ("ERR_RPG_UNKNOWN_REST", "Unknown rest option.", E, "neutral", 40),
    ("ERR_RPG_UNKNOWN_SKILL", "Unknown skill.", E, "neutral", 40),
    ("ERR_RPG_UNKNOWN_SPEC", "Unknown specialisation.", E, "neutral", 40),
    ("ERR_STORY_ALREADY_STARTED", "The story has already started.", E, "neutral", 50),
    ("ERR_STORY_BAD_CHOICE", "Pick one of the answers.", E, "neutral", 40),
    ("ERR_STORY_NO_DIALOGUE", "Nobody is talking to you.", E, "neutral", 40),
    ("ERR_TOLL_UNKNOWN_PLAZA", "Unknown toll plaza.", E, "neutral", 40),
    # --- ledger memos ------------------------------------------------------------
    ("FIN_MEMO_CONTRACT_PENALTY", "Contract penalty", "Ledger memo", "neutral", 32),
    ("FIN_MEMO_DIY_PARTS", "Parts for DIY repair", "Ledger memo", "neutral", 32),
    ("FIN_MEMO_OVERLOAD_FINE", "Overload fine (RTO)", "Ledger memo", "neutral", 32),
    ("FIN_MEMO_REST_STAY", "Vishram Ghar stay", "Ledger memo", "neutral", 32),
    # --- contract rows and reasons -------------------------------------------------
    ("CON_DETAIL_CARGO", "Cargo", "Contract detail row label", "neutral", 20),
    ("CON_DETAIL_CUSTOMER", "Shipper", "Contract detail row label: who pays", "neutral", 20),
    ("CON_DETAIL_CONSIGNEE", "Consignee", "Contract detail row label: who receives", "neutral", 20),
    ("CON_DETAIL_FUEL", "Diesel (estimate)", "Contract detail row label", "neutral", 24),
    ("CON_DETAIL_PER_KM", "Pay per km", "Contract detail row label", "neutral", 20),
    ("CON_DETAIL_PROFIT", "Profit (estimate)", "Contract detail row label", "neutral", 24),
    ("CON_DETAIL_RELATIONSHIP", "Shipper trust", "Contract detail row label: customer relationship -100..100", "neutral", 24),
    ("CON_DETAIL_REWARD", "Freight", "Contract detail row label: agreed payment", "neutral", 20),
    ("CON_DETAIL_TOLLS", "Tolls (FASTag)", "Contract detail row label", "neutral", 24),
    ("CON_DETAIL_VCLASS", "Truck class", "Contract detail row label", "neutral", 20),
    ("CON_DETAIL_XP", "XP (estimate)", "Contract detail row label", "neutral", 20),
    ("CON_REASON_BODY", "your truck's body cannot carry {cargo}", "Ineligibility reason (lower case: follows a colon)", "neutral", 60),
    ("CON_REASON_DROPS", "{count} drops need the Multi-Stop skill", "Ineligibility reason", "neutral", 60),
    ("CON_REASON_NEEDS_TRACTOR", "needs a tractor-trailer", "Ineligibility reason", "neutral", 60),
    ("CON_REASON_NO_TRUCK", "you have no truck free", "Ineligibility reason", "neutral", 60),
    ("CON_REASON_SKILL", "needs the skill for {skill}", "Ineligibility reason; skill = contract type name", "neutral", 60),
    ("CON_REASON_TIER", "opens at level {level}", "Ineligibility reason", "neutral", 60),
    ("CON_REASON_TOO_HEAVY", "too heavy for your truck", "Ineligibility reason", "neutral", 60),
    ("CON_STEP_DELIVER", "Deliver at {place}", "Active job next step", "neutral", 48),
    ("CON_STEP_DROP", "Drop part load at {place}", "Active job next step", "neutral", 48),
    ("CON_STEP_PICKUP", "Pick up at {place}", "Active job next step", "neutral", 48),
    ("CON_VALUE_HOURS", "{value} h", "Duration in game hours", "neutral", 10),
    ("CON_VALUE_MONEY_RANGE", "{lo} to {hi}", "Money range; lo/hi are formatted amounts", "neutral", 40),
    ("CON_VALUE_TOLL_REIMBURSED", "Paid by shipper", "Tolls reimbursed by the customer", "neutral", 24),
    # --- profile -------------------------------------------------------------------
    ("PRF_STAT_CUSTOMERS", "Customers served", "Profile stat label", "neutral", 24),
    ("PRF_STAT_DELIVERIES", "Deliveries", "Profile stat label", "neutral", 24),
    ("PRF_STAT_DIY", "DIY repairs", "Profile stat label", "neutral", 24),
    ("PRF_STAT_INCOME", "Freight earned", "Profile stat label", "neutral", 24),
    ("PRF_STAT_KM", "Distance delivered", "Profile stat label", "neutral", 24),
    ("PRF_STAT_ON_TIME", "On time", "Profile stat label", "neutral", 24),
    ("PRF_STAT_REGIONS", "Regions delivered", "Profile stat label", "neutral", 24),
    ("PRF_STAT_TONNES", "Tonnes delivered", "Profile stat label", "neutral", 24),
    # --- delivery result -----------------------------------------------------------
    ("RES_BASE", "Agreed freight", "Delivery result row", "neutral", 24),
    ("RES_DAMAGE", "Cargo damage", "Delivery result row", "neutral", 24),
    ("RES_DOCK", "Precision docking", "Delivery result row", "neutral", 24),
    ("RES_EARLY", "Early bonus", "Delivery result row", "neutral", 24),
    ("RES_LATE", "Late penalty", "Delivery result row", "neutral", 24),
    ("RES_PAYMENT", "Paid to you", "Delivery result row: final payment", "neutral", 24),
    ("RES_TOLLS", "Tolls reimbursed", "Delivery result row", "neutral", 24),
    ("RES_XP", "Experience", "Delivery result row", "neutral", 24),
    ("RES_BONUS_NIGHT", "Night run", "XP bonus chip", "neutral", 20),
    ("RES_BONUS_RAIN", "Rain", "XP bonus chip", "neutral", 20),
    ("RES_BONUS_GHAT", "Ghat", "XP bonus chip", "neutral", 20),
    ("RES_BONUS_ZERO_DAMAGE", "No damage", "XP bonus chip", "neutral", 20),
    ("RES_BONUS_EARLY", "Early", "XP bonus chip", "neutral", 20),
    ("RES_BONUS_REPEAT", "Repeat lane", "XP chip: repeat-lane reduction", "neutral", 20),
    ("RES_BONUS_FIRST_CUSTOMER", "New customer", "XP bonus chip", "neutral", 20),
    # --- RPG formats and lock reasons ---------------------------------------------------
    ("RPG_FMT_NUMBER", "{value}", "Signed number in a skill effect line", "neutral", 10),
    ("RPG_FMT_PERCENT", "{value} %", "Signed percentage; value already has its sign", "neutral", 10, "Keep the space or not per your locale."),
    ("RPG_FMT_PERCENT_POINTS", "{value} pts", "Interest-rate change in percentage points", "neutral", 12),
    ("RPG_SKILL_LOCK_ATTRIBUTE", "needs {attribute} {value}", "Skill lock reason", "neutral", 40),
    ("RPG_SKILL_LOCK_LATER_STAGE", "arrives with the business update", "Skill lock reason: the feature is not in the game yet", "neutral", 50),
    ("RPG_SKILL_LOCK_LEVEL", "opens at level {level}", "Skill lock reason", "neutral", 40),
    ("RPG_SKILL_LOCK_TREE_POINTS", "needs {points} points in this tree (you have {have})", "Skill lock reason", "neutral", 60),
]

C = "Cargo type name"
ROWS += [
    ("CARGO_SOYBEAN", "Soybean", C, "neutral", 24),
    ("CARGO_TUR", "Tur dal (pigeon pea)", C, "neutral", 24),
    ("CARGO_ONIONS", "Onions", C, "neutral", 24),
    ("CARGO_SUGARCANE", "Sugarcane", C, "neutral", 24),
    ("CARGO_SUGAR_BAGS", "Sugar bags", C, "neutral", 24),
    ("CARGO_FLY_ASH", "Fly ash", C, "neutral", 24),
    ("CARGO_LIMESTONE", "Limestone", C, "neutral", 24),
    ("CARGO_SALT", "Salt", C, "neutral", 24),
    ("CARGO_COTTON_BALES", "Cotton bales", C, "neutral", 24),
    ("CARGO_JAGGERY", "Jaggery (gur)", C, "neutral", 24),
    ("CARGO_STEEL_REBAR", "Steel rebar", C, "neutral", 24),
    ("CARGO_AUTO_PARTS", "Auto parts", C, "neutral", 24),
    ("CARGO_TEXTILES", "Textiles", C, "neutral", 24),
    ("CARGO_CHEMICAL_DRUMS", "Chemical drums", C, "neutral", 24),
    ("CARGO_PARCELS", "Parcels", C, "neutral", 24),
    ("CARGO_GRAPES", "Grapes", C, "neutral", 24),
]

ROWS += [
    ("FIN_ACCOUNT_INSURANCE", "Insurance", "Ledger account name", "neutral", 24),
    ("FIN_MEMO_CARGO_INSURANCE", "Cargo insurance", "Ledger memo", "neutral", 32),
]

# Driving aids (DriveAids readouts on the driving HUD).
ROWS += [
    ("HUD_AID_BRAKE", "Brakes {celsius} °C (fade {fade} °C)", "HUD aid: brake temperature gauge; {celsius}/{fade} integers", "neutral", 36),
    ("HUD_AID_ECO_IN", "Eco band {lo}-{hi} rpm", "HUD aid: engine speed inside economy band; rpm integers", "neutral", 32),
    ("HUD_AID_ECO_LOW", "Below eco band: shift down", "HUD aid: engine speed below economy band", "neutral", 32),
    ("HUD_AID_ECO_HIGH", "Above eco band: shift up", "HUD aid: engine speed above economy band", "neutral", 32),
    ("HUD_AID_ROLLOVER", "Roll risk {percent}%", "HUD aid: rollover risk as percentage of limit", "neutral", 24),
    ("HUD_AID_OFFTRACK", "Trailer cut-in {deg}°", "HUD aid: trailer articulation angle in degrees", "neutral", 28),
    ("HUD_AID_HAZARD_FOG", "Fog ahead: {metres} m visibility", "HUD aid: hazard cue for fog; {metres} integer", "neutral", 36),
    ("HUD_AID_HAZARD_WET", "Wet road: longer braking", "HUD aid: hazard cue in rain", "neutral", 32),
    ("HUD_AID_HAZARD_NIGHT", "Night: watch for unlit vehicles", "HUD aid: hazard cue at night", "neutral", 36),
    ("HUD_AID_HAZARD_CLEAR", "Road clear", "HUD aid: no hazard cue", "neutral", 24),
    ("HUD_AID_REVERSE", "Rear swings {side} ({deg}°)", "HUD aid: reversing path; {side} is a direction word", "neutral", 32),
    ("HUD_AID_SIDE_STRAIGHT", "straight", "Direction word inside HUD_AID_REVERSE", "neutral", 12),
    ("HUD_AID_SIDE_LEFT", "left", "Direction word inside HUD_AID_REVERSE", "neutral", 12),
    ("HUD_AID_SIDE_RIGHT", "right", "Direction word inside HUD_AID_REVERSE", "neutral", 12),
    ("HUD_AID_COUPLED", "Trailer coupled", "HUD aid: coupling status", "neutral", 24),
    ("HUD_AID_UNCOUPLED", "Trailer not coupled", "HUD aid: coupling status warning", "neutral", 24),
    ("HUD_AID_DIFF_ON", "Diff lock on", "HUD aid: differential lock engaged", "neutral", 24),
    ("HUD_AID_DIFF_ADVISE", "Loose surface: engage diff lock", "HUD aid: advice to lock the differential", "neutral", 36),
    ("HUD_AID_DIFF_OK", "Diff lock not needed", "HUD aid: no differential lock needed", "neutral", 28),
    ("HUD_AID_SLOSH", "Tank surge {percent}%", "HUD aid: liquid slosh as percentage of limit", "neutral", 24),
    ("HUD_AID_ENVELOPE", "Load envelope {width} m × {height} m", "HUD aid: oversize load dimensions; decimals", "neutral", 36),
    ("HUD_AID_SMOOTH", "Smoothness {percent}%", "HUD aid: driving smoothness for fragile cargo", "neutral", 24),
]

# Garage planning rows (Financial / Maintenance Planning skills).
ROWS += [
    ("GAR_VALUE_DAYS", "{value} days", "Duration in game days; {value} integer", "neutral", 16),
    ("GAR_PLAN_EMI_IN", "Next EMI in", "Garage planning row label (Financial Planning skill)", "neutral", 24),
    ("GAR_PLAN_CASH_AFTER_EMI", "Cash after next EMI", "Garage planning row label; value is money, may be negative", "neutral", 28),
    ("GAR_PLAN_NEXT_SERVICE", "Next service", "Garage planning row label (Maintenance Planning skill)", "neutral", 24),
    ("GAR_PLAN_SERVICE_IN", "{part} in {km} km", "Garage planning value; {part} is a component name, {km} integer (negative = overdue)", "neutral", 32),
]

# Route planner modes on contract detail (Route Planning skill).
ROWS += [
    ("CON_ROUTE_FASTEST", "Fastest route", "Contract detail row label", "neutral", 24),
    ("CON_ROUTE_SHORTEST", "Shortest route", "Contract detail row label", "neutral", 24),
    ("CON_VALUE_ROUTE", "{km} km, {hours} h", "Route summary; {km} integer, {hours} decimal", "neutral", 20),
]

ROWS += [
    ("RPG_EFFECT_LATER_STAGE", "(active from Stage {stage})", "Suffix on a skill effect line whose system arrives in a later stage; {stage} integer", "neutral", 28),
]
