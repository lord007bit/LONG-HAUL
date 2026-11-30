"""Stage 6 C: drive-in yards (workshop, dealer, depot) and freight docks.

    python3 tools/loc/upsert_rows.py tools/loc/rows/stage6_yards.py
Row: (key, en, context, tone, max_length).
"""
ROWS = [
    ("HUD_YARD_WORKSHOP", "Workshop yard. Press {key} to take the truck in.", "Driving HUD toast on entering a workshop yard; key = garage key", "neutral", 70),
    ("HUD_YARD_DEALER", "Dealer yard. Press {key} to look at trucks.", "Driving HUD toast on entering a truck dealer's yard; key = garage key", "neutral", 70),
    ("HUD_YARD_DEPOT", "Depot plot for lease or sale. Press {key} for depots.", "Driving HUD toast on entering a depot plot's yard; key = garage key (opens the business screen on the depots tab)", "neutral", 70),
    ("HUD_YARD_DEPOT_OWN", "Your depot: {depot}. Press {key} to manage it.", "Driving HUD toast on entering the yard of the company's own (leased or bought) depot; depot = depot name, key = garage key", "warm", 80),
    ("HUD_DOCK_GO_LOAD", "Load at {site}: drive into its yard and stop.", "Driving HUD toast on entering the pickup town; site = the shipper's site name", "neutral", 80),
    ("HUD_DOCK_GO_UNLOAD", "Unload at {site}: drive into its yard. Reverse into the marked bay for the docking bonus.", "Driving HUD toast on entering the delivery town; site = the consignee's site name", "neutral", 110),
    ("HUD_DOCK_REVERSE", "{site}: reverse into the yellow bay and stop.", "Driving HUD toast on entering the dock yard where cargo is waiting to be loaded or unloaded", "neutral", 80),
    ("HUD_DOCK_DOCKED", "Docked square at the bay.", "Driving HUD toast: the truck was reversed squarely into the dock bay when it unloaded (docking bonus)", "warm", 50),
]
