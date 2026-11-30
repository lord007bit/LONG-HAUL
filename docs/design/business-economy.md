# Business & Economy Design

**Status:** Proposed (Stage 0). This is a **fictional economy calibrated against researched Indian ranges**. In-game text never presents these numbers as real-world facts (research log rule). All values are *(cal)* unless they carry a citation.

---

## 1. Principles

1. **Every rupee has a cause.** All cash movement is posted to a double-entry **ledger** with a source event (contract id, fuel receipt at station X, salary for driver Y …). The UI shows projections; nothing edits balances directly.
2. **No fake passive income.** Fleet revenue exists only because a simulated driver drove a simulated truck along a simulated route, consuming fuel, time and wear.
3. **Readable, not a spreadsheet.** The player sees clear summaries, alerts and recommendations, with drill-down for those who want it.
4. **Driving stays valuable.** The player is the company's best driver. Story jobs, premium clients, certifications, discoveries and specialist cargo need *you*. Your driving also lifts company reputation (§8).

## 2. Money and time conventions

- Currency is the Indian Rupee, stored as integer paise.
- Display uses `en-IN` grouping (₹12,34,567) and compact forms (₹4.25 lakh, ₹1.3 crore) in all UI languages.
- **Time accounting:** all costs and revenues accrue per **game-day** at real-equivalent daily rates. Calendar months are compressed for seasonal storytelling (one season ≈ 3 calendar months; see the GDD §6), but **salaries, insurance, loan interest and leases accrue daily**, so the compressed calendar never distorts profitability. Payslips and EMIs are *billed* at the end of each calendar month and *computed* on days elapsed.

## 3. Industrial and regional economy

- **Industry node:** `{ type, region, outputs[{cargo, ratePerDay, stock, cap}], inputs[{cargo, demandPerDay, stock}], seasonality, priceModifier, owner (customer) }`. There are about 60 at launch (`world-geography.md` §3).
- Production consumes inputs where relevant (a sugar factory turns cane into sugar and molasses, a cement plant turns limestone and coal into cement). Stocks constrain output, so deliveries **matter**: a starved factory pays premium rates for inputs.
- **Seasonality** examples: cane crushing Oct–Mar [R18]; kharif harvest arrivals (soybean, cotton) in Oct–Dec; rabi arrivals (wheat, chana) in Mar–May; monsoon slowdown in construction (cement demand dips June–Sept); festive FMCG peak around Diwali; grape export season in Feb–Apr *(verify)*.
- **Regional price indices:** diesel price per state (base from [R7], with Maharashtra, Gujarat, Karnataka and Telangana differing by state taxes *(cal)*), plus a **fuel index random walk** with event shocks (e.g. a crude price jump). Freight rates follow demand pressure and competition.
- **Off-map trade:** border transfer yards generate import and export demand, giving the region national context.

## 4. Cost model

| Cost | Model | Anchor |
|---|---|---|
| Fuel | Physical consumption × econScale × local diesel price | Diesel ₹95–100/L [R7] |
| Tolls | Per plaza by vehicle class and axles; FASTag wallet; 1.25× by UPI without a valid tag | [R9] |
| Maintenance | Scheduled services (oil, filters, greasing), consumables | *(cal)* |
| Repairs | Parts + labour × workshop tier; misdiagnosis risk at low-tier shops | *(cal)* |
| Tyres | Per-tyre replacement (radials cost more and last longer) | *(cal)* |
| Insurance | Vehicle (comprehensive or third party) + optional cargo transit insurance; premium by vehicle value, claims history and Defensive Driving skill | *(cal; research log §7.4)* |
| Driver pay | Monthly salary accrued daily + per-trip allowance (*bhatta*) for food | ₹18k–60k/month band [R8] |
| Loans | Truck finance (EMI), working-capital loan, depot loan; daily-accrued interest; missed EMIs → penalty → repossession after warnings | Interest *(cal; research log §7.4)* |
| Depot costs | Purchase or lease, utilities, staff, module upkeep | *(cal)* |
| Fines | Overloading (weighbridges [R1]), speeding, documents | *(cal; fines presented generically)* |
| Cargo claims | Damage beyond threshold minus insurance | *(cal)* |
| Permits and registration | National Permit fee, company registration (abstracted) | *(abstracted; verify)* |
| Taxes | **Simplified fictional "business tax"** on profit for registered companies. GST complexity is abstracted and explained in a tooltip as a simplification | Research log §7.5 |
| Food and rest | Dhaba meals, Vishram Ghar beds (₹112 per 8 h, inspired by [R21]) | [R21] |

## 5. Business stages (brief §12.1)

| Stage | Entry criteria *(cal)* | Unlocks |
|---|---|---|
| 1. Independent driver | Start: 1 used truck (₹3.8 lakh, part-financed), ₹40,000 cash, ₹2.5 lakh loan outstanding | Board jobs, phone jobs |
| 2. Registered owner-operator | Register a proprietorship (fee) after Chapter 1 | Company ledger, GST-abstracted invoicing, access to factory transport desks, better rates |
| 3. Small transport business | Own 2+ trucks **and** hire the first driver (Chapter 4) | Fleet assignment, company contracts, recruitment |
| 4. Multi-truck fleet | 5+ trucks, business reputation ≥ 30 | Industrial contracts, insurance fleet policies |
| 5. Regional logistics company | First depot + 10 trucks | Depot network, key accounts |
| 6. Multi-depot network | 3+ depots in 2+ regions | Network planning, cross-docking, tenders |
| 7. Major logistics enterprise | 8+ depots, 50+ trucks, business reputation ≥ 75 | Project cargo, corporate story arc, empire challenges |

There is no hard cap on fleet size. The practical limits come from management capacity (Business Management attribute and Fleet Management skill), cash flow and driver availability.

## 6. Employees (drivers and staff)

**Driver profile:**

- Name, age, home region and languages.
- Level (1–20), XP, experience years, salary expectation.
- Personality traits: e.g. *Cautious*, *Speed-lover*, *Family man/woman — prefers home routes*, *Night owl*, *Mentor*, *Hot-headed*.
- Reliability, driving skill, fuel efficiency, cargo care, ghat competence, route preferences (region and corridor), specialisations (tanker, ODC, reefer, container), growth potential (hidden until revealed by the Recruitment skill), fatigue tolerance, morale and loyalty.

**Lifecycle:**

- **Recruitment:** candidates appear at transport nagars, through referrals (characters) and through job ads. There is an interview conversation, then an **employment agreement**: salary, bhatta, home-time policy, driving-hours policy and probation.
- **Assignment:** to a truck (assignments can be fixed or pooled), a home depot, and a dispatch mode (manual per contract, or automatic within rules).
- **Training:** courses (e.g. a Defensive Driving course at a driver-training institute, a reefer course, ODC certification) cost money and time and raise skills.
- **Progression:** drivers gain XP from trips, traits can evolve, and some ask for raises or leave.
- **Discipline and dismissal:** warnings, suspension or termination (with a notice-pay cost and reputation effects). Fairness matters to business reputation and candidate quality.
- **Company driving-hours policy:** "Legal (8 h/day, rest after 5 h [R17])", "Extended (10 h)" or "Push" (no limit). Stricter policies are slower but have lower accident and fatigue risk, better morale, and better reputation. "Push" makes more money until it doesn't.

## 7. Fleet simulation (the core of the business)

### 7.1 Two fidelity levels, one truth

- **Macro simulation (default, far from the player):** each assigned truck follows its **actual route on the road graph**, segment by segment. Travel time per segment comes from the truck's power-to-weight ratio (gradient-aware), road class and quality, traffic density (time of day), weather, driver skill and traits, and closures and diversions.
- At each segment boundary the sim posts **fuel consumption** (from a calibrated consumption model of the truck spec, load, gradient and driver efficiency), **tolls** at real plazas, and **wear** increments.
- It schedules **rest** at dhabas, Vishram Ghars or depots per the hours policy.
- It **refuels** at actual fuel stations (with price variation) or depots with fuel facilities.
- It rolls **events**: breakdowns from component condition (the same hazard model as the player's truck), punctures, accidents (risk from driver skill, fatigue, weather and road), delays and checkpoints.
- **Physical promotion:** when an AI fleet truck enters the player's streaming radius, it is **spawned as a physical traffic vehicle** at its exact route position (company livery, driver name tag) and handed back to the macro sim on exit. *You can overtake your own trucks on NH48.*
- Validation guarantees parity: a macro trip and a physically driven trip on the same route must agree on time and fuel within a tolerance band.

### 7.2 Outcomes

The contract result (on time, damage %) is computed from the events, and payment is posted. Driver XP and morale update. The truck's condition updates. Reports aggregate everything.

### 7.3 Dispatch

- **Manual:** pick a contract → pick truck + driver → the system validates config and certifications and shows estimated profit (revenue − fuel − tolls − salary share − wear) → confirm.
- **Rules (with the Fleet Management skill):** e.g. "Keep the reefers on the Hyderabad pharma account", "Auto-accept cement jobs ≥ ₹55/km from Chandrapur", "Return to depot for service when any component < 40%".

## 8. Depots

Depots are **physical plots** in the world (10 at launch, e.g. Solapur MIDC, Chakan, Bhiwandi, Butibori, Hubballi, Gandhidham, Shamshabad/Hyderabad outskirts, Waluj, Nashik, Hazira). The player can visit, walk around and see their trucks parked.

| Module | Levels | Effect |
|---|---|---|
| Parking bays | 4 → 40 | Fleet capacity based here; secure parking (no theft events) |
| Workshop | 1–3 | In-house servicing at parts cost + staff wages, faster turnaround, enables scheduled maintenance automation; level 3 does major overhauls |
| Fuel facility | 1–2 | Bulk diesel at a discount *(cal)*, which reduces exposure to price spikes |
| Driver rest house | 1–3 | Full rest, morale +, attracts better candidates |
| Warehouse | 1–3 | Cargo storage: enables **cross-docking** (split long contracts into legs and swap drivers) and **consolidation** (combine part loads into full loads) |
| Loading equipment | Forklift / crane / conveyor | Faster loading at your depot; enables certain heavy cargo handling |
| Dispatch office | 1–2 | Regional job-board reach; contracts originate from your depot (company contracts) |

**Network effects:** depots shorten empty km (trucks return to the nearest depot), enable relay operations (a driver change at a depot keeps trucks moving within hours rules), and increase regional standing. Each depot has **running costs** (lease or EMI, staff, utilities, upkeep), so poorly located depots lose money. *This is an investment decision with consequences.*

## 9. Finance UI and reports

- **Company dashboard:** cash, 7- and 30-day P&L, cash-flow forecast, active trips on a map, alerts (EMI due, truck service overdue, driver fatigue, a contract at risk).
- **Reports:** P&L by period, by truck, by driver, by customer and by depot; cost breakdown (fuel, tolls, salaries, maintenance, insurance, interest, fines, claims, depot costs, tax); balance sheet (assets at depreciated value, loans and payables); KPIs (revenue per km, cost per km, empty-km %, on-time %, utilisation).
- **Reconciliation:** the sum of ledger postings must equal the cash change exactly. This is an automated invariant test (`../qa/testing-strategy.md`).

## 10. Calibration snapshots (targets for the balance simulator)

| Phase | Typical state | Target net income per game-day *(cal)* |
|---|---|---|
| Ch1 (first hours) | 1 used ICV, 2–3 jobs/day, EMI ₹600/day | ₹3,000–8,000 |
| Ch2–3 | Upgraded truck or MCV, better rates, certifications | ₹10,000–25,000 |
| Ch4 | 3–5 trucks, 2–4 drivers | ₹25,000–60,000 (with volatility) |
| Ch5 | 10–25 trucks, 1–3 depots | ₹1–3 lakh |
| Ch6 | 50+ trucks, 8+ depots | ₹5–15 lakh, with large fixed costs and risk |

Rule of thumb for an owner-driver truck: fuel ≈ 50–60% of operating cost, driver ≈ 10–15%, tolls ≈ 8–12%, maintenance and tyres ≈ 10–15%, insurance and finance the rest *(cal, to be sanity-checked against research log §7.3–7.4)*.

**Fleet maintenance (Stage 6, A1).** Company trucks driven by employees pay a running upkeep per km on top of component wear: tyres, oil, filters and small parts by vehicle class (`business.json` `fleet.upkeep_inr_per_km`), raised by poor driver care (`upkeep_care_slope`) and lowered by depot workshop tiers (`upkeep_workshop_disc_per_tier`). It is posted to `maintenance`. Shared wear was left unchanged so the owner-driver's own truck and the Stage 3 workshop economy do not shift. Measured with `tools/balance/fleet_probe.gd` (40 trucks, 20 days): maintenance is 10.8 % of fleet operating cost on extended hours and 11.6 % on legal hours, inside the 10–15 % rule of thumb (previously 2–5 %). Fleet profit stays positive under both policies (+₹1.65 L/day and +₹1.31 L/day).

## 11. Failure and recovery

- Bankruptcy pressure (negative cash, missed EMIs) triggers warnings, then restructuring options (sell assets, refinance at worse terms, a family loan story event), and only then repossession.
- **The player can never lose their original truck to repossession without an explicit confirmation**; it is the emotional anchor. Instead, other assets are liquidated first.
- *Stage 6 status (follow-up, implemented):* the rules above are in the game.

  **Cash never goes negative: the bank's cash-credit (overdraft) line**

  Who has it: every owner (`CreditLine`, `game/Sim/Business/credit_line.gd`). Indian transport operators run a CC/OD account for the same reason.

  - **What draws on it:** costs the owner cannot stop once a truck is on the road. Roadside and accident repairs, fines, tolls, wages and similar bills post to cash as before. After every command and every tick, `settle()` moves any shortfall onto the `overdraft` liability, and positive cash repays the line first (the sweep).
  - **The limit:** `finance.overdraft` in `business.json`.
    - Base ₹50,000.
    - Recomputed daily as 20 % of annualised 30-day turnover.
    - Capped at ₹50 lakh.
  - **Interest:** 14 % a year, posted daily on the amount drawn. The part over the limit pays +4 %.
  - **Over the limit:** the bank warns, and after **7 days in a row** it converts the excess into a working-capital term loan (12 months, +3 %). That is restructuring before any asset is touched.
  - **What may use it:** essentials may use the unused limit:
    - roadside and workshop repairs, and servicing;
    - diesel;
    - rest stops;
    - overdue EMIs and EMI auto-debit;
    - penalties for failed or cancelled deliveries;
    - selling a truck or depot to get out of debt.
  - **What needs real cash:** discretionary spending (trucks, upgrades, body changes, customisation, depots, hiring, training, story purchases). Servicing stays on the essential side on purpose: blocking it while in overdraft would cause breakdowns that cost more (a debt spiral).
  - **Why these numbers (decided, Stage L start; the user delegated the call):** they are kept as shipped.
    - *Limit 20 % of turnover:* the turnover method Indian banks use to size MSME working-capital limits (the Nayak Committee norm), so it reads as real to Indian players. Tied to turnover, the line grows with the company and cannot be farmed by a company that does not trade.
    - *14 % interest, +4 % over the limit:* close to real MSME cash-credit rates. Dearer than a term loan, so the line is a cushion, not cheap money, and refinancing it into a working-capital loan is the sensible move (the game lets that loan always repay the line, even at the debt cap).
    - *7 grace days:* long enough for one or two deliveries to pay a surprise bill back, short enough that a company cannot live on the line.
    - *The slower campaign (59–116 real hours to an ending, was 61–128) is kept.* An owner deep in overdraft has to pay it down before growing, which is the lesson this system teaches. All three endings finish on every probe seed, nobody loses the last truck, and the longest run is under the 140 h acceptance cap. Easing it would mean cheap credit or free spending while in debt, and both undercut the business side of the game.
  - **Where the owner sees it:**
    - the header shows "Overdraft: drawn of limit" in place of cash;
    - the finance tab has an **Overdraft used** card;
    - the balance sheet counts the overdraft in liabilities;
    - the bank's notices are dashboard alerts and driving toasts (`FinanceNotices`).

  **The original truck is protected**

  `FleetState.original_truck` is the starter truck; v5 saves migrate it to `veh.000001`. The only truck left is protected too.

  When the bank's three-strikes limit is reached on a loan:

  1. **A truck's own loan** (not protected): the bank repossesses that truck. It is the loan's collateral.
  2. **The protected truck's loan, or a business loan:** `BankRecovery` first sells other trucks that have equity (most equity first, so fewest trucks go) at 85 % of trade-in, to raise the arrears. It never sells the active, original or protected truck.
  3. **Still short:** the bank **holds** (`repossession_held`). The owner then chooses:
     - **Pay overdue EMI**;
     - **Restructure loan** (`FleetCommands.RestructureLoan`): +6 months, +2 % APR, arrears added back to the balance; the confirm dialog shows the new terms;
     - **Hand truck to the bank** (`FleetCommands.SurrenderTruck`): a danger confirm dialog; this is the explicit confirmation the rule requires.
  4. **Depot mortgages:** the depot is seized as before.

  **Tests:** `test_credit_line.gd`, `test_fleet.gd`, `test_fleet_screens.gd`, `test_business_screen.gd`.
