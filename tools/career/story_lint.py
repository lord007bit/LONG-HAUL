#!/usr/bin/env python3
"""Campaign data lint (Stage 6): checks game/Data/Career/story.json for
dangling references before the game ever loads it.

  * quest ids unique; `after` names existing quests; no cycles
  * start/end dialogues, messages, world events, story contracts, story
    drivers and endings named anywhere exist
  * places exist in places.json; story-contract industries exist (economy
    industries or story_sites); cargo ids exist in cargo.json
  * every flag a condition reads is set by some effect or reward
  * objective events come from the known Sim event list
  * dialogue graphs: every `next` resolves; every node is reachable; every
    path ends; chapter quests sit in a chapter that exists
  * all three endings are reachable from the final dialogue
Exit 1 on any error. Usage: tools/career/story_lint.py
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DEALERS = {"dharashiv"}  # FleetState.DEALERS
DATA = ROOT / "game" / "Data"
EVENTS = {
    "contract_completed", "contract_failed", "contract_accepted", "truck_repaired", "truck_serviced", "emi_paid", "company_registered",
    "company_stage_reached", "truck_acquired", "upgrade_installed", "driver_hired", "driver_assigned", "driver_trained",
    "driver_training_started", "hours_policy_set", "depot_acquired", "depot_module_built", "fleet_delivered", "region_discovered",
    "place_discovered", "level_up", "skill_learned", "rested", "day_changed", "dialogue_finished", "quest_completed", "roadside_fixed",
    "truck_arrived", "board_opened", "weighbridge_checked", "campaign_ended", "messages_read", "world_event_started", "state",
}
# Events that happen once (or reach a lasting state) and may already be past when
# a quest starts: an objective on them would soft-lock. Use "state" + requires.
ONE_SHOT = {
    "company_registered": "registered", "company_stage_reached": "stage", "truck_acquired": "trucks",
    "driver_hired": "drivers", "depot_acquired": "depots", "region_discovered": "-", "place_discovered": "-",
    "level_up": "level", "skill_learned": "-",
}


def main() -> int:
    story = json.loads((DATA / "Career" / "story.json").read_text(encoding="utf-8"))
    econ = json.loads((DATA / "Career" / "economy.json").read_text(encoding="utf-8"))
    places = {r[0] for r in json.loads((DATA / "World" / "places.json").read_text(encoding="utf-8"))["places"]}
    cargo_rows = json.loads((DATA / "Vehicles" / "cargo.json").read_text(encoding="utf-8"))["cargo"]
    cargo = {c["id"] for c in cargo_rows}
    cargo_class = {c["id"]: c["class"] for c in cargo_rows}
    trucks = {t["id"] for t in json.loads((DATA / "Vehicles" / "trucks.json").read_text(encoding="utf-8"))["trucks"]}
    industries = {i["id"] for i in econ["industries"]} | set(story.get("story_sites", {}))
    errors: list[str] = []
    err = errors.append

    quests = {q["id"]: q for q in story["quests"]}
    if len(quests) != len(story["quests"]):
        err("duplicate quest ids")
    dialogues = story["dialogues"]
    messages = story.get("messages", {})
    events = story.get("world_events", {})
    contracts = story.get("story_contracts", {})
    endings = story.get("endings", {})
    chapters = {c["n"] for c in story.get("chapters", [])}
    set_flags: set[str] = set()
    read_flags: set[str] = set()
    used_dialogues: set[str] = set()

    def effects(effs, where: str) -> None:
        for e in effs or []:
            if "flag" in e:
                set_flags.add(e["flag"])
            if "story_contract" in e and e["story_contract"] not in contracts:
                err(f"{where}: unknown story contract {e['story_contract']}")
            if "message" in e and e["message"] not in messages:
                err(f"{where}: unknown message {e['message']}")
            if "world_event" in e and e["world_event"] not in events:
                err(f"{where}: unknown world event {e['world_event']}")
            if "dealer_listing" in e:
                ld = story.get("story_listings", {}).get(e["dealer_listing"])
                if ld is None:
                    err(f"{where}: unknown story listing {e['dealer_listing']}")
                else:
                    if ld["model"] not in trucks:
                        err(f"{where}: story listing {e['dealer_listing']} has unknown model {ld['model']}")
                    if ld["dealer"] not in DEALERS:
                        err(f"{where}: story listing {e['dealer_listing']} at {ld['dealer']}, which has no dealer {sorted(DEALERS)}")
            if "story_driver" in e:
                if e["story_driver"] not in story.get("story_drivers", {}):
                    err(f"{where}: unknown story driver {e['story_driver']}")
                set_flags.add("driver_" + e["story_driver"])
            if "ending" in e and e["ending"] not in endings:
                err(f"{where}: unknown ending {e['ending']}")
            for t in e.get("rel", {}):
                if t not in story.get("rel_tracks", []):
                    err(f"{where}: unknown relationship track {t}")

    def cond(c, where: str) -> None:
        if not c:
            return
        read_flags.update(c.get("flags", {}))
        read_flags.update(c.get("flags_not", []))
        for q in c.get("quests", []):
            if q not in quests:
                err(f"{where}: condition names unknown quest {q}")
        for sub in c.get("any", []):
            cond(sub, where)

    for qid, q in quests.items():
        w = f"quest {qid}"
        if q["kind"] == "main" and q["chapter"] not in chapters:
            err(f"{w}: chapter {q['chapter']} has no chapter card")
        for a in q.get("after", []):
            if a not in quests:
                err(f"{w}: after unknown quest {a}")
        cond(q.get("requires"), w)
        for k in ("start_dialogue",):
            if q.get(k):
                used_dialogues.add(q[k])
        if q.get("reward", {}).get("end_dialogue"):
            used_dialogues.add(q["reward"]["end_dialogue"])
        if q.get("start_message") and q["start_message"] not in messages:
            err(f"{w}: unknown start message")
        if q.get("place") and q["place"] not in places:
            err(f"{w}: unknown place {q['place']}")
        so = q.get("start_on")
        if so:
            if so["event"] not in EVENTS:
                err(f"{w}: start_on unknown event {so['event']}")
            if so.get("where", {}).get("place") and so["where"]["place"] not in places:
                err(f"{w}: start_on unknown place")
        effects(q.get("start_effects"), w)
        r = q.get("reward", {})
        set_flags.update(r.get("flags", {}))
        effects(r.get("effects"), w)
        effects([{"rel": r["rel"]}] if r.get("rel") else [], w)
        if r.get("message") and r["message"] not in messages:
            err(f"{w}: unknown reward message")
        if not q["objectives"]:
            err(f"{w}: no objectives")
        for o in q["objectives"]:
            if o["event"] not in EVENTS:
                err(f"{w}: unknown objective event {o['event']}")
            if o["event"] in ONE_SHOT:
                err(f"{w}: objective on one-shot event {o['event']} can already be past when the quest starts; "
                    f"use event 'state' with requires {{{ONE_SHOT[o['event']]}: ...}}")
            if o.get("story") and o["story"] not in contracts:
                err(f"{w}: unknown story contract {o['story']}")
            if o["event"] == "dialogue_finished":
                d = o.get("where", {}).get("dialogue")
                if d not in dialogues:
                    err(f"{w}: objective waits for unknown dialogue {d}")
                if d != q.get("start_dialogue"):
                    err(f"{w}: dialogue objective {d} is not the quest's start dialogue (it would never open)")
            if o.get("where", {}).get("place") and o["where"]["place"] not in places:
                err(f"{w}: objective unknown place")
            cond(o.get("requires"), w)
    # cycles in `after`
    state: dict[str, int] = {}

    def visit(q: str) -> None:
        if state.get(q) == 1:
            err(f"cycle through quest {q}")
            return
        if state.get(q) == 2:
            return
        state[q] = 1
        for a in quests[q].get("after", []):
            if a in quests:
                visit(a)
        state[q] = 2
    for q in quests:
        visit(q)

    for did in used_dialogues:
        if did not in dialogues:
            err(f"unknown dialogue {did}")
    for did in dialogues:
        if did not in used_dialogues:
            err(f"dialogue {did} is never opened")
    reach_endings: set[str] = set()
    for did, d in dialogues.items():
        nodes = d["nodes"]
        if d["start"] not in nodes:
            err(f"dialogue {did}: bad start")
            continue
        seen: set[str] = set()
        stack = [d["start"]]
        while stack:
            nid = stack.pop()
            if nid in seen:
                continue
            seen.add(nid)
            n = nodes.get(nid)
            if n is None:
                err(f"dialogue {did}: missing node {nid}")
                continue
            effects(n.get("effects"), f"dialogue {did}/{nid}")
            nxt: list[str] = []
            if "branch" in n:
                for b in n["branch"]:
                    cond(b.get("requires"), f"dialogue {did}")
                    nxt.append(b["next"])
                if n["branch"][-1].get("requires"):
                    err(f"dialogue {did}/{nid}: last branch must be unconditional")
            elif "choices" in n:
                for ch in n["choices"]:
                    effects(ch.get("effects"), f"dialogue {did}/{nid}")
                    cond(ch.get("requires"), f"dialogue {did}")
                    for e in ch.get("effects", []):
                        if "ending" in e:
                            reach_endings.add(e["ending"])
                    if ch.get("next"):
                        nxt.append(ch["next"])
                def costs(ch):
                    return any(int(e.get("cash_inr", 0)) < 0 for e in ch.get("effects", []))
                if all(ch.get("requires") or costs(ch) for ch in n["choices"]):
                    err(f"dialogue {did}/{nid}: every choice is conditional or costs cash (could soft-lock)")
            elif n.get("next"):
                nxt.append(n["next"])
            elif not n.get("end"):
                err(f"dialogue {did}/{nid}: dead end without end flag")
            if "speaker" not in n and "branch" not in n:
                err(f"dialogue {did}/{nid}: node without speaker")
            stack.extend(nxt)
        for nid in nodes:
            if nid not in seen:
                err(f"dialogue {did}: unreachable node {nid}")
    for e in endings:
        if e not in reach_endings:
            err(f"ending {e} is not reachable from any choice")

    for sid, s in contracts.items():
        for k in ("origin", "dest"):
            if s[k] not in industries:
                err(f"story contract {sid}: unknown industry {s[k]}")
        for c in s.get("cargo_options", [s["cargo"]]):
            if c not in cargo:
                err(f"story contract {sid}: unknown cargo {c}")
        if s["origin"] == s["dest"]:
            err(f"story contract {sid}: origin == dest")
    # A main quest must not hang on the truck's body: its contract needs one
    # cargo an ordinary goods body takes (open, half body or container), as
    # the last option if the story wants something special first.
    for qid, q in quests.items():
        if q.get("kind") != "main":
            continue
        for o in q.get("objectives", []):
            s = contracts.get(o.get("story", ""))
            if s and not {cargo_class.get(c) for c in s.get("cargo_options", [s["cargo"]])} & {"secured_rigid", "bulk"}:
                err(f"{qid}: story contract {o['story']} has no cargo for an ordinary body (add a secured_rigid/bulk option)")
    for sid, s in story.get("story_sites", {}).items():
        if s["place"] not in places:
            err(f"story site {sid}: unknown place {s['place']}")
    for eid, e in events.items():
        for r in e.get("regions", []):
            if r not in {"konkan", "desh", "marathwada", "vidarbha", "gujarat", "southern"}:
                err(f"world event {eid}: unknown region {r}")
    for mid, m in messages.items():
        if m["from"] not in {*story.get("rel_tracks", []), "babu", "doctor", "teacher", "shinde", "driver", "vitthal", "radio"}:
            err(f"message {mid}: unknown sender {m['from']}")
    for f in sorted(read_flags - set_flags):
        err(f"flag {f} is read but never set")

    for e in errors:
        print("ERROR", e)
    print(f"story_lint: {len(quests)} quests ({sum(q['kind'] == 'side' for q in quests.values())} side), {len(dialogues)} dialogues, "
          f"{len(contracts)} story contracts, {len(events)} world events, {len(errors)} errors")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
