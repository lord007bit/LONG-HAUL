# Stage 6 work plan (tracking)

Started 2026-11-29 on the user's go-ahead ("Proceed to stage 6 now"). Stage 5 approved and merged (PR #7, `8e3ce1a`).
This file tracks the work packages; the final account is `stage-6-report.md`.

## A. Stage 5 follow-ups (user decisions, 2026-11-29)

| ID | Item | User decision |
|---|---|---|
| A1 | Fleet maintenance share 2–5 % (target 10–15 %) | "Do what is best through game POV" |
| A2 | Hours policy decides fleet profit | Accepted as is |
| A3 | Level-1 Vidarbha boards empty | Fix if a fix is needed |
| A4 | **Bank loan picker** (immediate priority) | Amount slider/steppers snapped to clean steps from a minimum floor to the credit limit, presets 25 % / 50 % / Max; terms 6 / 12 / 18 / 24 months with APR slightly higher for longer terms; live principal, APR, total interest, total repayment, EMI before confirming; debt caps; early payoff waiving future interest |
| A5 | Roadside assistance | Keep "limp to workshop" without the Roadside Rescue skill; the breakdown UI must say *why* (point to the skill in the tree) and highlight the nearest workshop on the map/GPS |
| A6 | 3D depots, final fleet-truck models | Stage 6 replaces them (plan item C/D) |

### Progress log

- **A4 done (Impl + Test).** `Sim/Business/business_loans.gd` (pure rules: steps, minimum, limit = min(kind limit, debt-cap room), term APR premium +0/0.5/1/1.5 points, quote, payoff quote). Working capital: ₹25k–₹5 L in ₹5k steps, 6/12/18/24 months, 15–16.5 % APR. Depot mortgage: 70 % of book value, ₹1 L minimum, ₹25k steps, 24–60 months. Company debt cap: total loans ≤ 70 % of assets. `TakeLoan` validates through the same quote (errors `ERR_BIZ_LOAN_MIN`, `ERR_BIZ_LOAN_STEP`, `ERR_BIZ_DEBT_CAP`). UI: `UI/Components/Business/loan_picker.tscn` (slider + −/+ + 25 %/50 %/Max + term buttons with APR, live principal/APR/EMI/total interest/total repayment) on the business screen; the depots tab gets "Mortgage depot…"; selecting a loan shows the early payoff and the interest it waives. Tests: `test_business_loans.gd` (5), `test_loan_picker.gd` (4), updated `test_business.gd`, `test_depots.gd`, `test_business_screen.gd`. Not checked by eye: no display in the sandbox (layout covered by ui_scene_lint and the UI tests).
- **A5 done (Impl + Test).** A breakdown the player cannot fix (no Roadside Rescue) now says why: toast `HUD_ROADSIDE_NO_RESCUE` names the failed part, the skill, its tree (Mechanic) and the key that opens the skill tree. Opening the skill tree from the road while the guide is active lands on Roadside Rescue (new `ScreenBase.apply_params`, param `focus_skill`). `Sim/Roads/service_finder.gd` finds the nearest workshop by driving time (4 nearest by line, routed); the GPS route is set to it, the HUD route row reads "Workshop · {place} · {km} km", and the map draws a ring on that workshop pin at any zoom. The guide clears on arrival ("press G for the yard and workshop") or once the truck is repaired. Design kept: no paid rescue without the skill. Tests: `test_routing_pois.gd` (nearest = brute-force quickest), `test_open_world_ui.gd` (highlight, HUD row), `test_career_screens.gd` (skill focus), `test_career_drive.gd`, `test_open_world.gd` (end to end from a real failure event).
- **A1 done (Impl + Test).** Fleet trucks now pay a per-km **running upkeep** (oil and filters, greasing, tyre rotation and retreading, alignment, small running repairs), booked to maintenance on every leg: ₹1.1–4.8/km by class (LP1109 ₹2.3, Signa 3523 ₹3.4), ±15 % for driver care, −8 % per depot-workshop tier at the leg's start; it is in the dispatch estimate too. The player's own truck is unchanged (it pays through workshop visits). Probe `tools/balance/fleet_probe.gd` (40 trucks, 20 days): maintenance share **4.8 → 10.8 %** (extended) and **5.9 → 11.6 %** (legal), ₹4.2–4.6/km; profit extended ₹205k → ₹165k/day, legal ₹141k → ₹131k/day (both still positive). Test: `test_fleet_sim.gd::test_running_upkeep_per_km_by_class_care_and_workshop`.
- **A3 done (Impl + Test).** Probe of 16 Vidarbha/Khandesh towns at level 1 before the fix: Nagpur, Butibori, Wardha, Hinganghat, Warora had 1 takeable load; Chandrapur, Jalgaon, Dhule, Bhusawal 0; Amravati, Akola, Khamgaon, Mehkar, Karanja, Chalisgaon had no shippers at all. Fixes: (1) six regional sites from the real district economies (fictional operators): Amravati Cotton Market, Akola Dal & Oil Mills, Hinganghat Spinning Mill, Wardha Steel Works, Khamgaon Cotton & Oil Market, Dhule Textile Park — cotton belt → spinning mills, soy/tur → dal and oil mills, Chandrapur coal → Wardha steel → Butibori MIDC; (2) consignees are drawn with a distance preference (weight halves at 250 km, `ContractGenerator.BUYER_KM_HALF`); (3) board-guarantee loads go only to consignees the driver's level allows (under 400 km before level 4) when such buyers exist; (4) the nearby-pickup fallback now tops the board up to the guaranteed 2 (was: only when 0), and towns with no shipper in phone range (Mehkar) get guarantee loads picked up at the nearest shippers. After: all 16 towns have ≥ 2 takeable level-1 loads (two seeds tested). Test: `test_rpg_contracts.gd::test_level_one_boards_in_vidarbha_and_khandesh_have_fitting_jobs`. Balance (64 careers): L2 0.23 h, L5 1.78 h, L10 8.12 h, Ch1 ₹5,350/day — PASS. At 32 careers L2 reads 0.33 h (MISS): level-2 time is bimodal (0.19 h if the second job is a short local run, 0.35–0.42 h if the bot takes a 250–390 km run), and the share of fast careers is unchanged from Stage 5 (36/64 before, 37/64 after, same seeds), so the 32-career median falls either side of the line by chance.
- **B done (Impl + Test).** Story engine in `Sim/Story/` (conditions on quests, nodes and choices; relationship tracks; integrity; chapters; endings; phone messages; story contracts, sites, drivers and dealer listings), data generated from `tools/career/story_campaign.py` into `Data/Career/story.json`: 70 quests (6 chapters, 25 side stories), 43 story contracts, 9 world events (monsoon flood, fuel shock, Diwali rush, strike…), three endings (merger, co-op, Patil Roadlines). Gate decision: chapters open on level **and** company stage and quest conditions, Ch2 L5–6, Ch3 L9–12, Ch4 L12–16, Ch5 L15–20, Ch6 L18–24. Choices that cost money are locked until the player has the cash (`STORY_REQ_CASH`, `ERR_STORY_CHOICE_LOCKED`). Ch4 "two trucks" sets aside a fair used LP 1109 at the Dharashiv dealer (₹4.2 L, "Set aside for you"), because regular dealer stock is out of reach in Ch4; it lives in the already-saved `fleet.listings`. **Save version stays 5**: story state was already serialized and nothing else changed shape. Missed EMIs can be paid off before repossession: **Pay overdue EMI** (`FleetCommands.PayArrears`) in the garage and on the finance tab clears the arrears and resets the missed count. The protected-original-truck rule (business-economy §11) is **not implemented**: carried over (three misses still repossess any truck). Roadside and accident repairs still post without a cash check (cash can go negative; the player recovers through a working-capital loan or a sale). `CampaignBot` + `tools/balance/campaign_probe.gd` play whole careers: pay arrears, then working-capital loan, then sell a non-original truck; body-fit used-truck buys; leases a depot once cash covers a month. Six seeds, two per ending, finish in **61–128 real hours** with no soft-locks (merge 67/128, co-op 103/125, Patil 83/61); `test_campaign_autopilot` checks every ending and that the last truck is never lost. CI was red since A5 because three pins were stale; they are updated: the network fingerprint (A3's six freight sites add POIs), the cargo count (38 → 42 story cargos), and a test memo key that did not exist (`FIN_MEMO_DELIVERY_PAYMENT`). Full gate: 475/475.

## B. Story campaign (stage-0 §10 Stage 6; story-characters.md)

- B1 engine: conditions on nodes/choices, relationship tracks, integrity, chapter tracking, more trigger events, endings, phone/messages.
- B2 content: Chapters 1–6 main missions, the five choices and the final choice (three endings).
- B3 side stories.
- B4 world events (Sim): festivals/closures, monsoon flood, fuel shock, strike.
- B5 UI: quest journal, phone/messages, chapter cards, ending screen.
- B6 tests: quest-state tests, full-campaign autopilot runs (every ending reachable).

## C. 3D locations

- C1 workshop and dealer yards in towns (drive in to open the service).
- C2 depot yards at depot sites.
- C3 dock markers at industries + docking detection (Stage 4 carry-over #8).

## D. Trucks

- D1 production models for the 11 trucks with interiors (bpy pipeline).
- D2 company livery on promoted fleet trucks.

## E. Audio

- E1 engine banks through the Stage 4 recorded slot.
- E2 music and radio.

## F. Photo mode. G. Final art pass. H. Text metadata, pseudo-locale, cultural self-review. I. Gate, report, PR.
