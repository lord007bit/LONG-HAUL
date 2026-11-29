# Contract & Cargo Design

**Status:** Proposed (Stage 0). Prices are fictional-economy *calibration values* anchored to researched ranges [R7][R9][R12][R14]. See `business-economy.md`.

---

## 1. Cargo catalogue (launch: about 45 cargo types)

Every cargo has: id, localised name, category, density and unit (bags, pallets, tonnes, kL, units), behaviour class (`vehicles-physics.md` §4), compatible bodies, securing requirement, damage profile, value per tonne *(cal)*, seasonality, certification needs, and origins and destinations by industry type.

| Category | Cargo (examples) | Origin industries (launch map) | Destinations | Body | Behaviour |
|---|---|---|---|---|---|
| Agricultural | Soybean, tur (pigeon pea), jowar, wheat bags, cotton bales, onions, grapes, turmeric, chillies | Farm clusters and APMC mandis (Latur, Lasalgaon, Solapur, Akola, Sangli, Kalaburagi) | Processors, dal mills, cold storage, ports, city wholesale markets (Vashi APMC) | Open, container, reefer (grapes) | Bulk/rigid; grapes are perishable |
| Sugar chain | Sugarcane (seasonal, Oct–Mar [R18]), sugar bags, molasses, jaggery | Fields → sugar factories (Solapur, Dharashiv, Kolhapur, Satara) | Factories; sugar to wholesalers and ports; molasses to distilleries | Open high-side, tanker (molasses) | Bulk (cane, short-haul, high volume); liquid |
| Dairy & frozen | Milk, curd, ice cream, frozen poultry, processed foods | Dairy chilling centres, food parks | City DCs, retail | Reefer, insulated tanker | Temperature-controlled, liquid |
| Pharma | Vaccines and medicines (cold), APIs | Hyderabad pharma parks, Ahmedabad | Distributors, airports (off-map), ports | Reefer, container | Fragile + temperature, high value |
| Construction | Cement bags and bulk, aggregates, sand, bricks, steel rebar, tiles | Cement plants (Chandrapur, Kalaburagi, Solapur-Hotgi [R25]), quarries, brick kilns, steel re-rolling mills (Jalna *(verify)*), ceramics (Morbi) | Construction sites, dealers | Open, tipper, bulker, flatbed | Bulk; tiles are fragile |
| Industrial | Steel coils, machinery, auto components, engines, forgings, chemicals in drums (non-hazardous at first) | Steel plants, auto clusters (Chakan, Waluj), foundries (Kolhapur, Belagavi), chemical estates (Ankleshwar, Vapi) | Plants, ports, warehouses | Flatbed, container, open | Secured rigid; coils are high-mass |
| Energy & mining | Coal, fly ash, limestone, (fictional-brand) diesel and petrol *(hazardous, certified, safety-first presentation)* | Coal mines (Chandrapur), power plants, depots | Power plants, cement, fuel stations | Tipper, bulker, tanker | Bulk; liquid hazardous |
| Consumer | FMCG, textiles (Surat, Solapur), household goods, electronics, furniture, e-commerce parcels | Factories, warehouses (Bhiwandi), textile markets | Retail DCs, multi-drop shops | Container, closed body | Fragile (electronics) |
| Containers | 20 ft / 40 ft ISO boxes (various internal cargo and weights) | JNPA, Mundra, Hazira, ICDs, CFS yards [R24] | Factories, ICDs, warehouses | Skeletal trailer, 32 ft MXL | Rigid, sealed (inspection only at weighbridge) |
| Vehicles | Cars (car carrier), tractors, two-wheelers in crates | Auto plants (fictional OEMs), ports | Dealers, ports | Car carrier, open | High CoG (carrier); crosswind |
| Oversized (ODC) | Transformers, boilers, wind blades, reactor vessels, bridge girders | Heavy-engineering plants, ports | Power projects, wind farms (Kutch), refineries | Low-bed, modular hydraulic | ODC route envelope |
| Timber & misc | Timber logs (Kandla import), salt (Kutch), fish (Konkan, reefer) | Ports, salt works, fishing harbours | Mills, processors | Open, reefer | Bulk, perishable |

**Livestock transport is excluded** (sensitivity).

## 2. Contract types

| Type | Distinguishing gameplay | Unlock |
|---|---|---|
| Standard freight | Baseline FTL A→B | Start |
| Short-distance | < 100 econ-km, city and industrial manoeuvring, tight docks | Start |
| Regional | 100–400 econ-km | Start |
| Long-distance | > 400 econ-km, rest planning, fuel stops | L4 |
| Express | Tight deadline, pay ×1.3–1.6, penalty curve steep | Time-Critical node |
| Fragile | Damage sensitivity ×3, road-quality choice matters | Smooth Operator R1 |
| Refrigerated | Reefer fuel, temperature band, spoilage timer | Reefer body |
| Heavy haulage | > 25 t, gradient planning | Heavy Loads |
| Oversized (ODC) | Route envelope, escort, night movement rules | ODC certification |
| Multi-stop | 2–6 drops, ordered or free ordering | Multi-Stop node |
| Recurring | Same customer on a schedule, with a relationship multiplier | Customer relationship ≥ 30 |
| High-value | Insurance requirement, security, theft-risk events at bad parking | Reputation tier 3 |
| Emergency | Triggered by world events (flood relief, medical oxygen *(fictional)*, broken-down colleague's cargo) | Event-driven |
| Industrial contract | Multi-week volume deals (company scale, fleet-assignable) | Business stage 3 |
| Story mission | Scripted objectives on top of the contract framework | Chapter progression |
| Professional challenge | Skill tests (precision dock, ghat climb, fuel-economy run) | Various |

## 3. Contract parameters (data model)

```
Contract {
  id, type, tier, customerId, cargoId, quantity, weightKg,
  pickup: { siteId, window: [t0, t1], loadingMode: 'self'|'crane'|'forklift'|'manual-gang' },
  drops: [{ siteId, window, quantity }],
  requiredConfig: { bodies[], minAxles?, certifications[], reefer?: {minC, maxC} },
  route: { econKm, gameKm, estTimeGameH, tollEstimate, fuelEstimate },
  deadline, payment: { base, bonusRules[], penaltyRules[] },
  risk: { score 0..1, factors[] }, // weather, ghat, theft, fragility, road quality
  customerImpact: { onSuccess, onLate, onDamage, onCancel },
  conditions: { noOverload, sealIntact, tempBand?, maxDamagePct, docking: 'any'|'precision' },
  source: 'board'|'phone'|'agent'|'story'|'event'|'company'
}
```

## 4. Generation (systemic, industry-driven)

1. Each **industry node** keeps stockpiles of outputs and demand for inputs (see `business-economy.md` §3). Production and consumption rates are seasonal, for example cane in Oct–Mar [R18], onion arrivals, monsoon construction slowdown, and festive FMCG peaks.
2. Every game-hour, each region samples **supply–demand pairs** weighted by quantity imbalance, distance (gravity model) and relationship. Off-map demand enters through border transfer yards.
3. A **template** (contract type) is applied if constraints match. The **price** is computed (§5) and the contract is published to boards in range: transport nagars, mandis, factory transport desks, dhaba agents and the phone app.
4. Boards are filtered by the player's tier, reputation, certifications and Logistics attribute (board size).
5. Unaccepted contracts expire. **AI competitors** also take contracts, which keeps the world alive and keeps rates honest.

## 5. Pricing

```
freight   = max( ratePerTonneKm(cargo, region, season) × tonnes × econKm ,
                 truckFloorPerKm(class) × econKm )                      // FTL floor
handling  = loadingFee + unloadingFee            // passed through or included per contract
modifiers = × urgency(1.0–1.6) × risk(1.0–1.4) × relationship(0.9–1.15)
            × fuelIndex(current diesel / reference) × competition(0.85–1.1)
offer     = round_to_₹50( freight × modifiers + handling + tollReimbursement? )
```

- `ratePerTonneKm` is anchored to the national average of **₹3.78 per tonne-km** [R12], with variation by cargo class (bulk lower, reefer, pharma and ODC higher), haul length (long hauls cheaper per km) and terrain.
- `truckFloorPerKm` is anchored to market per-km truck rates [R14] *(C-grade, calibration only)*. Indicative: LCV ₹30–45/km, ICV ₹45–65/km, MCV ₹55–75/km, 10-wheeler ₹65–85/km, MAV ₹80–110/km, ODC ₹150+/km.
- Tolls are either reimbursed (stated on the contract) or the carrier's cost. FASTag versus UPI 1.25× applies [R9].

**Worked example (start of game).** Soybean, 6 t, Latur mandi → Pune processor, about 330 econ-km, ICV.
Per-tonne-km: 6 × 330 × ₹4.2 ≈ ₹8,300. ICV floor: 330 × ₹48 ≈ ₹15,800. The floor applies, so the offer is **≈ ₹16,000**, with relationship and fuel index at 1.0.
Costs:

- Diesel: 330 km ÷ 5.5 km/L *(cal)* × ₹97.83 [R7] ≈ ₹5,870.
- Tolls: ≈ ₹1,300 *(cal)*.
- Food and tea: ≈ ₹350.
- Wear reserve: ≈ ₹2/km ≈ ₹660.

**Net ≈ ₹7,800** before loan EMI. That is a meaningful but modest early-game margin.

## 6. Delivery scoring

- **Timeliness:** early bonus up to +5%, on time 100%, then a late penalty curve (−10% per game-hour, capped at −50%; beyond that the customer may reject).
- **Cargo damage %:** payment × (1 − damage), with a claim deduction above the threshold. Insurance absorbs part of it if insured (`business-economy.md` §5).
- **Conditions:** temperature excursions (minutes out of band), broken seal, overload detected, parking quality at the dock (precision docking clients).
- **Infractions during the job:** speeding fines, signal violations and collisions affect reputation and XP quality.
- The score summary screen shows XP, money (gross → net with every deduction itemised) and relationship deltas.

## 7. Contract lifecycle

`Offered → Accepted → EnRouteToPickup → Loading → InTransit → (Stop k …) → Unloading → Completed | Failed | Cancelled`

- **Loading and unloading** are physical and timed events. The player docks at a marked bay. Loading takes game time based on loading mode and site equipment, with animated forklifts, cranes or manual loading gangs. The cargo's mass and blocks are attached to the truck physics model. Some sites require precision docking; others are open yards.
- **Cancellation** costs a fee and relationship. **Abandonment** (cargo left behind) is treated as a failure.
- **Breakdowns** pause the deadline only if the customer accepts the delay (a relationship and skill check through a phone call).

## 8. Routes, tolls and fuel planning

- The route planner uses the road graph with A* search and costs for time, money, risk and restrictions (weight limits, ODC envelope, closures, avoid-ghat).
- It shows econ-km, game-time estimate, tolls (plaza-by-plaza), fuel need vs. tank range, suggested fuel and rest stops, and weather warnings.
- Navigation follows the route on the in-cab GPS (if equipped) or a paper-map style overlay (old trucks), with signage and landmarks as cues.

## 9. Customer relationships

- Each customer has a persona (trader, factory transport manager, port forwarder), preferences (punctuality vs. care vs. price) and memory of your past jobs.
- Relationship ≥ 30 unlocks recurring contracts. ≥ 60 unlocks exclusive cargo and better rates. ≥ 80 unlocks story beats and key-account status for the company.
- Customers talk. A bad reputation in a region spreads through that region's standing.

## 10. Story mission framework hook

Story missions are contracts with extra **objectives** and **triggers**. Examples: "Reach Tuljapur before the festival road closures", "Follow Kulwant's truck down Kasara ghat", "Deliver cold vaccines through the monsoon flooding". They use the same physics, scoring and economy, so story and sandbox never feel like two different games. See `story-characters.md`.
