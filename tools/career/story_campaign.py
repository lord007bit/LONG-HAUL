"""Campaign "Purana Sathi" (story-characters.md): data for game/Data/Career/story.json.

Imported by gen_career_data.py, which owns MasterText.csv rows. Every line is a
String ID with English text, speaker, tone, context and a translator note.

Dialogue DSL (dlg()):
    ("speaker", "text")                        a spoken line
    ("speaker", "text", {"tone":..., "effects": [...]})
    {"choice": [(label, effects, [steps], requires?)], "prompt": ("player", "text")}
    {"branch": [(condition, [steps]), ..., (None, [steps])]}
Choices and branches re-join the next step; the last step ends the dialogue.
"""
from __future__ import annotations

SPEAKERS = {
    "player": ("You", "The player character (renameable; male or female). Keep lines gender-neutral."),
    "datta": ("Datta (father)", "Dattatray Jadhav, retired driver, Marathwada. Quiet, proud, carries guilt. Calls the player 'bala' (child, affectionate)."),
    "kulwant": ("Ustad-ji", "Sardar Kulwant Singh Gill, 30-year veteran, Punjabi roots, raised in Nagpur. Warm, blunt, teacherly. 'Puttar' = child (affectionate). 'Ustad-ji' is an honorific; keep it."),
    "anwar": ("Anwar Shaikh", "Mechanic, Solapur transport nagar. Dakhini flavour, playful, honest about engines."),
    "sunanda": ("Sunanda-tai", "Owner of Sahyadri Dhaba on NH65. Motherly and sharp. 'Tai' = elder sister (respectful)."),
    "patil": ("Patil Seth", "Bhaskar Patil, Patil Roadlines, Solapur. Charming, pragmatic, cuts corners. 'Seth' = businessman (honorific)."),
    "kavita": ("Kavita Deshmukh", "Founder of MalGaadi, a fictional Pune freight app. Crisp, idealistic, mixes English and Marathi."),
    "mehta": ("Hiralal Mehta", "Chairman, Mehta Cargo Movers, Ahmedabad (fictional). Polite, patient, believes in scale. Not a villain."),
    "lakshmi": ("Lakshmi Reddy", "Supply-chain head at a Hyderabad pharma company. Precise, demanding, fair."),
    "ramesh": ("Ramesh Gowda", "Hubballi cotton and chilli trader. Tests respect; warm once trusted. 'Namaskara' is a Kannada greeting."),
    "sandy": ("Sandy", "Sandeep Waghmare, first employee, young driver from Latur. Eager, cocky, good-hearted."),
    "gurpreet": ("Gurpreet Kaur", "Kulwant's niece, ex-army transport officer, later operations manager. Direct and organised."),
    "more": ("Inspector More", "Arvind More, highway police / RTO. Dry, neither villain nor saint."),
    "broker": ("Mandi broker", "Commission agent at an APMC mandi. Brisk, streetwise."),
    "babu": ("Babu Rao", "An old driver, friend of Datta. Tired and proud."),
    "shinde": ("Shinde Kaka", "Cane farmer near Yedshi. Practical, worried about the crushing queue."),
    "vitthal": ("Vitthal", "Cotton farmer near Karanja, Vidarbha. Soft-spoken, under debt."),
    "pujari": ("Temple trust", "Volunteer coordinator at the Tuljapur temple trust. Respectful, busy."),
    "doctor": ("Dr. Kamble", "Civil-hospital doctor in Beed. Urgent, calm."),
    "teacher": ("Meena-bai", "Zilla Parishad school teacher near Ausa. Gentle, determined."),
    "driver": ("Fleet driver", "One of the company's drivers (generic). Respectful to the owner."),
    "radio": ("Radio", "News bulletin on the cab radio. Neutral, factual."),
}
REL_TRACKS = ["datta", "kulwant", "anwar", "sunanda", "patil", "kavita", "mehta", "lakshmi", "ramesh", "sandy", "gurpreet", "more"]
DEFAULT_TONE = {"datta": "warm", "kulwant": "warm", "anwar": "playful", "sunanda": "warm", "patil": "smooth", "kavita": "crisp",
                "mehta": "formal", "lakshmi": "formal", "ramesh": "measured", "sandy": "eager", "gurpreet": "firm", "more": "dry",
                "player": "neutral", "radio": "neutral"}
def char_id(speaker: str) -> str:
    """MasterText `_speaker` value: the character ID (localization-architecture section 6)."""
    return f"char.{speaker}"


NOTE = "Original fiction; real places as settings, fictional companies. Keep the register plain and warm (story-characters section 6)."


class Builder:
    def __init__(self, row):
        self.row = row
        self.dialogues: dict = {}

    # -- dialogue graphs ------------------------------------------------------------
    def dlg(self, did: str, chapter: int, steps: list, ctx: str = "") -> str:
        self._did = did
        short = did[len(f"ch{chapter}_"):] if did.startswith(f"ch{chapter}_") else did
        self._prefix = f"DLG_CH{chapter:02d}_{short.upper()}" if chapter > 0 else f"DLG_SIDE_{short.upper()}"
        self._n = 0
        self._c = 0
        self._ctx = ctx or (f"Chapter {chapter} dialogue" if chapter > 0 else "Side story dialogue")
        self._nodes: dict = {}
        first, tails = self._seq(steps)
        for t in tails:
            if "speaker" in t:
                t.pop("next", None)
                t["end"] = True
            else:
                t["next"] = ""
        self.dialogues[did] = {"start": first, "nodes": self._nodes}
        return did

    def _line_key(self) -> str:
        self._n += 1
        return f"{self._prefix}_{self._n:03d}"

    def _add_line(self, speaker: str, text: str, opts: dict) -> dict:
        assert speaker in SPEAKERS, speaker
        key = self.row(self._line_key(), text, f"{self._ctx}; speaker {SPEAKERS[speaker][0]}", opts.get("tone", DEFAULT_TONE.get(speaker, "neutral")),
                       200, " ".join(x for x in (SPEAKERS[speaker][1], opts.get("note", ""), NOTE) if x), char_id(speaker))
        nid = f"n{len(self._nodes) + 1}"
        node = {"speaker": speaker, "line": key}
        if opts.get("effects"):
            node["effects"] = opts["effects"]
        self._nodes[nid] = node
        node["_id"] = nid
        return node

    def _seq(self, steps: list):
        first = None
        tails: list = []
        for st in steps:
            if isinstance(st, tuple):
                node = self._add_line(st[0], st[1], st[2] if len(st) > 2 else {})
                nid = node["_id"]
                self._link(tails, nid)
                first = first or nid
                tails = [node]
            elif "choice" in st:
                sp, prompt = st["prompt"]
                node = self._add_line(sp, prompt, st.get("opts", {}))
                nid = node["_id"]
                self._link(tails, nid)
                first = first or nid
                tails = []
                node["choices"] = []
                for i, ch in enumerate(st["choice"]):
                    label, effects, sub = ch[0], ch[1], ch[2]
                    req = ch[3] if len(ch) > 3 else None
                    self._c += 1
                    ck = self.row(f"{self._prefix}_C{self._c:02d}", label, f"{self._ctx}; dialogue choice (the player's reply)", "neutral", 80,
                                  f"{SPEAKERS['player'][1]} {NOTE}", char_id("player"))
                    c = {"text": ck}
                    if effects:
                        c["effects"] = effects
                    if req:
                        c["requires"] = req
                    node["choices"].append(c)
                    if sub:
                        sf, st_tails = self._seq(sub)
                        c["next"] = sf
                        tails.extend(st_tails)
                    else:
                        tails.append(c)
            elif "branch" in st:
                nid = f"n{len(self._nodes) + 1}"
                router = {"branch": [], "_id": nid}
                self._nodes[nid] = router
                self._link(tails, nid)
                first = first or nid
                tails = []
                for cond, sub in st["branch"]:
                    sf, st_tails = self._seq(sub)
                    e = {"next": sf}
                    if cond:
                        e["requires"] = cond
                    router["branch"].append(e)
                    tails.extend(st_tails)
        return first, tails

    @staticmethod
    def _link(tails: list, nid: str) -> None:
        for t in tails:
            t["next"] = nid

    def finish(self) -> dict:
        for d in self.dialogues.values():
            for n in d["nodes"].values():
                n.pop("_id", None)
        return self.dialogues


def build(row) -> dict:
    """Returns the story.json document; `row(key, en, ctx, tone, max_len, note, speaker)` registers text."""
    B = Builder(row)
    D = B.dlg

    for s, (name, note) in SPEAKERS.items():
        row(f"DLG_SPEAKER_{s.upper()}", name, "Dialogue speaker name", "neutral", 24, note, char_id(s))

    # ---------------------------------------------------------------- chapters
    chapters = []
    for n, title, sub in [
        (1, "First Mile", "The truck must earn its EMI this month."),
        (2, "Independent Driver", "Your father taught me the Kasara ghat. Now I teach you."),
        (3, "A Name on the Road", "Reputation becomes currency."),
        (4, "First Fleet", "A company is just a promise many drivers keep for you."),
        (5, "Beyond the Highway", "Bigger roads, bigger rivals."),
        (6, "The Empire", "What kind of company will you leave behind?"),
    ]:
        chapters.append({"n": n, "title_key": row(f"STORY_CH{n}_TITLE", title, "Chapter title (chapter card, journal)", "proud", 32),
                         "subtitle_key": row(f"STORY_CH{n}_SUBTITLE", sub, "Chapter card subtitle", "warm", 80)})

    # ---------------------------------------------------------------- messages
    messages = {}

    def msg(mid: str, frm: str, text: str) -> str:
        messages[mid] = {"from": frm, "key": row(f"MSG_{mid.upper()}", text, f"Phone message from {SPEAKERS[frm][0]}",
                                                 DEFAULT_TONE.get(frm, "neutral"), 220, f"{SPEAKERS[frm][1]} Fictional messenger app; short, chatty. {NOTE}", char_id(frm))}
        return mid

    # ---------------------------------------------------------------- story dealer listings
    story_listings = {}

    # ---------------------------------------------------------------- story sites (scripted endpoints only)
    story_sites = {}

    def site(sid: str, place: str, en: str) -> str:
        story_sites[sid] = {"id": sid, "place": place, "name_key": row(f"MAP_SITE_{sid.upper()}", en, "Story location name (contract customer / consignee)", "neutral", 40,
                                                                      "Fictional business at a real place."),
                            "tags": ["story"], "outputs": [], "inputs": []}
        return sid

    for sid, place, en in [
        ("sahyadri_dhaba", "mohol", "Sahyadri Dhaba, NH65"), ("datta_stall", "dharashiv", "Datta's Tea Stall, NH52"),
        ("yedshi_cane", "yedshi", "Shinde Cane Farm, Yedshi"), ("chiplun_market", "chiplun", "Chiplun Wholesale Market"),
        ("dhule_market", "dhule", "Dhule Wholesale Market"), ("south_yard", "yard_bengaluru_nh44", "NH44 South Border Yard"),
        ("chandrapur_cement", "chandrapur", "Chandrapur Cement Works"), ("hubballi_yard", "hubballi", "Gowda Trading Yard, Hubballi"),
        ("sangli_relief", "sangli", "Flood Relief Camp, Sangli"), ("warora_power", "warora", "Vidarbha Power Project Site"),
        ("ratnagiri_mango", "ratnagiri", "Ratnagiri Mango Packhouse"), ("pen_murti", "pen", "Pen Murti Workshops"),
        ("beed_hospital", "beed", "Civil Hospital, Beed"), ("wari_camp", "pandharpur", "Wari Pilgrim Camp, Pandharpur"),
        ("naldurg_bridge", "naldurg", "Naldurg Village Bridge Site"), ("indapur_breakdown", "indapur", "Babu Rao's Truck, Indapur"),
        ("kutch_saltpan", "samakhiali", "Kutch Salt Works"), ("ausa_school", "ausa", "Zilla Parishad School, Ausa"),
        ("akkalkot_stall", "akkalkot", "Shakuntala-tai's Stall, Akkalkot"), ("karanja_farm", "karanja", "Vitthal's Cotton Farm, Karanja"),
        ("kolhapur_gul", "kolhapur", "Kolhapur Gul Market"),
    ]:
        site(sid, place, en)

    # ---------------------------------------------------------------- story contracts
    contracts = {}

    def sc(sid: str, origin: str, dest: str, cargo, frac: float = 0.8, pay: float = 1.2, tags=(), deadline_mul: float = 2.0):
        opts = [cargo] if isinstance(cargo, str) else list(cargo)
        contracts[sid] = {"origin": origin, "dest": dest, "cargo": opts[0], "cargo_options": opts, "weight_frac": frac,
                          "tags": ["story", *tags], "pay_mul": pay, "deadline_mul": deadline_mul}
        return sid

    # ---------------------------------------------------------------- world events
    world_events = {}

    def ev(eid: str, title: str, desc: str, regions: list, days: int, effects: dict, schedule=None, random=None):
        e = {"title_key": row(f"EVT_{eid.upper()}_TITLE", title, "World event title (news ticker, journal)", "neutral", 40),
             "desc_key": row(f"EVT_{eid.upper()}_DESC", desc, "World event description (journal)", "neutral", 200,
                             "Respectful, factual. Festivals are shown as community events, never as obstacles."),
             "regions": regions, "days": days, "effects": effects}
        if schedule:
            e["schedule"] = schedule
        if random:
            e["random"] = random
        world_events[eid] = e

    # Months: 0 = January (compressed year, SimClock.DAYS_PER_MONTH = 6).
    ev("navratri_tuljapur", "Navratri at Tuljapur", "Pilgrims fill the roads to the Tulja Bhavani temple. Festival supplies pay a little more in Marathwada; expect crowds near Tuljapur.",
       ["marathwada"], 5, {"pay_mul": 1.1}, schedule={"month": 9})
    ev("diwali_rush", "Diwali rush", "Shops stock up for Diwali. Warehouses want consumer goods moved fast; boards are busier and pay a little more everywhere.",
       [], 4, {"pay_mul": 1.08, "board_mul": 1.25}, schedule={"month": 10})
    ev("ganeshotsav", "Ganeshotsav", "Ganesh festival across Konkan and Desh. Pandal traffic in the towns; festive loads pay a little more.",
       ["konkan", "desh"], 5, {"pay_mul": 1.08}, schedule={"month": 8})
    ev("ashadhi_wari", "Ashadhi Wari", "Lakhs of warkaris walk to Pandharpur. Roads near the palkhi route are slow; water and food runs are in demand.",
       ["marathwada", "desh"], 5, {"pay_mul": 1.1}, schedule={"month": 6})
    ev("monsoon_flood_desh", "Flooding in Sangli and Kolhapur", "The Krishna and Panchganga are over their banks. Heavy rain in Desh; relief loads pay more, boards are thinner.",
       ["desh"], 4, {"weather": "heavy_rain", "pay_mul": 1.3, "board_mul": 0.8}, random={"chance": 0.35, "months": [7]})
    ev("konkan_cloudburst", "Cloudburst over the Konkan", "Very heavy rain on the coast and the ghats. Watch for waterlogging and landslide diversions.",
       ["konkan"], 2, {"weather": "heavy_rain", "pay_mul": 1.15})
    ev("deccan_rains", "Deccan downpour", "Unseasonal heavy rain over Telangana and Marathwada. Low bridges may be under water.",
       ["southern", "marathwada"], 2, {"weather": "heavy_rain"})
    ev("fuel_shock", "Diesel price shock", "Diesel prices jump overnight. Every kilometre costs more until the market settles.",
       [], 8, {"diesel_mul": 1.25}, random={"chance": 0.2, "months": [1, 2, 3, 4]})
    ev("transport_strike", "Transport strike", "Truckers' associations call a strike over tolls and fuel. Few loads move; those that do pay a premium.",
       [], 4, {"board_mul": 0.5, "pay_mul": 1.35}, random={"chance": 0.15, "months": [0, 3, 10]})

    # ---------------------------------------------------------------- quests
    quests = []

    def obj(event: str, text: str, count: int = 1, where=None, story=None, requires=None, minimum=None, oid: str = "") -> dict:
        o = {"event": event, "count": count, "key": row(oid, text, "Quest objective (journal)", "neutral", 70)}
        if where:
            o["where"] = where
        if story:
            o["story"] = story
        if requires:
            o["requires"] = requires
        if minimum:
            o["min"] = minimum
        return o

    def quest(qid: str, chapter: int, kind: str, title: str, desc: str, objectives: list, after=(), requires=None, start_on=None,
              place: str = "", start_dialogue: str = "", start_message: str = "", start_effects=None, reward=None, title_note: str = ""):
        q = {"id": qid, "chapter": chapter, "kind": kind,
             "title_key": row(f"QST_{qid.upper()}_TITLE", title, "Quest title", "neutral", 40, title_note),
             "desc_key": row(f"QST_{qid.upper()}_DESC", desc, "Quest summary (journal)", "neutral", 240, NOTE),
             "after": list(after), "start_dialogue": start_dialogue, "objectives": objectives, "reward": reward or {"xp": 300}}
        if requires:
            q["requires"] = requires
        if start_on:
            q["start_on"] = start_on
        if place:
            q["place"] = place
        if start_message:
            q["start_message"] = start_message
        if start_effects:
            q["start_effects"] = start_effects
        quests.append(q)

    def at(place: str) -> dict:
        return {"event": "board_opened", "where": {"place": place}}

    def O(qid: str, n: int = 1) -> str:
        return f"QST_{qid.upper()}_OBJ" + ("" if n == 1 else f"_{n}")

    # ===================================================================== CHAPTER 1
    D("ch1_keys", 1, [
        ("datta", "Thirty years this truck fed us. Now she is yours. Treat her gently on the ghats."),
        ("datta", "The EMI comes at the end of the month. Kulkarni Seth at the MIDC has a small load for Tuljapur mandi. Start with that.",
         {"effects": [{"story_contract": "pehla_load"}]}),
        ("player", "I will, Baba. Pehla load, then the next."),
        ("datta", "Check the mirrors twice and the tyres once more than you think. Go, bala."),
    ])
    sc("pehla_load", "dharashiv_midc", "tuljapur_mandi", "fmcg_pallets", 0.6, 1.1)
    D("ch1_mandi", 1, [
        ("broker", "New face? Everybody starts somewhere. Take a mandi load and do it on time."),
        ("broker", "Do two clean runs and the traders will start asking for you by name."),
        ("player", "And the commission?"),
        ("broker", "Same as everyone. The board shows it before you sign. I am a broker, not a thief."),
    ])
    D("ch1_garage", 1, [
        ("anwar", "Datta-bhau's LP1109! Arre, she still has the old paint. Bring her to any workshop and fix what the report shows."),
        ("anwar", "A cheap mistri may find faults that are not there. Learn to tell the difference."),
        ("player", "How do I tell?"),
        ("anwar", "Ask him to show you the part. An honest man is happy to show. You will see who smiles."),
    ])
    D("ch1_sugar", 1, [
        ("shinde", "Crushing season has started and the factory queue is three days long. My cane dries in the field while I wait."),
        ("shinde", "Your father used to carry my cane at night when the queue was shorter. Can you do the same?"),
        ("player", "Load it tonight. I will join the queue before the sun is up."),
        ("shinde", "Watch for tractor trolleys without lights near the factory. Half of Dharashiv is on that road.", {"effects": [{"rel": {"datta": 2}}]}),
    ])
    sc("sugar_cane", "yedshi_cane", "dharashiv_sugar", "sugarcane", 0.9, 1.15)
    D("ch1_patil", 1, [
        ("patil", "So you are Datta's child. I have a regular load for you. A little over the limit, but everyone does it. The money is good."),
        {"prompt": ("player", "What do I tell Patil Seth?"), "choice": [
            ("Accept the overloaded load", [{"flag": "patil_accepted", "value": 1}, {"integrity": -10}, {"story_contract": "patil_overload"}, {"rel": {"patil": 10}}],
             [("patil", "Good. Watch for the weighbridge at Solapur. If they stop you, you never met me.")]),
            ("Refuse: I run legal loads", [{"flag": "patil_refused", "value": 1}, {"integrity": 10}, {"rel": {"patil": -5, "datta": 5}}],
             [("patil", "Honest and slow. Your father was the same. We will see how long that lasts.")]),
        ]},
    ])
    sc("patil_overload", "tn_solapur", "tn_pune", "cement", 1.2, 1.35, tags=["overload"])
    D("ch1_yatra", 1, [
        ("pujari", "Navratri begins and the pilgrims are already on the road. The temple kitchen needs oil, rice and sugar before the town closes to trucks."),
        ("pujari", "After the morning aarti the police close the inner roads. Please come early and park where the volunteers show you."),
        ("player", "I will be there before the crowds. Jai Bhavani."),
    ])
    sc("yatra_supplies", "tn_solapur", "tuljapur_mandi", ["grain_bags", "fmcg_pallets"], 0.7, 1.2, deadline_mul=1.5)
    D("ch1_emi", 1, [
        ("datta", "The first EMI is paid. You can register as an owner-operator now."),
        ("datta", "I sat by the phone all day, waiting for the lender to call. He did not call. I am proud of you."),
        ("player", "Next month too, Baba. And the one after."),
    ])
    quest("ch1_pehla_load", 1, "main", "Pehla Load", "Datta has handed you the keys. Deliver the first load from the Dharashiv MIDC to Tuljapur mandi.",
          [obj("contract_completed", "Deliver your first load", oid="QST_CH1_PEHLA_LOAD_OBJ")], start_dialogue="ch1_keys", reward={"xp": 250})
    quest("ch1_mandi_rules", 1, "main", "Mandi Rules", "Learn how the mandi boards work: brokers, commissions and on-time delivery.",
          [obj("contract_completed", "Deliver a load from an APMC mandi", where={"origin_tag": "mandi"}, oid="QST_CH1_MANDI_RULES_OBJ")],
          after=["ch1_pehla_load"], start_dialogue="ch1_mandi", reward={"xp": 700})
    quest("ch1_anwars_garage", 1, "main", "Anwar's Garage", "Anwar Shaikh knew your father's truck. Get her repaired properly at a workshop.",
          [obj("truck_repaired", "Repair a component at a workshop", oid="QST_CH1_GARAGE_OBJ")], after=["ch1_pehla_load"], start_dialogue="ch1_garage", reward={"xp": 600})
    quest("ch1_sugar_season", 1, "main", "Sugar Season", "Crushing season: carry Shinde Kaka's cane from Yedshi to the Dharashiv sugar factory before it dries.",
          [obj("contract_completed", "Deliver Shinde Kaka's cane to the sugar factory", story="sugar_cane", oid=O("ch1_sugar_season"))],
          after=["ch1_mandi_rules"], start_dialogue="ch1_sugar", reward={"xp": 600, "rel": {"datta": 3}})
    quest("ch1_patil_offer", 1, "main", "Patil Seth's Offer", "Bhaskar Patil of Patil Roadlines wants you for a regular load. It is a little over the legal limit.",
          [obj("dialogue_finished", "Give Patil Seth your answer", where={"dialogue": "ch1_patil"}, oid="QST_CH1_PATIL_OBJ")],
          after=["ch1_mandi_rules"], start_dialogue="ch1_patil", reward={"xp": 500})
    quest("ch1_tuljapur_yatra", 1, "main", "Tuljapur Yatra", "The temple kitchen at Tuljapur needs supplies before the Navratri road closures. Deliver early and with care.",
          [obj("contract_completed", "Deliver the festival supplies to Tuljapur", story="yatra_supplies", oid=O("ch1_tuljapur_yatra"))],
          after=["ch1_pehla_load"], requires={"level": 3}, start_dialogue="ch1_yatra", start_effects=[{"world_event": "navratri_tuljapur"}],
          reward={"xp": 800})
    quest("ch1_the_emi", 1, "main", "The EMI", "The lender wants the month's EMI. Pay it and you can register as an owner-operator.",
          [obj("emi_paid", "Pay the month's EMI", oid="QST_CH1_EMI_OBJ")], after=["ch1_pehla_load"],
          reward={"xp": 1000, "flags": {"ch1_complete": 1, "owner_operator": 1}, "end_dialogue": "ch1_emi"})

    # ===================================================================== CHAPTER 2
    D("ch2_ustad", 2, [
        ("sunanda", "Sit, sit. Chai is coming. That Sardarji in the corner has been asking about you all morning."),
        ("kulwant", "So this is Datta's puttar. You have his eyes and, I hope, not his habit of driving without sleep."),
        ("kulwant", "Kulwant Singh Gill. Your father and I shared a cab for eleven years. He taught me the Kasara ghat. Now I teach you."),
        {"prompt": ("player", "Why help me?"), "choice": [
            ("Because you owe Baba?", [{"rel": {"kulwant": 5}}], [("kulwant", "Owe? Ha. He owes me two hundred cups of tea. No, puttar. Because the road is kinder with a teacher.")]),
            ("I can manage alone.", [{"rel": {"kulwant": -2}}], [("kulwant", "Everybody can manage alone until the brakes smell hot on a ghat. Then they wish for company.")]),
        ]},
        ("sunanda", "Listen to him. And eat something. Nobody drives well on an empty stomach.", {"effects": [{"rel": {"sunanda": 5}}]}),
    ])
    D("ch2_papers", 2, [
        ("datta", "Owner-operator is good. A registered company is better: the big shippers only sign with papers."),
        ("datta", "Fifteen thousand for the registration. It feels like a lot. It is the price of being taken seriously."),
    ])
    D("ch2_ghat", 2, [
        ("kulwant", "Onions from Lasalgaon to Vashi, through the Kasara ghat. I will be on the radio the whole way down."),
        ("kulwant", "Low gear before the slope, not on it. Exhaust brake on. Your foot brake is for emergencies, not for comfort."),
        ("player", "And if the brakes fade anyway?"),
        ("kulwant", "Then you remember the escape ramps, and you thank God you listened. But you will not need them today."),
    ])
    sc("ghat_sabak", "lasalgaon_apmc", "vashi_apmc", "onions", 0.8, 1.25)
    D("ch2_ghat_done", 2, [
        ("kulwant", "Not one squeal from the brakes. Your father would have done it faster and worse. Well driven."),
    ])
    D("ch2_chakan", 2, [
        ("datta", "A long run to Chakan. The auto plants pay on time, but they count the minutes. Do not be late at the gate."),
    ])
    sc("chakan_run", "dharashiv_midc", "chakan_auto", "auto_parts", 0.8, 1.2)
    D("ch2_monsoon", 2, [
        ("radio", "Heavy rain warning for Ratnagiri and Raigad. Ghat roads may see landslides. Drivers are advised to travel by daylight."),
        ("kulwant", "Chiplun market wants its grain before the river rises. The Konkan in a cloudburst is no joke. Slow is fast today."),
        ("player", "Headlights on, wipers on, ego off."),
        ("kulwant", "Ha! You will make a trucker yet."),
    ])
    sc("monsoon_run", "tn_pune", "chiplun_market", ["grain_bags", "fmcg_pallets"], 0.8, 1.3)
    D("ch2_upgrade", 2, [
        ("anwar", "Look at these cross-ply tyres. Museum pieces. Radials, a cab fan, a better seat: small things, big difference on a long run."),
        ("anwar", "Whatever you fit, fit it properly. I will not touch a cheap copy."),
    ])
    D("ch2_kavita", 2, [
        ("kavita", "You are the Jadhav driver from Dharashiv? I am Kavita. I run MalGaadi: an app that shows the shipper's rate, the commission and the driver's share. No hidden cuts."),
        ("kavita", "We need honest drivers who deliver on time. The margins are thin, but the payments are fast and nobody plays games."),
        ("patil", "An app! Kavita-tai, trucks run on relationships, not phones. My brokers have fed this road for forty years.", {"tone": "smooth"}),
        {"prompt": ("player", "Whose loads will you take?"), "choice": [
            ("Try MalGaadi's transparent loads", [{"flag": "malgaadi", "value": 1}, {"rel": {"kavita": 15, "patil": -10}}, {"integrity": 5}],
             [("kavita", "Welcome aboard. Your first MalGaadi load is on the Pune board.")]),
            ("Stay with Patil Seth's brokers", [{"flag": "broker", "value": 1}, {"rel": {"patil": 15, "kavita": -5}}],
             [("patil", "Sensible. A load is waiting for you at Solapur transport nagar. My people will look after you.")]),
        ]},
    ])
    sc("malgaadi_run", "tn_pune", "bhiwandi_warehouse", ["parcels", "fmcg_pallets"], 0.7, 1.15)
    sc("broker_run", "tn_solapur", "latur_dal_mill", ["fmcg_pallets", "grain_bags"], 0.8, 1.3)
    quest("ch2_ustad", 2, "main", "The Old Companion", "A stranger at Sunanda-tai's dhaba near Solapur is asking for Datta's child. Open the job board in Solapur.",
          [obj("dialogue_finished", "Meet Ustad-ji at Sahyadri Dhaba", where={"dialogue": "ch2_ustad"}, oid=O("ch2_ustad"))],
          after=["ch1_the_emi", "ch1_patil_offer"], requires={"level": 5}, start_on=at("solapur"), place="solapur", start_dialogue="ch2_ustad",
          start_message=msg("ch2_kulwant_call", "sunanda", "A Sardarji is sitting at my dhaba asking for Datta's child. Says he will wait. Come when you are near Solapur. - Sunanda"),
          reward={"xp": 900, "rel": {"kulwant": 10}})
    quest("ch2_papers", 2, "main", "Papers", "Register your company. The big shippers only sign with registered transporters.",
          [obj("state", "Register your company", requires={"registered": True}, oid=O("ch2_papers"))], after=["ch2_ustad"], start_dialogue="ch2_papers", reward={"xp": 900})
    quest("ch2_ghat_ka_sabak", 2, "main", "Ghat ka Sabak", "Follow Ustad-ji's lesson down the Kasara ghat: Lasalgaon onions to Vashi APMC, in low gear with the exhaust brake.",
          [obj("contract_completed", "Deliver the onions from Lasalgaon to Vashi", story="ghat_sabak", oid=O("ch2_ghat_ka_sabak"))],
          after=["ch2_ustad"], start_dialogue="ch2_ghat", reward={"xp": 1400, "rel": {"kulwant": 10}, "end_dialogue": "ch2_ghat_done"})
    quest("ch2_chakan", 2, "main", "The Long Haul", "Your first long run: auto parts from Dharashiv to the Chakan plants.",
          [obj("contract_completed", "Deliver the auto parts to Chakan", story="chakan_run", oid=O("ch2_chakan"))], after=["ch2_papers"],
          start_dialogue="ch2_chakan", reward={"xp": 1200})
    quest("ch2_monsoon_run", 2, "main", "Monsoon Run", "A cloudburst over the Konkan. Chiplun market needs its grain before the river rises.",
          [obj("contract_completed", "Deliver the grain to Chiplun", story="monsoon_run", oid=O("ch2_monsoon_run"))],
          after=["ch2_ghat_ka_sabak"], requires={"level": 6}, start_dialogue="ch2_monsoon", start_effects=[{"world_event": "konkan_cloudburst"}],
          reward={"xp": 1500, "rel": {"kulwant": 5}})
    quest("ch2_upgrade", 2, "main", "Better Rubber", "Anwar says the old truck deserves better: fit an upgrade at a workshop.",
          [obj("upgrade_installed", "Install an upgrade on your truck", oid=O("ch2_upgrade"))], after=["ch2_chakan"], start_dialogue="ch2_upgrade",
          reward={"xp": 700, "rel": {"anwar": 5}})
    quest("ch2_kavita_app", 2, "main", "Kavita's App", "A Pune start-up, MalGaadi, wants honest drivers. Patil Seth wants you to stay with his brokers. Open the job board in Pune.",
          [obj("dialogue_finished", "Choose between MalGaadi and the brokers", where={"dialogue": "ch2_kavita"}, oid=O("ch2_kavita_app"))],
          after=["ch2_chakan"], start_on=at("pune"), place="pune", start_dialogue="ch2_kavita", reward={"xp": 800})
    quest("ch2_malgaadi_run", 2, "main", "First MalGaadi Load", "Deliver your first MalGaadi load from Pune to Bhiwandi.",
          [obj("contract_completed", "Deliver the MalGaadi parcels to Bhiwandi", story="malgaadi_run", oid=O("ch2_malgaadi_run"))],
          after=["ch2_kavita_app"], requires={"flags": {"malgaadi": 1}}, reward={"xp": 900, "rel": {"kavita": 5}})
    quest("ch2_broker_run", 2, "main", "The Broker's Load", "Patil Seth's brokers have a load waiting at Solapur transport nagar.",
          [obj("contract_completed", "Deliver the broker's load to Latur", story="broker_run", oid=O("ch2_broker_run"))],
          after=["ch2_kavita_app"], requires={"flags": {"broker": 1}}, reward={"xp": 900, "rel": {"patil": 5}})

    # ===================================================================== CHAPTER 3
    ch2_done = {"any": [{"quests": ["ch2_malgaadi_run"]}, {"quests": ["ch2_broker_run"]}], "level": 9}
    D("ch3_name", 3, [
        ("datta", "A trader from Latur called me today. He asked for 'the Jadhav driver who did the monsoon run'. Not for me. For you."),
        ("datta", "A name on the road is worth more than the truck. It takes years to build and one bad week to lose."),
        ("player", "Then I will keep it clean."),
    ])
    D("ch3_jnpa", 3, [
        ("kulwant", "JNPA. The biggest container port in India. You will wait in queues, you will check seals, and you will weigh in at the gate."),
        ("kulwant", "Read every paper twice. A wrong seal number costs more than a late delivery."),
    ])
    sc("jnpa_haul", "jnpa_gate", "chakan_auto", ["machinery", "steel_coil", "electronics"], 0.8, 1.25)
    D("ch3_lakshmi", 3, [
        ("lakshmi", "Lakshmi Reddy. I need medicines in Pune in good condition, and the Deccan is flooding. Many transporters have told me it cannot be done."),
        ("lakshmi", "Keep the load dry and cool, drive smooth, and tell me the truth if something goes wrong. I can forgive delays. I cannot forgive lies."),
        ("player", "You will get a call from me at every stop."),
        ("lakshmi", "Good. Prove it, and there is more work."),
    ])
    sc("thanda_safar", "hyderabad_pharma", "tn_pune", ["pharma", "parcels", "relief_kits"], 0.6, 1.4, deadline_mul=1.8)
    D("ch3_sathi", 3, [
        ("anwar", "Datta-bhau's first truck is rusting behind his stall. The old Purana Sathi. I can make her run again."),
        ("anwar", "Original parts are in the Solapur bazaar, if you know whom to ask. Bring them to the stall and we start."),
        ("player", "Baba will pretend not to care."),
        ("anwar", "And then he will sit in the cab when he thinks nobody is looking."),
    ])
    sc("sathi_parts", "tn_solapur", "datta_stall", "auto_parts", 0.4, 1.0)
    D("ch3_autram", 3, [
        ("datta", "You are taking sugar to Dhule over the Autram ghat? I will come with you as far as Kannad."),
        ("datta", "Drive. I will just watch the road."),
    ])
    sc("autram_run", "dharashiv_sugar", "dhule_market", "sugar_bags", 0.8, 1.2)
    D("ch3_truth", 3, [
        ("datta", "This is the bend. Here. I have not seen it in nine years."),
        ("datta", "Everybody says the brakes failed. They did. But the truck was four tonnes over, and I had driven twenty hours straight."),
        ("datta", "The load was booked by Patil Roadlines. Bhaskar's father. He pushed, and I said yes, because we needed the money."),
        {"prompt": ("player", "Baba..."), "choice": [
            ("It was not your fault.", [{"rel": {"datta": 10}}], [("datta", "It was partly my fault. That is why I am telling you. Do not let anyone push you onto this bend.")]),
            ("Why did you never tell me?", [{"rel": {"datta": 5}}], [("datta", "Because I was ashamed. A father wants to be a story, not a warning.")]),
        ]},
    ])
    D("ch3_confront", 3, [
        ("patil", "I hear you drove your father over the Autram ghat. Touching. Now what do you want from me?"),
        {"prompt": ("player", "How will you face Patil Seth?"), "choice": [
            ("Confront him publicly at the transport nagar", [{"flag": "patil_public", "value": 1}, {"rel": {"patil": -25}}, {"integrity": 5}],
             [("patil", "In front of everyone? You think the road forgets nothing? Fine. Then we are rivals, Jadhav."),
              ("sunanda", "Half the nagar heard that. Be careful, bala. Bhaskar does not lose quietly.")]),
            ("Talk to him privately", [{"flag": "patil_private", "value": 1}, {"rel": {"patil": 10}}],
             [("patil", "My father... I was sixteen. I knew the loads were heavy. Everybody's were."),
              ("patil", "I still run them heavy. Maybe I do not have to. Let me think about it.")]),
        ]},
    ])
    quest("ch3_name", 3, "main", "A Name on the Road", "Clients are asking for you by name. Keep your record clean with on-time deliveries.",
          [obj("contract_completed", "Deliver loads on time", 3, where={"on_time": "true"}, oid=O("ch3_name"))],
          after=["ch2_monsoon_run", "ch2_upgrade"], requires=ch2_done, start_dialogue="ch3_name",
          start_message=msg("ch3_client", "datta", "A trader from Latur asked for you by name today. Not for me. For you. Call me tonight. - Baba"),
          reward={"xp": 1500, "rel": {"datta": 5}})
    quest("ch3_jnpa", 3, "main", "Box Wallah", "Your first port haul: from the JNPA gate to the Chakan plants. Queues, seals and the gate weighbridge.",
          [obj("contract_completed", "Deliver the port load from JNPA to Chakan", story="jnpa_haul", oid=O("ch3_jnpa"))],
          after=["ch3_name"], start_dialogue="ch3_jnpa", reward={"xp": 1800})
    quest("ch3_thanda_safar", 3, "main", "Thanda Safar", "Lakshmi Reddy's trial run: medicines from Hyderabad to Pune through the Deccan floods, in perfect condition.",
          [obj("contract_completed", "Deliver Lakshmi's medicines to Pune", story="thanda_safar", oid=O("ch3_thanda_safar"))],
          after=["ch3_name"], start_on=at("hyderabad"), place="hyderabad", start_dialogue="ch3_lakshmi", start_effects=[{"world_event": "deccan_rains"}],
          start_message=msg("ch3_lakshmi", "lakshmi", "Lakshmi Reddy here. Your name came up for a difficult run. If you are interested, come to Hyderabad."),
          reward={"xp": 2200, "rel": {"lakshmi": 15}})
    quest("ch3_purana_sathi", 3, "main", "Purana Sathi", "Anwar wants to restore Datta's first truck. Bring period parts from the Solapur bazaar to Datta's stall.",
          [obj("contract_completed", "Bring the parts to Datta's stall", story="sathi_parts", oid=O("ch3_purana_sathi"))],
          after=["ch3_name"], start_dialogue="ch3_sathi", reward={"xp": 1200, "flags": {"restoration_started": 1}, "rel": {"anwar": 10, "datta": 5}})
    quest("ch3_dattas_accident", 3, "main", "The Autram Bend", "A sugar load to Dhule over the Autram ghat, with Datta riding along. He has something to tell you.",
          [obj("contract_completed", "Deliver the sugar to Dhule over the Autram ghat", story="autram_run", oid=O("ch3_dattas_accident"))],
          after=["ch3_jnpa", "ch3_purana_sathi"], start_dialogue="ch3_autram", reward={"xp": 2000, "flags": {"truth_known": 1}, "end_dialogue": "ch3_truth"})
    quest("ch3_confront", 3, "main", "Face to Face", "You know who booked the load that broke your father. Face Bhaskar Patil in Solapur.",
          [obj("dialogue_finished", "Face Patil Seth", where={"dialogue": "ch3_confront"}, oid=O("ch3_confront"))],
          after=["ch3_dattas_accident"], start_on=at("solapur"), place="solapur", start_dialogue="ch3_confront", reward={"xp": 1200})

    # ===================================================================== CHAPTER 4
    D("ch4_fleet", 4, [
        ("kulwant", "You cannot drive two trucks, puttar. A company is just a promise many drivers keep for you."),
        ("kulwant", "Buy a second truck. New or used, it does not matter. What matters is who drives it, and how you treat them."),
    ])
    D("ch4_sathi_body", 4, [
        ("anwar", "The engine is done. The cab body is rotten through. The body builders in Namakkal still make the old pattern."),
        ("anwar", "They will send it to the NH44 yard at the southern border. Somebody has to bring it home."),
    ])
    sc("body_namakkal", "south_yard", "datta_stall", "machinery", 0.5, 1.0)
    D("ch4_sathi_done", 4, [
        ("datta", "She looks... she looks like the day I bought her. The same horn. You kept the same horn."),
        ("anwar", "Purana Sathi, back on the road. Datta-bhau, you are allowed to cry. We will not tell anyone."),
        ("datta", "I am not crying. It is the paint smell."),
    ])
    D("ch4_sandy", 4, [
        ("sandy", "Sandeep Waghmare, Latur. Everybody calls me Sandy. Two years on a tempo, one on a ten-wheeler. I can drive anything."),
        ("player", "Anything? How do you drive a ghat at night?"),
        ("sandy", "Fast, before the traffic... no. Low gear. Rest before. I know the answer, I just like the other one better.", {"tone": "playful"}),
        ("kulwant", "Honest, at least. Raw, but honest. I have trained worse.", {"tone": "warm"}),
        ("player", "You are hired, Sandy. Ustad-ji will ride with you for a week.", {"effects": [{"story_driver": "sandy"}, {"rel": {"sandy": 10}}]}),
        ("sandy", "Yes! I mean, thank you. I will not let you down."),
    ])
    D("ch4_hours", 4, [
        ("gurpreet", "Every company sets a driving-hours rule. Legal hours mean rested drivers and fewer trips. Extended hours mean more money and more risk."),
        ("kulwant", "Your father drove twenty hours that night. I do not need to say more."),
        ("sandy", "I can do long hours, no problem! More trips, more bonus, right?"),
        {"prompt": ("player", "What is the company's hours policy?"), "choice": [
            ("Legal hours: drivers rest", [{"hours_policy": "legal"}, {"integrity": 10}, {"flag": "policy_legal", "value": 1}, {"rel": {"kulwant": 10}}],
             [("kulwant", "Good. Slower money is still money. A dead driver earns nothing for anyone.")]),
            ("Extended hours: more trips", [{"hours_policy": "extended"}, {"integrity": -10}, {"flag": "policy_extended", "value": 1}, {"rel": {"kulwant": -10, "sandy": 5}}],
             [("kulwant", "It is your company. I hope you never have to make the phone call I made to your mother.")]),
        ]},
    ])
    D("ch4_night", 4, [
        {"branch": [
            ({"policy": "extended"}, [
                ("gurpreet", "Sandy's truck went off the road near Beed at four in the morning. He is alive. Broken arm, and the load is damaged."),
                ("sandy", "I only closed my eyes for a second. I am sorry. I am so sorry.", {"tone": "sad"}),
                ("datta", "I know that second. Bring the boy home, and think about what you ask of them.",
                 {"effects": [{"cash_inr": -40000}, {"rel": {"sandy": -5, "datta": -5}}, {"flag": "sandy_accident", "value": 1}]}),
            ]),
            (None, [
                ("gurpreet", "The client at Chakan called. Sandy arrived rested, on time, and helped them unload when their forklift broke."),
                ("sandy", "They gave me tea and asked for me next time! Me!", {"tone": "proud"}),
                ("kulwant", "That is what a rested driver looks like. Remember this day.",
                 {"effects": [{"rel": {"sandy": 15}}, {"flag": "sandy_praised", "value": 1}]}),
            ]),
        ]},
    ])
    D("ch4_gurpreet", 4, [
        ("gurpreet", "Gurpreet Kaur. Twelve years in army transport, Ladakh convoys. My uncle says your paperwork is a disaster."),
        ("gurpreet", "I will run operations: schedules, maintenance, reports. You decide the direction. I make sure the trucks get there."),
        ("player", "When can you start?"),
        ("gurpreet", "I started this morning. Your service records are already on my table."),
    ])
    sc("chandrapur_cement", "chandrapur_cement", "butibori_midc", "cement", 0.9, 1.2)
    # A fair first fleet truck: an old sister of the Purana Sathi at the Dharashiv
    # dealer, priced like the starter, so the quest fits a Chapter 4 bank balance
    # (dealer stock is otherwise Rs 10-25 lakh). Any truck counts.
    story_listings["anwar_lp1109"] = {"dealer": "dharashiv", "model": "lp1109", "age_years": 13, "odometer_km": 610000,
                                      "condition": 0.6, "price_inr": 420000}
    quest("ch4_second_truck", 4, "main", "Two Trucks", "Ustad-ji is right: grow the company. Own a second truck. Anwar has found an old LP 1109 at the Dharashiv dealer, priced fairly.",
          [obj("state", "Own two trucks", requires={"trucks": 2}, oid=O("ch4_second_truck"))],
          after=["ch3_confront", "ch3_thanda_safar"], requires={"level": 12}, start_dialogue="ch4_fleet", reward={"xp": 1500},
          start_effects=[{"dealer_listing": "anwar_lp1109"}],
          start_message=msg("ch4_sister_truck", "anwar", "Bhau, the Dharashiv dealer has an old 1109, same year as your Sathi's sister. Engine is honest, I checked it myself. He will hold it at four lakh twenty for you."))
    quest("ch4_sathi_body", 4, "main", "A Body from Namakkal", "The Purana Sathi's new cab body has arrived at the NH44 south border yard. Bring it to Datta's stall.",
          [obj("contract_completed", "Bring the cab body to Datta's stall", story="body_namakkal", oid=O("ch4_sathi_body"))],
          after=["ch4_second_truck"], start_dialogue="ch4_sathi_body",
          reward={"xp": 1800, "flags": {"sathi_restored": 1}, "rel": {"datta": 10, "anwar": 10}, "end_dialogue": "ch4_sathi_done"})
    quest("ch4_sandy", 4, "main", "The Interview", "A young driver from Latur wants a job. Interview him in Latur.",
          [obj("dialogue_finished", "Interview Sandy", where={"dialogue": "ch4_sandy"}, oid=O("ch4_sandy"))],
          after=["ch4_second_truck"], requires={"registered": True}, start_on=at("latur"), place="latur", start_dialogue="ch4_sandy", reward={"xp": 1000})
    quest("ch4_hours", 4, "main", "The Hours Rule", "Set the company's driving-hours policy. It shapes every trip your drivers make.",
          [obj("dialogue_finished", "Decide the hours policy", where={"dialogue": "ch4_hours"}, oid=O("ch4_hours"))],
          after=["ch4_sandy"], start_dialogue="ch4_hours", reward={"xp": 800})
    quest("ch4_night_run", 4, "main", "Sandy's Night Run", "Your drivers are on the road. Complete a company delivery and see what your policy means.",
          [obj("fleet_delivered", "Complete a company delivery", oid=O("ch4_night_run"))], after=["ch4_hours"],
          reward={"xp": 1200, "end_dialogue": "ch4_night"})
    quest("ch4_gurpreet", 4, "main", "Operations", "Ustad-ji's niece, an army transport officer, is in Nagpur. Meet her there.",
          [obj("dialogue_finished", "Meet Gurpreet Kaur in Nagpur", where={"dialogue": "ch4_gurpreet"}, oid=O("ch4_gurpreet"))],
          after=["ch4_night_run"], start_on=at("nagpur"), place="nagpur", start_dialogue="ch4_gurpreet",
          start_message=msg("ch4_gurpreet", "kulwant", "My niece Gurpreet is in Nagpur. Army transport, very strict, exactly what you need. Meet her. - Ustad"),
          reward={"xp": 1000, "flags": {"gurpreet_hired": 1}, "rel": {"gurpreet": 10}})
    quest("ch4_chandrapur", 4, "main", "Industrial Contract", "Your first industrial contract: cement from Chandrapur to the Butibori MIDC.",
          [obj("contract_completed", "Deliver the Chandrapur cement to Butibori", story="chandrapur_cement", oid=O("ch4_chandrapur"))],
          after=["ch4_gurpreet"], reward={"xp": 1800})

    # ===================================================================== CHAPTER 5
    D("ch5_mehta", 5, [
        ("mehta", "Kem cho. Hiralal Mehta. Do not look so worried; I only want to meet the transporter whose name keeps appearing on my desk."),
        ("mehta", "You run a few trucks. I run eleven hundred. On the NH48 lanes I can quote twelve percent below you and still smile."),
        ("player", "Then why talk to me?"),
        ("mehta", "Because people trust you, and trust is the one thing I cannot buy in bulk. Yet. Carry this load to Ahmedabad and we will talk again."),
    ])
    sc("mehta_lane", "jnpa_gate", "tn_ahmedabad", ["machinery", "electronics", "steel_coil"], 0.8, 1.2)
    D("ch5_depot", 5, [
        ("gurpreet", "We cannot run a company from a dhaba table and a phone. We need a depot: parking, a workshop bay, a dispatch office."),
        ("gurpreet", "Solapur is home ground. Bhiwandi is closer to the port. Either works. Lease or buy, but decide."),
    ])
    D("ch5_lakshmi", 5, [
        ("lakshmi", "Your Pune run was the only one without a single complaint. I want a regular account: Hyderabad to Nagpur."),
        ("lakshmi", "Do this one perfectly and the contract is yours."),
    ])
    sc("lakshmi_account", "hyderabad_pharma", "tn_nagpur", ["pharma", "parcels", "relief_kits"], 0.7, 1.35)
    D("ch5_ramesh", 5, [
        ("ramesh", "Namaskara. Many Maharashtra transporters come here and shout in Hindi and expect us to smile. You greeted my munshi first. Good."),
        ("ramesh", "Cotton for Solapur's mills. Load it carefully: my name goes with it."),
    ])
    sc("ramesh_cotton", "hubballi_yard", "solapur_textile", "cotton_bales", 0.8, 1.25)
    D("ch5_patil_reform", 5, [
        ("patil", "I took your advice. Legal loads only, from this month. My drivers think I have gone mad. My accountant thinks I am dying."),
        ("patil", "Help me prove it can work. Carry my first legal cement load to Pune, and let people see the Jadhav truck behind mine."),
    ])
    sc("patil_legal", "tn_solapur", "tn_pune", "cement", 0.9, 1.15)
    D("ch5_patil_rival", 5, [
        ("sunanda", "Bhaskar is undercutting you on every Solapur load. He is telling shippers your trucks are always late."),
        ("player", "Then we prove him wrong, load by load."),
    ])
    D("ch5_flood", 5, [
        ("radio", "The Krishna has crossed the danger mark at Sangli. Villages along the river are being evacuated. Relief camps urgently need supplies."),
        ("gurpreet", "The district office is asking every transporter for help. Relief kits from Pune and Solapur, to the camp at Sangli."),
        ("kulwant", "This is why we drive, puttar. Not only for money."),
    ])
    sc("relief_pune", "tn_pune", "sangli_relief", ["relief_kits", "grain_bags"], 0.8, 1.1)
    sc("relief_solapur", "tn_solapur", "sangli_relief", ["relief_kits", "grain_bags"], 0.8, 1.1)
    D("ch5_flood_done", 5, [
        ("doctor", "The camp has food and dry blankets for three days now. People will remember whose trucks came first."),
    ])
    D("ch5_academy", 5, [
        ("kulwant", "The doctor says my heart is tired. No more long hauls. Forty years, and it ends in a clinic in Nagpur."),
        ("kulwant", "But I have an idea. A school. Young drivers learn ghats, rest and respect before they learn speed. Your company, my teaching."),
        ("player", "The Ustad Academy. Start with our drivers."),
        ("kulwant", "Send me your first student. And tell Sandy he is not exempt.", {"effects": [{"rel": {"kulwant": 10}}]}),
    ])
    D("ch5_kavita", 5, [
        ("kavita", "MalGaadi has two lakh users now, and we are drowning. I need a real fleet partner: shared equity, shared systems, shared risk."),
        ("kavita", "Or you build your own dispatch software. It costs more, but every decision stays yours."),
        {"prompt": ("player", "Partner with Kavita?"), "choice": [
            ("Partner with MalGaadi", [{"flag": "kavita_partner", "value": 1}, {"rel": {"kavita": 20}}, {"xp": 1000}],
             [("kavita", "Partners, then. I promise you: transparent rates, always. It is the whole point.")]),
            ("Build our own systems", [{"flag": "own_systems", "value": 1}, {"cash_inr": -200000}, {"rel": {"kavita": -5, "gurpreet": 5}}],
             [("gurpreet", "Expensive, but ours. I will have the first version running by the end of the month.")]),
        ]},
    ])
    quest("ch5_mehta", 5, "main", "Twelve Percent", "Hiralal Mehta is undercutting you on the NH48 container lanes. He wants to meet you at the JNPA gate.",
          [obj("contract_completed", "Deliver the port load to Ahmedabad", story="mehta_lane", oid=O("ch5_mehta"))],
          after=["ch4_chandrapur", "ch4_sathi_body"], requires={"level": 15}, start_on=at("jnpa"), place="jnpa", start_dialogue="ch5_mehta",
          start_message=msg("ch5_mehta", "mehta", "Hiralal Mehta, Mehta Cargo Movers. I would like to meet you at the JNPA gate. Tea is on me."),
          reward={"xp": 2200, "rel": {"mehta": 10}})
    quest("ch5_depot", 5, "main", "Home Base", "Open the company's first depot: Solapur, Bhiwandi or wherever suits your routes.",
          [obj("state", "Own or lease a depot", requires={"depots": 1}, oid=O("ch5_depot"))], after=["ch5_mehta"], start_dialogue="ch5_depot",
          reward={"xp": 2000, "rel": {"gurpreet": 5}})
    quest("ch5_relay", 5, "main", "Relay", "Make the depot earn its keep: complete company deliveries.",
          [obj("fleet_delivered", "Complete company deliveries", 3, oid=O("ch5_relay"))], after=["ch5_depot"], reward={"xp": 2000})
    quest("ch5_lakshmi", 5, "main", "Key Account", "Lakshmi Reddy offers a regular account: Hyderabad to Nagpur. Deliver the trial load perfectly.",
          [obj("contract_completed", "Deliver Lakshmi's load to Nagpur", story="lakshmi_account", oid=O("ch5_lakshmi"))],
          after=["ch5_mehta"], start_dialogue="ch5_lakshmi", reward={"xp": 2400, "flags": {"key_account_lakshmi": 1}, "rel": {"lakshmi": 15}})
    quest("ch5_ramesh", 5, "main", "The Hubballi Network", "Ramesh Gowda trades cotton and chilli in Hubballi. Earn his trust in Hubballi.",
          [obj("contract_completed", "Deliver Ramesh's cotton to Solapur", story="ramesh_cotton", oid=O("ch5_ramesh"))],
          after=["ch5_mehta"], start_on=at("hubballi"), place="hubballi", start_dialogue="ch5_ramesh", reward={"xp": 2400, "rel": {"ramesh": 15}})
    quest("ch5_patil_reform", 5, "main", "Patil's Reckoning", "Bhaskar Patil is trying to run legal loads. Help him prove it can work.",
          [obj("contract_completed", "Deliver Patil's legal cement load to Pune", story="patil_legal", oid=O("ch5_patil_reform"))],
          after=["ch5_mehta"], requires={"flags": {"patil_private": 1}}, start_dialogue="ch5_patil_reform",
          reward={"xp": 2000, "flags": {"patil_redeemed": 1}, "rel": {"patil": 20}, "effects": [{"integrity": 5}]})
    quest("ch5_patil_rival", 5, "main", "Price War", "Patil Seth is undercutting you in Solapur. Win the shippers back with clean deliveries from Solapur.",
          [obj("contract_completed", "Deliver loads picked up in Solapur", 3, where={"origin_place": "solapur"}, oid=O("ch5_patil_rival"))],
          after=["ch5_mehta"], requires={"flags": {"patil_public": 1}}, start_dialogue="ch5_patil_rival",
          reward={"xp": 2000, "flags": {"patil_downfall": 1}, "rel": {"sunanda": 5}})
    quest("ch5_flood", 5, "main", "The Flood", "The Krishna is in flood at Sangli. Carry relief supplies from Pune and Solapur to the camp.",
          [obj("contract_completed", "Deliver relief from Pune to Sangli", story="relief_pune", oid=O("ch5_flood")),
           obj("contract_completed", "Deliver relief from Solapur to Sangli", story="relief_solapur", oid=O("ch5_flood", 2))],
          after=["ch5_relay"], start_dialogue="ch5_flood", start_effects=[{"world_event": "monsoon_flood_desh"}],
          reward={"xp": 3000, "flags": {"flood_hero": 1}, "rel": {"kulwant": 5}, "effects": [{"integrity": 5}], "end_dialogue": "ch5_flood_done"})
    quest("ch5_academy", 5, "main", "Ustad Academy", "Ustad-ji is retiring from long hauls. Start the training academy with your first student.",
          [obj("driver_training_started", "Send a driver for training", oid=O("ch5_academy"))], after=["ch5_flood"], start_dialogue="ch5_academy",
          reward={"xp": 1800, "flags": {"academy": 1}})
    quest("ch5_kavita", 5, "main", "Partners", "Kavita offers a partnership: shared equity and shared systems. Meet her in Pune.",
          [obj("dialogue_finished", "Decide on Kavita's partnership", where={"dialogue": "ch5_kavita"}, oid=O("ch5_kavita"))],
          after=["ch5_academy", "ch5_lakshmi", "ch5_ramesh"], start_on=at("pune"), place="pune", start_dialogue="ch5_kavita", reward={"xp": 1500})

    # ===================================================================== CHAPTER 6
    patil_arc = {"any": [{"quests": ["ch5_patil_reform"]}, {"quests": ["ch5_patil_rival"]}], "level": 18}
    D("ch6_merger", 6, [
        ("mehta", "Together we would be the largest fleet west of Nagpur. Your name, my scale. Your drivers keep their jobs. You keep a seat on the board."),
        ("mehta", "I do not need an answer today. Run the port tender with me as a competitor, and then decide."),
        ("player", "And if I say no?"),
        ("mehta", "Then I will respect it, and compete with you every day. That is business, not war."),
    ])
    sc("tender_run", "jnpa_gate", "butibori_midc", ["machinery", "steel_coil"], 0.8, 1.2)
    D("ch6_transformer", 6, [
        ("gurpreet", "Project cargo: a transformer and its radiator banks from Hazira to the Vidarbha power project. Route survey done, police escort booked."),
        ("gurpreet", "Every bridge on the way is checked. If the plan says thirty kilometres an hour, it is thirty."),
    ])
    sc("transformer_run", "hazira_gate", "warora_power", ["transformer", "machinery"], 0.8, 1.3, deadline_mul=2.5)
    D("ch6_crisis", 6, [
        ("radio", "Diesel prices have risen sharply overnight. Transport associations warn of higher freight costs across the state."),
        ("gurpreet", "Our margins are gone this month. We can absorb the loss, or cut the drivers' trip allowance until prices fall."),
        {"prompt": ("player", "Who pays for the fuel shock?"), "choice": [
            ("The company absorbs it", [{"integrity": 5}, {"cash_inr": -100000}, {"rel": {"sandy": 5, "kulwant": 5}}],
             [("gurpreet", "Understood. It will hurt for a month. The drivers will remember it for years.")]),
            ("Cut the drivers' allowance", [{"integrity": -10}, {"rel": {"sandy": -10, "kulwant": -10}}],
             [("sandy", "Everybody's allowance? Even the night drivers? ... Okay. I understand, I suppose.", {"tone": "sad"})]),
        ]},
    ])
    D("ch6_last_drive", 6, [
        ("datta", "One last drive, bala. Me at the wheel of the Purana Sathi, you beside me. Like I always imagined, only the other way around."),
        ("datta", "Just to Tuljapur and back. I want to thank the Devi properly this time."),
    ])
    sc("last_drive", "datta_stall", "tuljapur_mandi", ["fmcg_pallets", "grain_bags"], 0.4, 1.0)
    D("ch6_last_drive_done", 6, [
        ("datta", "She still pulls on the climb. So do I, a little."),
        ("datta", "Whatever you decide about Mehta, decide it like a driver: look far ahead, and think of who is behind you."),
    ])
    D("ch6_final", 6, [
        ("mehta", "The tender is done, the year is closing. I have waited long enough. What is your answer?"),
        {"prompt": ("player", "What will become of the company?"), "choice": [
            ("Merge with Mehta Cargo Movers", [{"ending": "merge"}], [("mehta", "Welcome to the family, partner. Let us build something the whole country can see.")]),
            ("Stay independent: a drivers' cooperative", [{"ending": "independent"}],
             [("kulwant", "Profit-share for the drivers? Puttar, you have made an old man very happy.")], {"integrity_min": 25}),
            ("Acquire Patil Roadlines and rebuild it", [{"ending": "patil"}],
             [("patil", "My father's company, in honest hands at last. I will work for you, if you will have me.")], {"flags": {"patil_redeemed": 1}}),
        ]},
    ])
    quest("ch6_merger_offer", 6, "main", "The Offer", "Hiralal Mehta has a proposal. Meet him in Ahmedabad.",
          [obj("dialogue_finished", "Hear Mehta's proposal", where={"dialogue": "ch6_merger"}, oid=O("ch6_merger_offer"))],
          after=["ch5_kavita"], requires=patil_arc, start_on=at("ahmedabad"), place="ahmedabad", start_dialogue="ch6_merger",
          start_message=msg("ch6_mehta", "mehta", "I have a proposal that will change both our companies. Come to Ahmedabad when you can. - H. Mehta"),
          reward={"xp": 2000})
    quest("ch6_tender", 6, "main", "The Port Tender", "Compete for the port-hinterland tender: prove the fleet can deliver at scale.",
          [obj("fleet_delivered", "Complete company deliveries", 5, oid=O("ch6_tender")),
           obj("contract_completed", "Deliver the tender trial load to Butibori", story="tender_run", oid=O("ch6_tender", 2))],
          after=["ch6_merger_offer"], reward={"xp": 3500})
    quest("ch6_transformer", 6, "main", "Project Cargo", "Move a power transformer's project load from Hazira to the Vidarbha power project.",
          [obj("contract_completed", "Deliver the project cargo to Warora", story="transformer_run", oid=O("ch6_transformer"))],
          after=["ch6_merger_offer"], start_dialogue="ch6_transformer", reward={"xp": 3500})
    quest("ch6_crisis", 6, "main", "Fuel Shock", "Diesel prices have jumped. Decide who carries the cost, and keep the trucks moving.",
          [obj("dialogue_finished", "Decide who pays for the fuel shock", where={"dialogue": "ch6_crisis"}, oid=O("ch6_crisis")),
           obj("contract_completed", "Deliver loads during the crisis", 2, oid=O("ch6_crisis", 2))],
          after=["ch6_tender"], start_dialogue="ch6_crisis", start_effects=[{"world_event": "fuel_shock"}], reward={"xp": 2500})
    quest("ch6_last_drive", 6, "main", "Datta's Last Drive", "Datta wants to drive the restored Purana Sathi one last time, to Tuljapur, with you beside him.",
          [obj("contract_completed", "Ride with Datta to Tuljapur", story="last_drive", oid=O("ch6_last_drive"))],
          after=["ch6_transformer", "ch6_crisis"], requires={"flags": {"sathi_restored": 1}}, start_dialogue="ch6_last_drive",
          reward={"xp": 2000, "rel": {"datta": 10}, "end_dialogue": "ch6_last_drive_done"})
    quest("ch6_final", 6, "main", "Purana Sathi", "Mehta wants his answer. Merge, stay independent, or rebuild Patil Roadlines.",
          [obj("campaign_ended", "Decide the future of the company", oid=O("ch6_final"))], after=["ch6_last_drive"], start_dialogue="ch6_final",
          reward={"xp": 5000, "flags": {"campaign_complete": 1}})

    # ===================================================================== ENDINGS
    def ending(eid: str, title: str, body: list) -> dict:
        out = {"title_key": row(f"END_{eid.upper()}_TITLE", title, "Ending title", "proud", 60), "body": []}
        for i, (cond, text) in enumerate(body, 1):
            e = {"key": row(f"END_{eid.upper()}_{i:02d}", text, "Ending epilogue paragraph", "warm", 320, NOTE)}
            if cond:
                e["requires"] = cond
            out["body"].append(e)
        return out

    common = [
        ({"flags": {"sandy_praised": 1}}, "Sandy now trains night drivers at the Ustad Academy. He still tells the story of the Chakan forklift."),
        ({"flags": {"sandy_accident": 1}}, "Sandy drives day routes now. His arm healed; he never takes a night run without a co-driver."),
        ({"flags": {"dhaba_saved": 1}}, "Sahyadri Dhaba still stands beside the new six-lane highway, its walls covered in photographs of your trucks."),
        ({"flags": {"dhaba_lost": 1}}, "Sunanda-tai's dhaba made way for the highway. She opened a new one at the toll plaza, and still saves you the corner table."),
        ({"flags": {"academy": 1}}, "The Ustad Academy has trained four hundred drivers. Kulwant still teaches the Kasara ghat lesson himself, every Monday."),
        (None, "Datta's tea stall on NH52 has a new signboard: 'Purana Sathi Chai'. The restored truck is parked beside it, and drivers stop to take photographs."),
    ]
    endings = {
        "merge": ending("merge", "The Largest Fleet West of Nagpur", [
            (None, "Mehta-Jadhav Logistics now runs three thousand trucks from Mundra to Nagpur. Your name is on every second cab."),
            ({"integrity_min": 20}, "You signed on your terms: the merged company keeps legal hours, rest stops and fair pay for every driver. Mehta grumbles about the cost and boasts about the safety record."),
            ({"integrity_max": 19}, "The new board counts trips, not sleep. You sit in meetings about efficiency and sometimes think about the Autram bend."),
            *common]),
        "independent": ending("independent", "A Company of Drivers", [
            (None, "Jadhav Transport became a cooperative: every driver with three years' service owns a share of the profit."),
            (None, "It is not the largest fleet on the highway. It is the one drivers queue up to join."),
            *common]),
        "patil": ending("patil", "Patil Roadlines, Rebuilt", [
            (None, "You bought Patil Roadlines and rebuilt it, truck by truck, as a legal, rested, honest fleet. Bhaskar runs the Solapur yard."),
            (None, "Forty years after one overloaded booking, the two families finally share a truck stand, and a story."),
            *common]),
    }

    # ===================================================================== SIDE STORIES
    def side(qid: str, title: str, desc: str, objectives: list, place: str = "", requires=None, after=(), start_dialogue: str = "",
             start_message: str = "", start_effects=None, reward=None, title_note: str = ""):
        quest(qid, 0, "side", title, desc, objectives, after=after, requires=requires, start_on=at(place) if place else None, place=place,
              start_dialogue=start_dialogue, start_message=start_message, start_effects=start_effects, reward=reward or {"xp": 800},
              title_note=title_note)

    D("wari", 0, [
        ("sunanda", "The palkhi reaches Pandharpur this week. The dindi camps need drinking water and food packets, and every tanker is booked."),
        ("player", "I can carry what they need."),
        ("sunanda", "Vitthal will remember. And so will I. Go gently through the crowds; the warkaris have walked for twenty days.",
         {"note": "'Vitthal' here is the deity of Pandharpur (Vithoba), whom the warkaris walk to, not the Karanja farmer of the same name; keep it reverent."}),
    ])
    sc("wari_supplies", "tn_solapur", "wari_camp", ["water", "relief_kits", "grain_bags"], 0.8, 1.1)
    side("side_wari", "Wari", "The Ashadhi Wari is reaching Pandharpur. Carry water or food packets to the pilgrim camp.",
         [obj("contract_completed", "Deliver supplies to the Wari camp", story="wari_supplies", oid=O("side_wari"))],
         place="pandharpur", requires={"level": 4}, start_dialogue="wari", reward={"xp": 900, "rel": {"sunanda": 5}})

    D("dhaba_rations", 0, [
        ("sunanda", "A wedding party has booked the whole dhaba for Sunday. Three hundred plates! I need tur dal and rice from Latur by Saturday."),
        ("sunanda", "Bring it in time and you eat free for a month. Late, and you wash the dishes."),
    ])
    sc("dhaba_rations", "latur_dal_mill", "sahyadri_dhaba", "grain_bags", 0.5, 1.1)
    side("side_dhaba_catering", "Three Hundred Plates", "Sunanda-tai has a wedding to cater. Bring tur dal and rice from Latur to her dhaba.",
         [obj("contract_completed", "Deliver the rations to Sahyadri Dhaba", story="dhaba_rations", oid=O("side_dhaba_catering"))],
         place="solapur", after=["ch2_ustad"], start_dialogue="dhaba_rations", reward={"xp": 900, "rel": {"sunanda": 10}})

    D("bridge", 0, [
        ("datta", "The causeway near Naldurg washed away again. The children walk four kilometres around to reach school."),
        ("datta", "The gram panchayat has money for cement but no truck. I said my child might help."),
    ])
    sc("bridge_cement", "wadi_cement", "naldurg_bridge", "cement", 0.9, 1.0)
    side("side_village_bridge", "The Naldurg Causeway", "A village near Naldurg needs cement to rebuild its washed-out causeway.",
         [obj("contract_completed", "Deliver cement to the Naldurg bridge site", story="bridge_cement", oid=O("side_village_bridge"))],
         requires={"level": 6}, start_dialogue="bridge",
         start_message=msg("side_bridge", "datta", "The Naldurg causeway washed away again. The panchayat has cement money but no truck. Can you help? - Baba"),
         reward={"xp": 1000, "rel": {"datta": 5}, "effects": [{"integrity": 3}]})

    D("stranded", 0, [
        ("babu", "My clutch went at Indapur. The load is due in Pune tomorrow and the mechanic says three days."),
        ("babu", "Your father once towed me out of a ditch at Bhigwan. Now his child... ha. The road goes round and round."),
    ])
    sc("stranded_load", "indapur_breakdown", "tn_pune", "grain_bags", 0.7, 1.15)
    side("side_stranded", "Babu Rao's Load", "An old friend of Datta's is stranded at Indapur with a load due in Pune. Take it for him.",
         [obj("contract_completed", "Deliver Babu Rao's load to Pune", story="stranded_load", oid=O("side_stranded"))],
         requires={"level": 6}, start_dialogue="stranded",
         start_message=msg("side_stranded", "babu", "Babu Rao here, your father's old friend. Broke down at Indapur, load due in Pune. Can you help an old man?"),
         reward={"xp": 1000, "effects": [{"integrity": 2}]})

    D("mango", 0, [
        ("sunanda", "My cousin's packhouse in Ratnagiri has the first Hapus of the season. Vashi market pays double if they arrive before the others."),
        ("sunanda", "Straw between every crate, and no hard braking. One bruise and the buyer cuts the price."),
    ])
    sc("mango_rush", "ratnagiri_mango", "vashi_apmc", "mangoes", 0.6, 1.4, deadline_mul=1.5)
    side("side_mango_rush", "Hapus Season", "The first Alphonso mangoes of the season, from Ratnagiri to Vashi market, fast and without a bruise.",
         [obj("contract_completed", "Deliver the mangoes to Vashi", story="mango_rush", oid=O("side_mango_rush"))],
         place="ratnagiri", requires={"level": 8}, after=["ch2_monsoon_run"], start_dialogue="mango", reward={"xp": 1300, "rel": {"sunanda": 5}})

    D("ganesh", 0, [
        ("anwar", "My friend's family in Pen makes Ganesh murtis. Four generations. A mandal in Thane ordered a big one this year."),
        ("anwar", "It is wrapped and padded, but drive like you are carrying your own grandmother. And no horn near the workshops; they are painting."),
    ])
    sc("ganesh_murti", "pen_murti", "tn_bhiwandi", "murti", 0.4, 1.3)
    side("side_ganesh", "Ganpati Bappa", "Carry a Ganesh murti from the Pen workshops to a mandal near Thane, gently and on time.",
         [obj("contract_completed", "Deliver the murti from Pen", story="ganesh_murti", oid=O("side_ganesh"))],
         place="pen", requires={"level": 8}, start_dialogue="ganesh", reward={"xp": 1200, "rel": {"anwar": 5}},
         title_note="Devotional call to Lord Ganesha, from the festival chant 'Ganpati Bappa Morya'. Keep the phrase as is (transliterate); do not translate it literally.")

    D("onion", 0, [
        ("broker", "Onion prices have crashed. Farmers are getting two rupees a kilo. This man wants to send his crop to Vashi hoping for better."),
        {"prompt": ("player", "The farmer can barely pay the freight."), "choice": [
            ("Carry it at a discount", [{"integrity": 5}, {"cash_inr": -3000}, {"flag": "onion_discount", "value": 1}],
             [("broker", "A transporter with a heart. Rare as rain in May.")]),
            ("Charge the normal rate", [], [("broker", "Business is business. He will pay, somehow.")]),
        ]},
    ])
    sc("onion_fair", "lasalgaon_apmc", "vashi_apmc", "onions", 0.8, 1.0)
    side("side_onion_crash", "Two Rupees a Kilo", "Onion prices have crashed at Lasalgaon. A farmer needs his crop carried to Vashi.",
         [obj("contract_completed", "Deliver the farmer's onions to Vashi", story="onion_fair", oid=O("side_onion_crash"))],
         place="lasalgaon", requires={"level": 7}, after=["ch2_ghat_ka_sabak"], start_dialogue="onion", reward={"xp": 1000})

    D("grapes", 0, [
        ("kavita", "A Nashik grape exporter on MalGaadi needs a reefer to JNPA. The ship sails in two days. Cold all the way, zero to four degrees."),
    ])
    sc("grapes_export", "nashik_grapes", "jnpa_gate", "grapes", 0.8, 1.3)
    side("side_grapes_export", "Export Quality", "Nashik grapes for a ship at JNPA. You need a reefer: cold all the way.",
         [obj("contract_completed", "Deliver the export grapes to JNPA", story="grapes_export", oid=O("side_grapes_export"))],
         place="nashik", requires={"level": 10}, start_dialogue="grapes", reward={"xp": 1500, "rel": {"kavita": 5}})

    D("salt", 0, [
        ("mehta", "The salt pans in Kutch work in forty-five degrees. The workers start at three in the morning to beat the sun."),
        ("mehta", "One of my trucks is down. Carry a load of salt to Ahmedabad for me. Consider it a test of how you treat other people's cargo."),
    ])
    sc("salt_run", "kutch_saltpan", "tn_ahmedabad", "salt", 0.9, 1.15)
    side("side_salt_pan", "White Desert", "The Kutch salt works need a truck. Carry salt to Ahmedabad in the heat.",
         [obj("contract_completed", "Deliver the salt to Ahmedabad", story="salt_run", oid=O("side_salt_pan"))],
         place="samakhiali", requires={"level": 12}, start_dialogue="salt", reward={"xp": 1500, "rel": {"mehta": 5}})

    D("oxygen", 0, [
        ("doctor", "Our oxygen supplier's truck broke down. We have eighteen hours of cylinders left. Please, the Chakan plant has refills ready."),
        ("player", "Pune to Beed. I am leaving now."),
    ])
    sc("oxygen_run", "tn_pune", "beed_hospital", "oxygen_cylinders", 0.6, 1.5, deadline_mul=1.4)
    side("side_oxygen", "Eighteen Hours", "The civil hospital in Beed is running out of medical oxygen. Bring cylinders from Pune, fast.",
         [obj("contract_completed", "Deliver the oxygen cylinders to Beed", story="oxygen_run", oid=O("side_oxygen"))],
         requires={"level": 9}, after=["ch3_name"], start_dialogue="oxygen",
         start_message=msg("side_oxygen", "doctor", "Dr. Kamble, Civil Hospital Beed. Oxygen supply failed. Your name was given to us. Please call urgently."),
         reward={"xp": 1600, "effects": [{"integrity": 3}]})

    D("books", 0, [
        ("teacher", "School opens on Monday and our textbooks are sitting in a Pune warehouse. The children will study from photocopies again."),
        ("teacher", "The transport budget is small. I know. But if you are passing that way..."),
    ])
    sc("school_books", "tn_pune", "ausa_school", "parcels", 0.5, 0.9)
    side("side_school_books", "First Day of School", "A school near Ausa needs its textbooks from Pune before term starts.",
         [obj("contract_completed", "Deliver the textbooks to Ausa", story="school_books", oid=O("side_school_books"))],
         requires={"level": 6}, after=["ch1_the_emi"], start_dialogue="books",
         start_message=msg("side_books", "teacher", "Namaste. I am Meena-bai, teacher at the ZP school near Ausa. Our textbooks are stuck in Pune. Can you help?"),
         reward={"xp": 900, "effects": [{"integrity": 2}]})

    D("old_friend", 0, [
        ("datta", "Shakuntala-tai, my co-driver Raghu's widow, runs a small stall in Akkalkot. Her supplier stopped coming."),
        ("datta", "Take her a load from Solapur. Do not take money from her. She will try to give you some. Do not take it."),
    ])
    sc("stall_supplies", "tn_solapur", "akkalkot_stall", "fmcg_pallets", 0.3, 0.8)
    side("side_old_friend", "Raghu's Stall", "Datta's old co-driver's widow runs a stall in Akkalkot. Her supplier has stopped coming.",
         [obj("contract_completed", "Deliver the supplies to Akkalkot", story="stall_supplies", oid=O("side_old_friend"))],
         requires={"level": 5}, after=["ch1_the_emi"], start_dialogue="old_friend",
         start_message=msg("side_old_friend", "datta", "Raghu's widow in Akkalkot needs supplies from Solapur. Come home first, I will explain. - Baba"),
         reward={"xp": 700, "rel": {"datta": 5}, "effects": [{"integrity": 2}]})

    D("stall", 0, [
        ("datta", "Anwar says if the Purana Sathi is coming back, my stall should look worthy of her. He wants to build a proper shed."),
        ("datta", "Cement from Wadi. I will pay for it. No arguments."),
    ])
    sc("stall_cement", "wadi_cement", "datta_stall", "cement", 0.6, 1.0)
    side("side_tea_stall", "Purana Sathi Chai", "Datta's tea stall is getting a proper shed. Bring cement from Wadi.",
         [obj("contract_completed", "Deliver cement to Datta's stall", story="stall_cement", oid=O("side_tea_stall"))],
         after=["ch3_purana_sathi"], start_dialogue="stall", reward={"xp": 900, "flags": {"stall_rebuilt": 1}, "rel": {"datta": 5}})

    D("anwar_dream", 0, [
        ("anwar", "Twenty years I have fixed other men's trucks in other men's garages. I want my own: Shaikh Motor Works, my name on the board."),
        ("anwar", "A Kolhapur foundry is selling an old lathe and press. Bring them to Solapur and I will fix your trucks at cost for a year."),
    ])
    sc("anwar_tools", "kolhapur_foundry", "tn_solapur", "machinery", 0.6, 1.1)
    side("side_anwar_workshop", "Shaikh Motor Works", "Anwar is opening his own workshop. Bring his machines from a Kolhapur foundry to Solapur.",
         [obj("contract_completed", "Deliver Anwar's machines to Solapur", story="anwar_tools", oid=O("side_anwar_workshop"))],
         place="solapur", requires={"level": 8}, after=["ch1_anwars_garage"], start_dialogue="anwar_dream",
         reward={"xp": 1200, "flags": {"anwar_workshop": 1}, "rel": {"anwar": 15}})

    D("land", 0, [
        ("sunanda", "They are widening the highway. The notice says my dhaba is inside the new boundary. Thirty years, and a paper says go."),
        ("sunanda", "The farmers on this stretch are filing a petition for fair compensation and a new plot. A lawyer costs money. I do not ask you for it."),
        {"prompt": ("player", "What will you do?"), "choice": [
            ("Pay for the lawyer and join the petition", [{"cash_inr": -25000}, {"flag": "dhaba_saved", "value": 1}, {"rel": {"sunanda": 20}}, {"integrity": 5}],
             [("sunanda", "You stubborn child. Your father would have done the same. Thank you.")]),
            ("Stay out of it", [{"flag": "dhaba_lost", "value": 1}, {"rel": {"sunanda": -10}}],
             [("sunanda", "I understand. Business is business. The chai is still on me, for now.")]),
        ]},
    ])
    side("side_land_acquisition", "The Widening", "The highway widening threatens Sahyadri Dhaba. Sunanda-tai is fighting for fair compensation.",
         [obj("dialogue_finished", "Decide whether to help Sunanda-tai", where={"dialogue": "land"}, oid=O("side_land_acquisition"))],
         place="solapur", requires={"level": 10}, after=["side_dhaba_catering"], start_dialogue="land", reward={"xp": 800})

    D("cotton", 0, [
        ("vitthal", "The trader at the farm gate offers far below the support price. At the Amravati market I could get the full rate, but no transporter will come for one farmer."),
        ("player", "I will come for one farmer."),
        ("vitthal", "Then my daughter can stay in college this year. I will not forget this."),
    ])
    sc("cotton_fair", "karanja_farm", "amravati_cotton", "cotton_bales", 0.6, 1.0)
    side("side_vidarbha_cotton", "The Support Price", "A cotton farmer near Karanja needs to reach the Amravati market for a fair price.",
         [obj("contract_completed", "Carry Vitthal's cotton to Amravati", story="cotton_fair", oid=O("side_vidarbha_cotton"))],
         place="amravati", requires={"level": 10}, start_dialogue="cotton", reward={"xp": 1200, "effects": [{"integrity": 3}]})

    D("gul", 0, [
        ("ramesh", "Kolhapur gul is the best jaggery in the country, and Gujarat knows it. A Surat buyer wants twenty tonnes before Makar Sankranti."),
    ])
    sc("gul_run", "kolhapur_gul", "tn_ahmedabad", "jaggery", 0.8, 1.2)
    side("side_kolhapur_gul", "Sweet Road", "Kolhapur jaggery for buyers in Gujarat before Makar Sankranti.",
         [obj("contract_completed", "Deliver the Kolhapur gul to Ahmedabad", story="gul_run", oid=O("side_kolhapur_gul"))],
         place="kolhapur", requires={"level": 9}, start_dialogue="gul", reward={"xp": 1300, "rel": {"ramesh": 5}})

    D("diwali", 0, [
        ("kavita", "Diwali orders have tripled. A Bhiwandi warehouse needs gift boxes in Nagpur in three days. Every truck in Thane is booked."),
    ])
    sc("diwali_rush", "bhiwandi_warehouse", "tn_nagpur", "fmcg_pallets", 0.8, 1.25, deadline_mul=1.6)
    side("side_diwali_rush", "Diwali Rush", "Diwali gift boxes from Bhiwandi to Nagpur in record time.",
         [obj("contract_completed", "Deliver the Diwali stock to Nagpur", story="diwali_rush", oid=O("side_diwali_rush"))],
         requires={"level": 8}, start_dialogue="diwali",
         start_message=msg("side_diwali", "kavita", "Diwali orders are crazy! Bhiwandi to Nagpur, three days, pays well. Interested? - Kavita, MalGaadi"),
         reward={"xp": 1200})

    D("cane_fire", 0, [
        ("shinde", "Fire in the bagasse yard at the sugar factory! The fire brigade is there but they need more water and sand. Every truck is helping."),
    ])
    sc("cane_fire", "tn_solapur", "dharashiv_sugar", ["water", "sand", "cement"], 0.8, 1.2, deadline_mul=1.3)
    side("side_cane_fire", "Fire at the Factory", "A fire in the sugar factory's bagasse yard. Bring water or sand from Solapur, quickly.",
         [obj("contract_completed", "Deliver to the sugar factory", story="cane_fire", oid=O("side_cane_fire"))],
         requires={"level": 7}, after=["ch1_sugar_season"], start_dialogue="cane_fire",
         start_message=msg("side_cane_fire", "shinde", "Fire at the factory bagasse yard! They need water and sand from Solapur. All trucks helping!"),
         reward={"xp": 1100, "rel": {"datta": 3}})

    D("more", 0, [
        ("more", "Jadhav. Your name is on no fine slip this year. Unusual. My superiors want a 'safe transporter' for a road-safety film."),
        ("more", "Pass two weighbridges clean, under the limit, and I will put your name forward. Do not make me regret it."),
    ])
    side("side_inspector_more", "A Clean Slip", "Inspector More wants a safe transporter for a road-safety campaign. Pass weighbridges within the legal limit.",
         [obj("weighbridge_checked", "Pass weighbridge checks within the limit", 2, where={"overloaded": "false"}, oid=O("side_inspector_more"))],
         place="solapur", requires={"level": 11}, start_dialogue="more", reward={"xp": 1200, "rel": {"more": 15}, "effects": [{"integrity": 3}]})

    D("wedding", 0, [
        ("driver", "Seth-ji, my daughter is getting married next month. I need ten days off. I know it is the busy season."),
        {"prompt": ("player", "Ten days in the busy season..."), "choice": [
            ("Give him paid leave and a gift", [{"cash_inr": -15000}, {"integrity": 5}, {"rel": {"kulwant": 3}}],
             [("driver", "Paid? Seth-ji... come to the wedding. Please. You must come.")]),
            ("Unpaid leave only", [{"integrity": -3}], [("driver", "Okay. Unpaid. I understand.", {"tone": "sad"})]),
        ]},
    ])
    side("side_wedding", "The Wedding", "One of your drivers asks for leave for his daughter's wedding in the busy season.",
         [obj("dialogue_finished", "Answer your driver", where={"dialogue": "wedding"}, oid=O("side_wedding"))],
         requires={"level": 13, "drivers": 1}, start_dialogue="wedding",
         start_message=msg("side_wedding", "driver", "Seth-ji, can I come and see you? It is about my daughter's wedding. Respectfully."),
         reward={"xp": 600})

    D("strike", 0, [
        ("kulwant", "The associations have called a strike over toll hikes and diesel. Some transporters will run anyway and charge double."),
        {"prompt": ("player", "Do we run during the strike?"), "choice": [
            ("Stand with the drivers: we park", [{"integrity": 5}, {"rel": {"kulwant": 5, "sandy": 5}}, {"cash_inr": -20000}],
             [("kulwant", "It costs us this week. It buys us respect on every highway for years.")]),
            ("Keep the trucks running", [{"integrity": -5}, {"rel": {"kulwant": -5, "patil": 5}}],
             [("kulwant", "Money now, enemies later. I hope it is worth it.")]),
        ]},
    ])
    side("side_strike", "Chakka Jam", "A transport strike has been called. Decide whether your company runs or parks.",
         [obj("dialogue_finished", "Decide on the strike", where={"dialogue": "strike"}, oid=O("side_strike"))],
         requires={"level": 14}, after=["ch4_hours"], start_dialogue="strike", start_effects=[{"world_event": "transport_strike"}],
         start_message=msg("side_strike", "kulwant", "Strike called from tomorrow. Come and talk before you send anyone out. - Ustad"),
         reward={"xp": 900})

    D("sandy_mother", 0, [
        ("sandy", "My aai worries every night I am on the road. She wants to meet my boss. Sorry. She insisted."),
        ("sandy", "She made puran poli. Please eat at least two or she will be offended."),
        {"prompt": ("player", "Sandy's mother asks you to keep him safe."), "choice": [
            ("Promise him routes near home", [{"rel": {"sandy": 10}}, {"flag": "sandy_home_routes", "value": 1}],
             [("sandy", "Latur runs? Aai will make puran poli every week now. You have doomed us both.")]),
            ("Promise he will be trained well", [{"rel": {"sandy": 5, "kulwant": 3}}],
             [("sandy", "Training with Ustad-ji, Aai. See? Nothing to worry about.")]),
        ]},
    ])
    side("side_sandy_mother", "Puran Poli", "Sandy's mother wants to meet his boss in Latur.",
         [obj("dialogue_finished", "Visit Sandy's family", where={"dialogue": "sandy_mother"}, oid=O("side_sandy_mother"))],
         place="latur", requires={"flags": {"driver_sandy": 1}}, after=["ch4_night_run"], start_dialogue="sandy_mother", reward={"xp": 700})

    D("rally", 0, [
        ("anwar", "There is a heritage truck rally at Talegaon this weekend. Old Bedfords, old LPs, painted like temples. The Purana Sathi has to be there."),
        ("datta", "I will come. Only to make sure you do not scratch her."),
    ])
    side("side_heritage_rally", "Heritage Rally", "The restored Purana Sathi is invited to a heritage truck rally at Talegaon. Drive there.",
         [obj("truck_arrived", "Drive to the rally at Talegaon", where={"place": "talegaon"}, oid=O("side_heritage_rally"))],
         requires={"flags": {"sathi_restored": 1}}, start_dialogue="rally",
         start_message=msg("side_rally", "anwar", "Heritage truck rally at Talegaon! The Purana Sathi MUST go. Datta-bhau is pretending he does not want to."),
         reward={"xp": 1000, "rel": {"datta": 5, "anwar": 5}})

    D("convoy", 0, [
        ("kulwant", "My first batch of trainees takes the Kashedi ghat at night, in convoy. I want you at the front, and me on the radio."),
        ("kulwant", "Show them how it is done: steady, signals early, never the hero."),
    ])
    sc("convoy_run", "tn_bhiwandi", "chiplun_market", ["fmcg_pallets", "grain_bags"], 0.8, 1.2)
    side("side_night_convoy", "Night Convoy", "Lead the academy's first trainee convoy over the Kashedi ghat to Chiplun.",
         [obj("contract_completed", "Lead the convoy to Chiplun", story="convoy_run", oid=O("side_night_convoy"))],
         after=["ch5_academy"], start_dialogue="convoy", reward={"xp": 1500, "rel": {"kulwant": 10}})

    return {
        "_comment": "Campaign 'Purana Sathi' (story-characters sections 3-5): six chapters of main quests, side stories, world events, "
                    "phone messages and three endings. Quests are state machines advanced by typed Sim events; dialogue graphs are String IDs "
                    "in MasterText.csv. Generated by tools/career/story_campaign.py.",
        "version": 2,
        "chapters": chapters,
        "rel_tracks": REL_TRACKS,
        "quests": quests,
        "dialogues": B.finish(),
        "messages": messages,
        "story_contracts": contracts,
        "story_sites": story_sites,
        "story_listings": story_listings,
        "story_drivers": {"sandy": {"name": "Sandeep Waghmare", "age": 23, "place": "latur", "level": 3, "driving": 0.55, "fuel_eff": 0.4,
                                    "care": 0.35, "ghat": 0.4, "reliability": 0.6, "potential": 0.9, "traits": ["speed_lover"]}},
        "world_events": world_events,
        "endings": endings,
    }
