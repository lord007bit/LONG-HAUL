# LONG HAUL — Trucking Empire · Game Design Document

**Status:** Proposed (Stage 0). This is the top-level design. The detail lives in the linked documents.

| Topic | Document |
|---|---|
| World and geography | `world-geography.md` |
| Indian authenticity | `indian-authenticity-reference.md` |
| Vehicles and physics | `vehicles-physics.md` |
| RPG progression | `rpg-progression.md` |
| Contracts and cargo | `contracts-cargo.md` |
| Business and economy | `business-economy.md` |
| Story and characters | `story-characters.md` |
| UI/UX | `ui-ux-plan.md` |
| Technical (Godot 4.7.2) | `../technical/architecture.md`, `../technical/localization-architecture.md`, `../technical/godot-api-reference-strategy.md`, `../technical/performance-strategy.md` |

---

## 1. Vision

> **Start with one truck. Build your skills. Discover India. Earn your reputation. Build your fleet. Establish your business. Become a trucking legend.**

LONG HAUL is a realistic 3D Indian trucking RPG and logistics-business simulation. The player begins as an owner-driver in Marathwada with a tired used truck and a family loan. They grow into the founder of a logistics company spanning western India and the Deccan, without ever stopping being a driver.

## 2. Pillars

1. **Bharat on the road.** India shapes every system: vehicles, roads, traffic, economy, culture, language, story.
2. **Weight you can feel.** A heavy-vehicle simulation where load, road and weather change every drive.
3. **A career with a face.** RPG progression, relationships and story give each delivery meaning.
4. **An empire built from real routes.** The business simulation runs on the same roads, physics-calibrated trips and ledger as the player's own driving. Nothing is faked.
5. **Both careers matter.** Personal driving stays rewarding at every stage of the company.

## 3. Target audience and platform

- **Audience:** simulation and trucking fans, management-game players, and Indian players who want to see their roads, languages and culture represented with care. Age 13+.
- **Platform:** a native desktop game built with **Godot Engine 4.7.2** (Forward+; Windows, Linux and macOS exports; final export targets are D-2). Keyboard and mouse, gamepad, steering wheel. Mobile and web are **out of scope** for v1.0.
- **Business model:** a premium single-player game with no microtransactions in the core design (open decision D-12).

## 4. Core loops

### 4.1 Moment-to-moment (seconds)

Drive: manage throttle, gears, brakes, steering, mirrors and indicators. Read the road (potholes, traffic, gradients, weather) and keep the cargo safe.

### 4.2 Job loop (5–60 minutes)

Choose a contract (board, phone, agent, story) → plan the route (tolls, fuel, rest, risk) → drive to pickup → dock and load → haul (fuel, tolls, rest at dhabas, events) → deliver and dock → get scored (money, XP, reputation, relationship) → service the truck → choose the next contract.

### 4.3 Session loop (1–3 hours)

A few jobs + exploration discoveries + one story mission + an upgrade or skill unlock + (later) fleet decisions on the company dashboard while parked at a dhaba or depot.

### 4.4 Long-term loop (dozens of hours)

Level and reputation unlock better contracts and certifications → more money buys better trucks and upgrades → hire drivers and expand the fleet → depots and regional expansion → story chapters → empire challenges. Throughout, **personal driving earns premium jobs, story progress, discoveries and company reputation**.

## 5. Player journey (target pacing)

| Hours | Chapter | Business stage | What's new |
|---|---|---|---|
| 0–1 | Ch1 | Independent | Controls, first delivery, mandi, dhaba, first money |
| 1–5 | Ch1 | Independent → registered | Maintenance, sugar season, first moral choice, first EMI |
| 5–15 | Ch2 | Owner-operator | Ghats, long hauls, monsoon, first upgrades, new regions, MalGaadi |
| 15–30 | Ch3 | Owner-operator | Certifications, containers, cold chain, reputation, restoration |
| 30–45 | Ch4 | Small business → fleet | Second truck, first employees, hours policy, industrial contracts |
| 45–70 | Ch5 | Regional company → multi-depot | Depots, relays, key accounts, rivalry, emergencies |
| 70+ | Ch6 | Enterprise | Tenders, ODC projects, crises, endings, post-game |

## 6. Dynamic world systems

### 6.1 Time

- **1 real minute = 20 game minutes** (configurable 10–30×). One game day ≈ 72 real minutes.
- Sunrise and sunset follow latitude and day of year (15°–24°N), so dawns in Kutch are later than in Hubballi.
- **Night driving** brings reduced visibility, high-beam glare from oncoming traffic, unlit tractors and cycles, and dhaba lights as beacons. Fatigue rises faster after midnight.
- **Calendar:** seasonal compression. The default is one in-game month = 6 game days, so a full monsoon is about 3 real play-days of sessions. All economic accrual stays per game-day (`business-economy.md` §2).

### 6.2 Weather and climate

- Regional climate tables give monthly normals of rain probability and intensity, temperature, fog and dust.
- A weather state machine per region: clear, haze, hot, dust, light rain, heavy rain, thunderstorm, fog, cyclone-warning (Gujarat and Konkan coast).
- **Monsoon (June–Sept):** Konkan and the ghats get very heavy rain; the Deccan gets moderate rain in the rain shadow (≈760 mm/yr at Dharashiv [R6]).
- **Winter (Nov–Feb):** cool nights and morning fog and haze, especially in plains and river valleys.
- **Summer (Mar–May):** heat waves in Vidarbha, Marathwada and Kutch, plus dust storms in Kutch.
- **Snow:** there are no high-altitude regions on the launch map, so snow is deferred to future northern expansions. This is stated honestly rather than faked.
- **Gameplay effects (systemic):**
  - Road friction field (wet μ, standing water, aquaplaning).
  - Visibility (render and AI perception).
  - Engine cooling load (heat).
  - Cabin heat (fatigue in non-AC trucks).
  - Reefer unit load.
  - Cargo moisture risk for uncovered sensitive cargo (cotton, cement).
  - Flooding flags on low segments (closures and fordable depth).
  - Landslide probability on ghat segments [R19].
  - AI driver behaviour (slower, larger gaps).

### 6.3 Environmental conditions

- **Road quality** per segment (potholes, roughness). It degrades with monsoon and heavy traffic, and is repaired by scheduled works.
- **Construction zones and diversions** are overlays on the road graph with lane closures, flagmen, temporary surfaces and speed limits.
- **Road closures:** landslides, floods, accidents, protests (e.g. farmer agitations blocking a highway [R18], depicted neutrally) and festival processions.
- **Traffic congestion:** time-of-day profiles per road class, festival and pilgrimage peaks (Pandharpur Wari), port queues.
- **Seasonal agriculture:** cane season tractor-trolley traffic (Oct–Mar [R18]), harvest arrivals at mandis, and threshing on village roads.
- **Regional freight demand:** industry stockpiles and seasonality drive the contract board (`contracts-cargo.md` §4).

### 6.4 World events (all backed by systems)

| Event | System effect |
|---|---|
| Roadside accident | Lane blockage on the graph, traffic queue, police presence; optional "help" interaction (XP, reputation) |
| Mechanical breakdown (yours) | Component failure from the hazard model; repair or limp or tow choices |
| Stranded driver | Interaction: give a lift to a mechanic, lend tools, or take over their cargo (an emergency contract) |
| Checkpoint / weighbridge | Load and document check; overload fines [R1]; time cost |
| Temporary diversion | Graph edge closure; reroute; possibly a narrow village bypass (difficulty spike) |
| Emergency freight | Spawned contract with high pay and tight deadlines (flood relief, hospital supplies, a factory line-stop) |
| Fuel price change | Regional fuel index shift; contract fuel adjustments; depot bulk-fuel value |
| Special industrial demand | Input shortage at an industry → premium rates for a period |
| Local events | Festivals, markets (*haat* days), elections (rallies), cricket-match crowds near stadiums; traffic and closure effects at specific times and places |

## 7. Settings, accessibility and assists

- **Difficulty presets** (Relaxed / Professional / Hardcore) map to individual toggles:
  - Transmission: automatic / sequential manual / manual with clutch.
  - ABS on older trucks (assist), steering assist, braking-distance HUD.
  - Damage and fatigue severity; economy strictness (fines, claims).
  - Time compression; traffic density.
- **Accessibility:**
  - Full remapping and hold/toggle options.
  - Subtitles in every available UI language (English during development; English and Hindi after the Localization Stage) with speaker labels.
  - Colour-blind-safe UI palettes (route lines are also differentiated by pattern).
  - UI scale 75–200%; reduce motion (camera shake, cab sway); text-to-speech for menus (`DisplayServer.tts_speak`, where the OS provides voices); one-handed control presets.
  - Pause anywhere outside loading screens.

## 8. Visual direction

- **Target:** grounded realism with warm, sun-baked Indian light. The goal is "documentary-real", not hyper-saturated postcard.
- Strengths to lean on: time-of-day lighting, monsoon atmosphere, wet roads at night with neon and dhaba lights, dust and haze, dense roadside life, and materials (painted steel, rust, chrome, tarpaulin, laterite, basalt, whitewash).
- Each region has its own colour script: Konkan green and grey; Desh gold and brown; Marathwada ochre and black soil; Vidarbha teak-brown and coal-black; Kutch white salt and haze; southern Deccan pink granite and red soil.
- Trucks are hero assets. Exterior LOD0 targets about 80–150k triangles for the player truck, with a full RHD interior. Decal-based truck art and wear.
- Avoid generic AI-looking assets, plastic materials, over-bloom and visual noise.

## 9. Audio direction

- **Vehicle:** engine (synthesised or recorded layers by RPM, load and throttle), turbo, exhaust brake, gear engagement, air system (compressor, purge, brake release hiss), horns (electric and air, multi-tone accessories), tyre and road surface layers (concrete joints, asphalt, gravel, wet hiss, speed-breakers), suspension creaks, cabin rattles on older trucks, wipers, rain on the roof and windscreen, interior vs. exterior filtering, damage sounds.
- **World:** traffic beds per context, 3D horns, auto-rickshaw two-strokes and CNG hum, buses, motorbikes, market hawkers, mandi auctions, temple bells and distant azaan at respectful levels, railway crossings and trains, industrial machinery, port cranes, birds and insects by region and season, monsoon frogs, Kutch wind, coastal surf.
- **Music:** an original score and an in-cab radio with fictional stations in regional languages. Licensed or original tracks only. **No film or commercial songs** without a licence.

## 10. Out of scope for v1.0 (explicit)

Multiplayer; mobile; real brands; snow and high-altitude regions; on-foot open-world exploration beyond hero locations (the player walks inside depots, dhabas, workshops and dealerships); livestock cargo; bribery mechanics.
