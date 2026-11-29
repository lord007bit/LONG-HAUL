# RPG Progression Design

**Status:** Proposed (Stage 0). All numbers are *(cal)*. They are tuned by the balance simulator (`tools/balance`, Stage 4) and playtests.

---

## 1. Core principle: "Player skill drives the truck; character skill shapes the career"

The physics never lies. A level-40 character in an overloaded truck still fades its brakes on Kasara ghat. Character progression changes:

1. **Opportunity:** which contracts, customers, certifications and vehicles are available.
2. **Information:** HUD aids, diagnostics, forecasts and hidden traits.
3. **Human factors:** fatigue, heat tolerance, cargo-securing quality, negotiation outcomes, repair competence, and staff performance.
4. **Economics:** prices, costs, rates, insurance and loan terms.
5. **Options:** new interactions such as DIY repairs, negotiation, multi-stop jobs and depot types.

Every effect has a **visible surface** in the UI: a gauge, an option, a number in a quote, or a dialogue line. That way the player can *see* why a skill matters.

## 2. Character profile (persisted in saves)

Name, portrait/appearance, background, home town (default Dharashiv), level, XP, unspent attribute and skill points, the six attributes, unlocked skills, specialisations, certifications (HGV, tractor-trailer, hazardous goods, ODC, ghat endorsement), professional reputation, business reputation, per-customer relationships, per-region standing, achievements, statistics (economic km, game km, hours driven, deliveries, tonnes, on-time %, damage-free %, fines, accidents, fuel used, money earned and spent), owned vehicles and mastery, story progress and choices.

## 3. Backgrounds (start choice)

| Background | Story flavour | Attributes (Drv/End/Log/Neg/Mech/Biz) | Starting perk |
|---|---|---|---|
| **Khalasi se Driver** (cleaner turned driver) | Years as a khalasi (helper) on a long-haul truck before getting a licence | 3/3/1/1/3/1 | Puncture change is 25% faster; knows the mentor already |
| **Shetkari Kutumb** (farming family) | Grew up on a Marathwada farm; knows mandis and traders | 2/3/2/2/2/1 | Better first offers at APMC mandis; starts with 1 extra local customer contact |
| **Commerce Graduate** | B.Com from a Latur college, worked at a transport office | 1/1/3/2/2/3 | Route planner cost estimates from the start; slightly better loan terms |

## 4. Attributes (1–10)

Points come from the background (12 total) and **+1 every 2 levels** (25 more by level 50). No attribute can be maxed early, so builds diverge.

| Attribute | Concrete effects *(cal)* | Where the player sees it |
|---|---|---|
| **Driving** | Lowers fatigue-induced control noise (steering drift and delayed response once fatigued). Unlocks aids at 3/5/7: braking-distance predictor, trailer-path predictor, ghat descent advisor. Required for certification tests. | Fatigue overlay, HUD aid toggles, certification screen |
| **Endurance** | Fatigue gain −4% per point. Heat penalty in non-AC cabins −8% per point. Rest efficiency +5% per point. Longer safe continuous driving before micro-sleep risk. | Fatigue meter tooltip, rest-time estimates |
| **Logistics** | Job-board offers +1 per point. Remote board visibility (phone) radius grows. Cargo-securing rating +3% per point. Unlocks multi-stop jobs at 4 and time-critical jobs at 6. | Board size, cargo-securing gauge, contract filters |
| **Negotiation** | Wider counter-offer window in negotiation. Dealership buy/sell margin ±1% per point. Faster customer relationship gain. Loan rate −0.15 pp per point. | Negotiation UI range, price quotes |
| **Mechanical Knowledge** | Inspection reveals more components. DIY roadside repairs unlocked. Workshop "upsell" detection (§6.4). Earlier failure warnings. | Inspection report detail, repair options |
| **Business Management** | Management capacity (employees before overhead penalty) +2 per point. Admin cost −. Report detail. Loan limit +. | Company dashboard capacity bar, report tabs |

## 5. XP and levels

### 5.1 XP sources

| Activity | XP formula / amount *(cal)* |
|---|---|
| Delivery | `20 + 1.2 × econKm × cargoDifficulty × quality` (quality 0.5–1.5 from timeliness, damage, infractions) + bonuses |
| Bonuses | First delivery to a new customer +150 · Night +10% · Monsoon or heavy rain +15% · Ghat route +10% · Zero damage +10% · Early +5% |
| Exploration | New town +100 · New business discovered +60 · Shortcut found +200 · Scenic viewpoint +80 · Region first entry +500 |
| Story missions | 500–5,000 by chapter |
| Truck mastery level-up | 150 × new level |
| Certifications | 1,000–3,000 |
| Challenges (professional) | 300–2,500 |
| Business milestones | First hire +1,500 · First depot +3,000 · Company stage up +5,000 |
| Customer relationships | Reaching "trusted" with a customer +800 |
| Helping stranded drivers (world event) | 150–400 |

*Example:* a 300 km standard job of difficulty 1.0 and quality 1.1 earns `20 + 1.2 × 300 × 1.0 × 1.1 ≈ 420` XP. A 1,500 km ODC job of difficulty 2.0 and quality 1.2 earns about 4,340 XP.

### 5.2 Level curve

`XP_to_next(L) = 800 + 450 × (L − 1)^1.5`, soft cap at level 50, followed by "Ustad ranks" that are prestige only.

| Level | XP for next level | Cumulative | Target play time *(cal)* |
|---|---|---|---|
| 2 | 1,250 | 800 | ≈ 15 min (2 deliveries) |
| 5 | 4,400 | ≈ 9,500 | ≈ 2 h |
| 10 | 12,950 | ≈ 52,000 | ≈ 8–10 h |
| 20 | 38,060 | ≈ 290,000 | ≈ 25 h |
| 30 | 71,000 | ≈ 830,000 | ≈ 50 h |
| 40 | 108,800 | ≈ 1.75 M | ≈ 80 h |
| 50 | — | ≈ 3.07 M | ≈ 110–130 h |

XP income grows naturally with longer, harder contracts, business milestones and fleet achievements, so the curve feels steady rather than grindy. The balance simulator verifies these targets in Stage 4.

### 5.3 What levels unlock

- +1 skill point per level, plus a bonus point at each chapter milestone (about 58 by the end game vs. about 80 needed to max everything, which forces choices).
- Contract tiers: Tier 1 (L1), Tier 2 (L6), Tier 3 (L15), Tier 4 (L25) and Tier 5 (L35), combined with the reputation gate (§7).
- Dealership access (premium Vajra dealership from L18 + reputation).
- Specialisation choices at L15 and L30 (§6.6).

## 6. Skill trees

Five trees. Nodes have 1–3 ranks. Tier gates require points spent in the tree, a character level and sometimes an attribute minimum.

### 6.1 Professional Driver

| Node | Ranks | Effect | Visible surface |
|---|---|---|---|
| Smooth Operator *(smooth driving)* | 3 | Cargo damage from jerk −15/30/45% | Smoothness meter HUD |
| Eco Driving *(fuel-efficient)* | 3 | Eco-coach (optimal gear/RPM band); habit effects (tyre checks, coasting) −3/6/9% fuel | Eco band on tachometer, trip fuel report |
| Brake Master *(braking mastery)* | 3 | Brake-temperature gauge (R1); auto exhaust-brake blending option (R2); brake wear −15% (R3) | New gauge, option toggle |
| Cornering *(advanced cornering)* | 2 | Rollover-margin indicator; off-tracking guide lines | HUD overlay |
| Reverse & Park *(reversing and parking)* | 3 | Dynamic reversing trajectory; docking bonus +; "precision dock" premium clients | Reverse overlay, client tags |
| Rough Roads *(difficult-road mastery)* | 2 | Earlier pothole highlighting at night; roughness damage −20% (line choice); **ghat endorsement** | Hazard highlights, certification |
| Defensive Driving *(accident prevention)* | 2 | Subtle cues for AI cut-ins and hazards; insurance premium −8% | Cue icons, insurance quote |
| Long Haul *(long-haul proficiency, capstone)* | 1 | Safe continuous driving +45 min; night fatigue −20%; unlocks ">1,000 km legend" contracts | Fatigue tooltip, contract tag |

### 6.2 Heavy Transport Specialist

| Node | Ranks | Effect |
|---|---|---|
| Heavy Loads | 2 | Contracts > 25 t; securing rating for heavy blocks +10/20% |
| Trailer Handling | 2 | Coupling alignment HUD; **tractor-trailer certification test** |
| Multi-Axle Mastery | 2 | Lift/tag axle management (lift when empty: tyre wear −), 14- and 16-wheeler contracts |
| Load Stability | 2 | Slosh/shift indicator; tanker contracts |
| Difficult Terrain | 2 | Diff-lock advisor; quarry and mine contracts (haul roads) |
| Oversized Cargo | 2 | **ODC certification**; route envelope planner (bridge and flyover clearances) |
| Specialized Transport *(capstone)* | 1 | Modular hydraulic trailer projects; escort coordination; project-cargo story arc |

### 6.3 Logistics Specialist

| Node | Ranks | Effect |
|---|---|---|
| Route Planning | 2 | Planner modes (fastest / cheapest / avoid tolls / avoid ghats); exact toll + fuel estimates |
| Cargo Scheduling | 2 | Two concurrent contracts (backhaul pairing); return-load suggestions |
| Contract Negotiation | 3 | Negotiation interaction: counter-offer on rate and deadline |
| Multi-Stop Deliveries | 2 | Multi-drop distribution contracts (FMCG, pharma) |
| Time-Critical Freight | 2 | Express and emergency contracts; one deadline-extension request per contract |
| Logistics Optimization | 2 | Part-load consolidation at depots; fleet empty-km −10/20% |
| Customer Management *(capstone)* | 1 | Recurring contract slots +2; relationship decay −50% |

### 6.4 Mechanic

| Node | Ranks | Effect |
|---|---|---|
| Engine Knowledge | 2 | Engine diagnostics; DIY oil service at workshop bays (parts-only cost) |
| Tyre Care | 2 | Tyre wear −10/20%; puncture change time −50% |
| Repair Proficiency | 3 | DIY repair of minor components; repair time − |
| Troubleshooting | 2 | **Detects workshop misdiagnosis and upsells.** Low-tier workshops sometimes misdiagnose (a systemic risk) |
| Maintenance Planning | 2 | Predictive maintenance calendar; fleet service optimisation |
| Component Longevity | 2 | Global wear rates −5/10% (care habits) |
| Roadside Rescue *(capstone)* | 1 | Temporary fixes (air leak, leaf clamp, hose) for limp-home; help stranded drivers (world events) |

### 6.5 Entrepreneur

| Node | Ranks | Effect |
|---|---|---|
| Recruitment | 2 | More candidates; reveal hidden traits |
| Driver Training | 2 | Training courses cheaper and faster; trainee growth + |
| Fleet Management | 3 | Management capacity +; dispatch automation rules |
| Business Negotiation | 2 | Loan, insurance and lease terms; bulk vehicle discounts |
| Depot Management | 2 | Depot module costs −; depot capacity + |
| Financial Planning | 2 | Cash-flow forecasts; better loan structures; legal tax-planning options *(fictional tax model)* |
| Company Expansion | 1 | Open depots in new regions |
| Commercial Relationships *(capstone)* | 1 | Key-account industrial clients; tender bidding |

### 6.6 Specialisations (at L15 and L30)

Each requires points in the relevant trees and grants a unique perk, a title and story recognition:

- **Ghat Ustad**: ghat contracts pay +12% and fade warnings come earlier.
- **Cold-Chain Expert**: reefer spoilage tolerance + and pharma clients.
- **Project Cargo Haulier**: ODC permits processed faster.
- **Master Mechanic**: your depot workshops gain +1 quality tier.
- **Fleet Strategist**: AI driver route efficiency +.
- **Mandi Network**: agricultural season bonuses.

## 7. Reputation

| Track | Range | Effects |
|---|---|---|
| **Professional reputation** (you as a driver) | 0–100 → tiers *Naya* (New), *Bharosemand* (Reliable), *Anubhavi* (Experienced), *Ustad* (Master), *Legend* | Contract tiers, premium clients, story beats, driver recruitment appeal |
| **Business reputation** (the company) | 0–100 | Tender eligibility, loan terms, candidate quality, key accounts |
| **Customer relationship** | −100 … +100 per customer | Rates, recurring contracts, exclusive cargo, tolerance for delays |
| **Regional standing** | 0–100 per region | Local job-board quality, depot permits, dhaba rumours |

Gains come from on-time, damage-free deliveries, helping others, and fair employment practices. Losses come from late or damaged deliveries, fines, accidents, overloading exposure and mistreating employees. **Reputation decays slowly toward a baseline**, so it rewards sustained professionalism rather than one-time grinding.

## 8. Achievements

About 120 achievements in categories: Road (distance, regions, ghats, monsoon), Craft (damage-free streaks, precision docking), Cargo (each cargo class), Machines (mastery, collection, restoration), People (relationships, employees' growth), Business (milestones), Story (chapters, choices), Discovery (shortcuts, landmarks, dhabas tasted).

Examples: *"Pehla Safar"* (first delivery), *"Kasara Climber"* (climb Kasara ghat at full load with no brake-fade event), *"Monsoon Veteran"* (50 deliveries in heavy rain), *"Thali Trail"* (eat at a dhaba in every region), *"Sathi for Life"* (mastery 10 on the original truck).

## 9. Fatigue and well-being (human-factor system)

- Fatigue rises with driving time, at night, in heat (non-AC cabs) and in heavy traffic. It falls with breaks (tea stall: small; meal: medium; sleep: full).
- Legal reference: 30 min rest after 5 h and 8 h/day [R17]. The game **advises** compliance. Severe fatigue increases control noise and micro-sleep risk (a brief screen dim plus loss of input, with clear warnings first).
- For employees, *your company policy* on driving hours affects accident rates, morale and reputation (see `business-economy.md` §6).

## 10. Anti-grind safeguards

- Varied XP sources; exploration and story XP make up a meaningful share.
- Diminishing returns on repeating the same route and customer within a short window (−10% per repeat, recovering after 2 game-days).
- Level gates are paired with reputation, so the player cannot skip being reliable.
- The balance simulator flags any level that needs more than 2× the median time of its neighbours.
