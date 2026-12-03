"""Stage 8 E5 (item-e-audit G1, G2, G6, G7): HUD redesign, truck controls
(indicators, hazards, headlights, wipers, cruise control, F1 controls help),
gear-shift transition display, contract & fatigue HUD readouts, and the
first-run Pehla Load tutorial prompts.

    python3 tools/loc/upsert_rows.py tools/loc/rows/stage8_e5.py
    python3 tools/loc/hindi.py apply tools/loc/rows/stage8_e5.py

HINDI STATUS: DRAFT, PENDING THE OWNER'S REVIEW. The HI cells below follow
the glossary and style guide (Western digits, nuqta forms, natural Hindi
trucking terms).
"""

ACT = "Settings > Controls: action name in key rebinding"
HUD = "Driving HUD"

ROWS = [
    ("SET_ACTION_TOGGLE_HELP", "Controls help", ACT, "neutral", 32),
    ("SET_ACTION_INDICATOR_LEFT", "Left indicator", ACT, "neutral", 32),
    ("SET_ACTION_INDICATOR_RIGHT", "Right indicator", ACT, "neutral", 32),
    ("SET_ACTION_HAZARD_LIGHTS", "Hazard lights", ACT, "neutral", 32),
    ("SET_ACTION_HEADLIGHT_MODE", "Headlight mode", ACT, "neutral", 32),
    ("SET_ACTION_WIPERS", "Wipers", ACT, "neutral", 32),
    ("SET_ACTION_CRUISE_TOGGLE", "Cruise control", ACT, "neutral", 32),
    ("HUD_GEAR_SHIFT", "{from}→{to}", "Gear indicator while shifting between gears", "neutral", 10,
     "Keep {from} and {to} with the arrow between them."),
    ("HUD_UNIT_KMH", "km/h", HUD, "neutral", 8),
    ("HUD_UNIT_RPM100", "×100 rpm", HUD, "neutral", 12),
    ("HUD_FUEL_SHORT", "Fuel", HUD, "neutral", 10),
    ("HUD_AIR_SHORT", "Air", HUD, "neutral", 10),
    ("HUD_FATIGUE_SHORT", "Fatigue", HUD, "neutral", 12),
    ("HUD_CRUISE_BADGE", "CC {kmh}", "Cruise control lamp with set speed in km/h", "neutral", 12),
    ("HUD_CRUISE_SET", "Cruise control: {kmh} km/h", "Toast when cruise control latches", "neutral", 40),
    ("HUD_CRUISE_OFF", "Cruise control off", "Toast when cruise control disengages", "neutral", 32),
    ("HUD_LIGHTS_AUTO", "Lights: Auto", "Toast / lamp when headlights are automatic", "neutral", 24),
    ("HUD_LIGHTS_ON", "Lights: Dipped", "Toast / lamp when low-beam headlights are on", "neutral", 24),
    ("HUD_LIGHTS_HIGH", "Lights: High beam", "Toast / lamp when high-beam headlights are on", "neutral", 24),
    ("HUD_LIGHTS_OFF", "Lights: Off", "Toast / lamp when headlights are switched off", "neutral", 24),
    ("HUD_WIPERS_AUTO", "Wipers: Auto", "Toast when wipers are in automatic rain mode", "neutral", 24),
    ("HUD_WIPERS_ON", "Wipers: On", "Toast when wipers are forced on", "neutral", 24),
    ("HUD_WIPERS_OFF", "Wipers: Off", "Toast when wipers are switched off", "neutral", 24),
    ("HUD_CONTRACT_HEAD", "{cargo} · {to}", "HUD active contract card header", "neutral", 44),
    ("HUD_CONTRACT_DEADLINE", "{hours} h left", "HUD active contract remaining hours (decimal)", "neutral", 20),
    ("HUD_CONTRACT_LATE", "Overdue {hours} h", "HUD active contract overdue hours (decimal)", "neutral", 24),
    ("HUD_HELP_CHIP", "{key} Controls", "Small caption telling the player which key toggles controls help", "neutral", 20),
    ("HUD_TUT_TITLE", "First Load — Getting Started", "Tutorial banner title during Pehla Load", "warm", 40),
    ("HUD_TUT_CALL", "Park and press {journal} to open the journal and hear Datta's hand-over.",
     "First-run tutorial step 1: answer Datta's waiting call", "friendly", 96),
    ("HUD_TUT_JOBS", "Press {jobs} to open the job board and accept your first freight contract ({journal} journal).",
     "First-run tutorial step 2: open the job board and take a contract", "friendly", 110),
    ("HUD_TUT_DRIVE", "Release parking brake ({park}), drive with {acc}/{brake} and {left}/{right}, or press {map} to plot a route.",
     "First-run tutorial step 3: basic truck driving controls", "friendly", 130),
    ("HUD_TUT_ROUTE", "Press {map} to open the map and set a GPS route to your contract town ({cam} camera, {help} all keys).",
     "First-run tutorial step 4: plot a route on the map", "friendly", 120),
    ("HUD_TUT_HAUL", "Follow the GPS route to load and deliver your cargo ({help} controls, {journal} journal).",
     "First-run tutorial step 5: follow the GPS to complete Pehla Load", "friendly", 110),
]

HI = {
    "SET_ACTION_TOGGLE_HELP": "कंट्रोल मदद",
    "SET_ACTION_INDICATOR_LEFT": "बायाँ इंडिकेटर",
    "SET_ACTION_INDICATOR_RIGHT": "दायाँ इंडिकेटर",
    "SET_ACTION_HAZARD_LIGHTS": "हैज़र्ड लाइट",
    "SET_ACTION_HEADLIGHT_MODE": "हेडलाइट मोड",
    "SET_ACTION_WIPERS": "वाइपर",
    "SET_ACTION_CRUISE_TOGGLE": "क्रूज़ कंट्रोल",
    "HUD_GEAR_SHIFT": "{from}→{to}",
    "HUD_UNIT_KMH": "किमी/घं",
    "HUD_UNIT_RPM100": "×100 आरपीएम",
    "HUD_FUEL_SHORT": "डीज़ल",
    "HUD_AIR_SHORT": "हवा",
    "HUD_FATIGUE_SHORT": "थकान",
    "HUD_CRUISE_BADGE": "क्रूज़ {kmh}",
    "HUD_CRUISE_SET": "क्रूज़ कंट्रोल: {kmh} किमी/घं",
    "HUD_CRUISE_OFF": "क्रूज़ कंट्रोल बंद",
    "HUD_LIGHTS_AUTO": "लाइट: ऑटो",
    "HUD_LIGHTS_ON": "लाइट: लो बीम",
    "HUD_LIGHTS_HIGH": "लाइट: हाई बीम",
    "HUD_LIGHTS_OFF": "लाइट: बंद",
    "HUD_WIPERS_AUTO": "वाइपर: ऑटो",
    "HUD_WIPERS_ON": "वाइपर: चालू",
    "HUD_WIPERS_OFF": "वाइपर: बंद",
    "HUD_CONTRACT_HEAD": "{cargo} · {to}",
    "HUD_CONTRACT_DEADLINE": "{hours} घं बाकी",
    "HUD_CONTRACT_LATE": "{hours} घं देरी",
    "HUD_HELP_CHIP": "{key} कंट्रोल",
    "HUD_TUT_TITLE": "पहला लोड — शुरुआत",
    "HUD_TUT_CALL": "गाड़ी रोककर डायरी खोलने और दत्ता की बात सुनने के लिए {journal} दबाएँ।",
    "HUD_TUT_JOBS": "जॉब बोर्ड खोलकर पहला भाड़ा लेने के लिए {jobs} दबाएँ ({journal} डायरी)।",
    "HUD_TUT_DRIVE": "पार्किंग ब्रेक ({park}) हटाएँ, {acc}/{brake} और {left}/{right} से चलाएँ, या नक्शे के लिए {map} दबाएँ।",
    "HUD_TUT_ROUTE": "नक्शा खोलकर जीपीएस रास्ता चुनने के लिए {map} दबाएँ ({cam} कैमरा, {help} सभी कुंजियाँ)।",
    "HUD_TUT_HAUL": "लोड उठाने और पहुँचाने के लिए जीपीएस रास्ते पर चलें ({help} कंट्रोल, {journal} डायरी)।",
}
