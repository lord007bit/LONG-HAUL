# UI/UX Design Plan

**Status:** Proposed (Stage 0). Every control listed here must perform its function. Decorative-only buttons are forbidden (brief §17).

---

## 1. Visual language

- **Theme: "Transport ledger meets highway signage."** Clean dark and light panels inspired by the green, blue and white IRC road-sign palette [R10], warm accent colours (marigold, terracotta), and the subtle texture of hand-painted truck-art borders used *sparingly* (headers and dividers only). The result should feel professional, not cartoonish.
- **Typography:**
  - A highly legible sans for Latin text (UI).
  - **Noto Sans** families for Devanagari, Gujarati, Kannada and Telugu (OFL), with matched x-heights.
  - A tabular figure style for money.
- **Design tokens:** colour, spacing, radius, elevation and motion. Themes are Light (day), Dark (night) and High-Contrast.
- **Money formatting:** `₹12,34,567` grouping; compact `₹4.25 L` and `₹1.30 Cr`, localised (लाख / कोटी, etc.).

## 2. Layout and devices

- Resolutions from 1280×720 to 3840×2160. Aspect ratios from 16:10 to 21:9 (safe zones, ultrawide HUD anchoring). UI scale 75–200%.
- Mouse, keyboard and **full gamepad focus navigation** on every screen. Wheel buttons are mappable to HUD actions.
- **While driving:** HUD-only interactions, a minimal radial quick menu (lights, wipers, cruise, map zoom), and no blocking modals. Phone calls arrive as non-modal toasts. The large menus (company, skills) open only when stationary or on pause.

## 3. Screen inventory and function

| Screen | Key functions (all functional) | Stage built |
|---|---|---|
| **Main menu** | New career (background, name, appearance, difficulty), Continue (latest autosave), Load (slots, autosaves, import `.lhsave`), Settings, Credits (with third-party licences), Quit to desktop (wrapper only) | 1 (foundation), 6 (final) |
| **Settings** | Graphics tiers + individual options, display, audio buses, controls (rebinding, devices, calibration), gameplay assists, language, accessibility | 1 → 6 |
| **HUD (driving)** | Speed, RPM, gear, fuel, AdBlue (BS-VI), air pressure, warning lamps, indicators, cruise/limiter, navigation strip (next turn, distance), mini-map, contract summary (ETA vs. deadline), fatigue, time and weather, toll/FASTag balance on approach, skill-unlocked aids (brake temperature, trailer path, reverse guide) | 1 → 4 |
| **Cockpit** | Real 3D gauges and switches (clickable in cockpit view with the mouse; mapped keys) | 3 |
| **World map** | Pan and zoom (whole map → street level); layers for roads by class, cities and towns, freight sites, fuel, dhabas, workshops, dealerships, depots, tolls, discovered vs. undiscovered, weather and closures; search; set waypoints; route planner (modes: fastest, cheapest, avoid tolls, avoid ghats; shows econ-km, time, tolls, fuel, rest stops) | 2 (basic) → 4 → 6 |
| **Job board / contracts** | List and map views; filters (cargo, distance, pay, body type, deadline); **compare** up to 3 contracts side by side (estimated profit = pay − fuel − tolls − wear − time cost); details (cargo, weight, requirements, risk factors, customer relationship); negotiation (skill-gated); accept, decline, cancel | 4 |
| **Delivery result** | Gross → net breakdown (each deduction itemised), XP breakdown, reputation and relationship deltas, mastery XP | 4 |
| **Player profile** | Level and XP bar, attributes (allocate points with preview of effects), certifications, specialisations, reputation tracks, statistics, achievements | 4 |
| **Skill trees** | Five interactive trees: node states (locked, available, owned), rank pips, requirements, **effect preview** with exact numbers and the surface where it appears; respec (costly, story-gated) | 4 |
| **Vehicle management (garage)** | Specs (power, torque curve chart, ratios, GVW, payload, tank), condition per component (with history), damage view on the 3D model, maintenance schedule, upgrades (preview stat deltas and costs), customisation (paint, truck-art decal editor, accessories) **rendered on the actual 3D truck**, mastery track | 3 |
| **Dealership** | Inventory (new and used, regional), 3D inspection (walk-around, cab view), compare specs, finance calculator (down payment, tenure, EMI), purchase, trade-in, sell | 3 |
| **Workshop** | Inspection report, itemised quotes, repair or replace per component, full service, DIY options (skill-gated), body builder (change body type) | 3 |
| **Fuel station / dhaba / rest** | Fill (litres or ₹), AdBlue, FASTag recharge; dhaba menu (regional), rest duration picker with a fatigue projection, talk to NPCs (rumours and jobs) | 3 / 6 |
| **Phone / messenger** | Calls (story, clients), messages, job app (remote board), bank app (balance, loans, EMIs), map shortcut | 4 → 6 |
| **Company dashboard** | Cash, P&L (7/30 days), cash-flow forecast, alerts, live map of fleet trips, KPIs | 5 |
| **Fleet** | Trucks list (status, location, condition, assigned driver, earnings), assign or unassign, schedule maintenance, sell | 5 |
| **Drivers / HR** | Recruitment (candidates, interviews, offers), employee profiles (traits, skills, history, morale), training, assignments, salaries, policies (hours), discipline and dismissal | 5 |
| **Dispatch** | Contract → truck + driver assignment with validation and profit estimate; automation rules editor | 5 |
| **Depots** | Map of plots; purchase or lease; module builder (capacity, workshop, fuel, rest house, warehouse, loading equipment, dispatch); depot P&L; assigned assets | 5 |
| **Finance** | Ledger browser (filterable), reports (P&L by truck, driver, customer and depot; balance sheet), loans (apply, repay early), insurance policies | 5 |
| **Story journal** | Active and completed missions, characters (relationship, bio), choices log | 4 → 6 |
| **Photo mode** | Free camera, time-of-day, filters (dev → shipped in 6) | 6 |

## 4. UX rules

1. **Consequence previews everywhere:** show exactly what will change before confirming (cost, stat delta, profit estimate).
2. **Two depths:** a summary first, details on demand (drill-down).
3. **Everything explainable:** every number has a tooltip with its formula components (e.g. a contract offer's breakdown).
4. **Undo where cheap:** e.g. revert skill-point allocation before confirming, revert customisation before purchase.
5. **Error-proofing:** validation for incompatible truck, body and certification combinations *before* accepting jobs.
6. **Driving safety:** no heavy UI while the vehicle is moving more than 5 km/h except the HUD and quick menu.
7. **Localisation-ready:** no text baked into images. ICU plural and gender rules. Text expansion of 40% is allowed in layouts.

## 5. UI technology

Preact + signals overlay (DOM) above the WebGPU canvas, a component library with tokens, a virtualised list for large tables (ledger and fleet), and an SVG-based skill-tree renderer and map overlays. Map tiles are rendered from the world data, so the map *is* the real network.

## 6. UI testing

- Unit tests for formatters (lakh and crore, dates, plurals).
- Interaction tests in headless Chromium: navigate every screen via keyboard and gamepad simulation, and assert that each button changes state as advertised (a "no dead buttons" test that crawls focusable controls and verifies a handler exists and produces an observable effect).
- Screenshot regression at 3 resolutions × 3 languages.
