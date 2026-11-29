# Indian Authenticity & Visual Reference Document

**Status:** Proposed (Stage 0). Living document. Every authenticity decision should trace either to a research entry (`research/research-log.md`) or to a reviewed visual reference.

---

## 1. Principle

India is not a skin. Each system must answer the question **"How does this work on an Indian highway?"** before **"How do trucking games usually do it?"**

| Generic trucking-sim assumption | LONG HAUL answer |
|---|---|
| Long-nose or European cab-over tractors | Indian semi-forward cowl cabs ("LPT"-style day cabs) and Indian tilt cabs; 6-, 10-, 12-, 14-, 16- and 18-wheelers named by tyre count, as Indian truckers do |
| Right-hand traffic, LHD trucks | **Left-hand traffic, right-hand-drive**. The overtaking side is right. The mirror and cockpit layout is mirrored accordingly. |
| Homogeneous lane traffic | Heterogeneous traffic. Two-wheelers are 74% of registered vehicles [R23]. Auto-rickshaws, tractors, buses and cycles appear. Sub-lane behaviour is rule-based, not chaotic. |
| Truck stops and diners | Dhabas, tea stalls, Vishram Ghar rest stops (inspired by Apna Ghar [R21]), puncture shops, transport nagars [R20] |
| Freight brokers on a load board | Transport nagar booking agents, mandi traders, factory transport desks, digital freight apps, word of mouth |
| Uniform fleets | Over 75% of the market is owners with fewer than 5 trucks [R13]. The player's journey starts in exactly this world. |
| Fixed driving-hours laws enforced electronically | Legal limits exist (MTW Act: 8 h/day, 48 h/week, 30 min rest after 5 h [R17]) but enforcement is weak. Fatigue is modelled as a *safety* system. Company policy on driver hours is a meaningful business choice. |

## 2. Commercial vehicles

### 2.1 Categories and naming

The roster is organised by MoRTH categories [R2] and spoken trade names:

| Trade name (in-game) | Category / GVW | Typical bodies |
|---|---|---|
| "Chhota truck" / mini truck | N1, ≤ 3.5 t | Open deck, closed box |
| LCV ("407-type" class) | N2A, 3.5–7.5 t | Half-body, container, reefer |
| ICV ("1109-type" class, 6-tyre) | N2B, 7.5–12 t | High-side open deck, 19–22 ft container |
| MCV 2-axle (6-tyre, 16–19 t) | N3A, 12–18.5 t [R1] | High-side "Punjab-style" open body, tipper, tanker |
| 10-wheeler (3-axle, 6×2/6×4) | N3B, 18.5–28.5 t [R1] | Open body, 32 ft container, tipper, bulker |
| 12/14/16-wheeler multi-axle rigid | N3C, 28–49 t [R1] | Open body, MXL container, tanker |
| Tractor-trailer (18–22 wheels) | N3D, up to 55 t GCW [R1] | Flatbed, skeletal (container), low-bed, car carrier, bulker |
| Specialist | Modular hydraulic trailers (exempt from caps [R1]) | Over-dimensional cargo (ODC) |

### 2.2 Design language for fictional manufacturers

We do **not** use real OEM names, logos or exact shapes (brief §5.1). Each fictional OEM gets an original design language that is *read* as Indian:

| Fictional OEM | Based in (fictional HQ) | Character |
|---|---|---|
| **Sahyadri Motors** | Pune | Heritage manufacturer. Semi-forward cowl cab with rounded nose, bonnet hump inside the cab, upright windscreen, exposed steel bumpers. The **starting truck** comes from here. |
| **Kaveri Commercial Vehicles** | Hosur | Rugged, value-focused. Boxy cab-over and tilt cabs, strong in tippers and haulage. |
| **Narmada Trucks** | Pithampur | Modern ICV and LCV specialist. Wide windscreens, efficient engines. |
| **Vajra Heavy** | Chennai | Premium multinational-style tilt cabs with sleeper, AMT and air suspension. The late-game aspiration. |
| **Ganga Motors** | Lucknow | Small CV and pickup maker (traffic and early side-jobs). |

**Cab realism checklist:** RHD layout; post-Oct-2025 models have AC cabins [R3] while older used trucks do not (a gameplay difference in summer heat); sleeper berth behind seats on long-haul models; gear lever placement left of the driver; prominent air-brake gauges; analogue instrument clusters on older models; and decorations the player can add (dashboard deity frames *optional and player-controlled*, tassels, curtains, seat covers, LED strips).

### 2.3 Bodies and truck art

- Body-building is a separate trade from chassis manufacture. Namakkal and Tiruchengode (Tamil Nadu) are the country's best-known lorry body-building cluster [R11]. **In-game, cabs and bodies are separate configurable parts**, mirroring how Indian trucks are actually bought (chassis-cab first, body built afterwards).
- **Regional body styles:**
  - Tall high-side open bodies with ornamented headboards: the "Punjab/North" style.
  - Tamil Nadu-built bodies.
  - Plain fleet-owner container bodies (Gujarat/Maharashtra logistics firms).
- **Truck art** is an original procedural decal system. Layers include headboard motifs, side panels, mud flaps, rear slogans ("Horn OK Please", "Use Dipper at Night", "Buri Nazar Wale…" style rhymes written fresh for the game, never copied from photos), painted borders, and number-plate frames. The style families are original designs inspired by documented traditions: northern, Rajasthani/Gujarati, Maharashtrian and southern. Maharashtra's attempt to ban "Horn OK Please" in 2015 failed [R22], and the slogan remains culturally central.
- Default trucks are tasteful. Exuberant decoration is a **player choice**, not a stereotype applied to every vehicle.

## 3. Roads, signage, conventions

- **Signage follows IRC:67** [R10]:
  - Expressway direction signs are blue/white; NH, SH and MDR are green/white; village roads are white/black; urban roads are blue/white.
  - Shapes: circular = mandatory, triangular = warning, rectangular = informatory.
  - We use a licensed or open font *similar in function* to Transport Medium. Noto Sans scripts (OFL) are used for Indic text.
- **Multilingual signs:** English + Hindi + the state language on NH direction signs, in a state-appropriate order *(verify per state with photo references in Stage 2, research log §7.2)*. Shop signs are mostly in the regional language and script.
- **Markings:** white centre and edge lines, yellow lines for no-overtaking, zebra crossings, rumble strips before tolls and speed-breakers, painted kerbs in black and yellow.
- **Common realities modelled as systems (not chaos):** unmarked speed-breakers in villages, wrong-side two-wheelers near towns (rare and telegraphed), cattle on rural roads, tractors with trolleys at night (poor lighting), overloaded vehicles, high-beam glare, hazard-light conventions at ghats, and dense truck platoons on ghat climbs.
- **Speed limits for goods vehicles:** 80 km/h on expressways and 4-lane divided NH; 60 km/h elsewhere and in municipal limits [R16] *(verify gazette)*. Overspeeding risk includes enforcement cameras on expressways *(verify current deployment before naming specific roads)*.
- **Tolling:** FASTag plazas with an RFID lane reader, a balance on the player's FASTag wallet, a 1.25× UPI rate if there is no valid tag [R9], and annual 1 April revisions [R9].

## 4. Traffic composition targets (by context)

These are design targets for *on-road presence*, which differs from registration shares.

| Context | Two-wheelers | Cars/SUVs | Autos | Buses | Trucks/LCVs | Tractors/agri | Cycles/pedestrians/animals |
|---|---|---|---|---|---|---|---|
| Expressway | 0% (not permitted on many) | 45% | 0% | 10% | 45% | 0% | 0% |
| NH 4-lane rural | 20% | 30% | 3% | 7% | 35% | 3% | 2% |
| Town crossing / market | 45% | 20% | 15% | 5% | 8% | 2% | 5% |
| State highway, rural *(added in Stage 2; confirmed by the user 2026-11-29)* | 30% | 18% | 5% | 8% (ST bus) | 17% | 14% | 8% |
| Village road | 40% | 10% | 5% | 3% (ST bus) | 5% | 20% | 17% |
| Port / industrial | 10% | 10% | 2% | 3% | 75% | 0% | 0% |

These targets are tuned during playtests; the method is documented in `technical/performance-strategy.md` §4.

## 5. Roadside culture

### 5.1 Dhabas

Dhabas are hubs of gameplay, not decorations. Functions:

- **Eat:** regional menus. Examples: Marathwada misal, pithla-bhakri and thali; Kolhapuri thali; Gujarati kathiyawadi thali; Vidarbha saoji; North Karnataka jolada rotti; Telangana meals; plus ubiquitous chai and Punjabi-style dal makhani and roti. Eating reduces hunger and fatigue modifiers and costs a small amount.
- **Rest:** sleep on a charpai or in the cab. A fatigue reset takes game time.
- **Talk:** drivers share rumours (road closures, fuel prices, high-paying loads). Recurring characters appear here.
- **Park:** some parking spots are safer than others. There is a small risk of fuel or diesel theft from badly lit spots. This is presented realistically and not overused.
- **Visual identity:** a charpai row, tandoor, steel thali stacks, tube lights and fairy lights, a hand-painted signboard, a water tank, trucks lined up, ambient TV or radio playing *original* music.

### 5.2 Other locations

- **Vishram Ghar** rest stops: modelled on Apna Ghar facilities with dorm beds, bathing, a kitchen and secure parking [R21].
- **Tea stalls:** micro-stops for quick fatigue relief and gossip.
- **Puncture shops:** tyre repair and quick fixes, cheaper than a workshop but limited.
- **Workshops** (mistri garages in transport nagars).
- **Tyre dealerships, truck accessory shops** (horns, lights, decorations, seat covers), **body builders**, **lodges**.
- **Transport nagars:** booking agents, brokers, transport company offices, loading yards, repair lanes [R20].
- **Weighbridges and enforcement points:** load compliance checks (2018 axle-load norms [R1]).
- **Fuel stations:** fictional brands. Fuel prices vary by state taxes (Mumbai ₹97.83 vs Delhi ₹95.20 in Nov 2026 [R7] shows that inter-state differences exist).

## 6. People, languages, localisation

### 6.1 Localisation strategy (revised 2026-11-29 per the user's localization directive)

The full architecture is in `technical/localization-architecture.md`.

| Layer | During core development (Stages 1–6) | Localization Stage (between 6 and 7; trigger `INITIATE LOCALIZATION STAGE`) | Post-launch |
|---|---|---|---|
| UI text | **English source only**, in `MasterText.csv` via String IDs | **Hindi** added and audited | Marathi, Gujarati, Kannada, Telugu, then Tamil, Bengali, Punjabi, Malayalam (one CSV column each) |
| Story dialogue (subtitled) | English | English + Hindi | As above |
| NPC voice barks / ambient speech | English subtitle keys, with `_language_context` recording the regional language spoken. Production depends on D-8 and D-13 | Hindi subtitles added | More voiced content |
| World signage (diegetic) | **Open decision D-13**: regional scripts as world art in a separate diegetic text table (recommended), or English + Hindi only | — | — |
| Number formatting | Indian grouping (12,34,567), ₹, lakh and crore in every language (suffix words are String IDs) | Hindi suffix words supplied at Stage L; numeral style decided at this stage | — |

- **Hindi is not universal.** A Hubballi warehouse supervisor greets you in Kannada, a Surat textile trader in Gujarati, and a Hyderabad dispatcher may switch between Telugu, Dakhini and English. Code-switching is natural and portrayed as such.
- **Voice production:** an open decision (D-8). Options are human voice actors (best quality, needs budget) or AI TTS voices in Indian languages with explicit user approval and licence review. Scripts are written by the narrative team and reviewed for idiom by native speakers whenever possible.
- **Character names** follow regional naming conventions (surnames such as Jadhav, Deshmukh, Patil, Shaikh, Gill, Mehta, Reddy, Gowda, Kulkarni and Kamble, used respectfully, with no caste or communal jokes).

### 6.2 Clothing and appearance

Region- and occupation-appropriate clothing: drivers in shirt-trousers, kurta-pyjama or lungi, plus vests and caps; loaders with head towels; traders in kurta or shirts; corporate clients in office wear; women in sarees, salwar-kameez, nauvari for older women in rural Maharashtra (where appropriate), and modern office wear in cities. There is a **diversity of skin tones** reflecting India's actual range.

## 7. Audio authenticity (summary; see the GDD audio section)

- Engine character: older naturally-aspirated Indian truck diesels (low, gravelly, unhurried) versus modern BS-VI turbo diesels. These are synthesised or licensed, never ripped.
- **Air-horn culture:** multi-tone horns are an accessory (some musical horns are restricted in practice *(verify)*). Horn use is contextual: ghat curves, overtaking, villages.
- Ambience: mandi auction calls, temple bells at a distance, azaan at a distance where geographically appropriate (at respectful volume and never interrupted by gameplay sounds), market hawkers, pressure-cooker whistles in villages, railway crossing bells, monsoon frogs and insects, coastal crows and gulls, Kutch wind.
- Music: **original compositions** and properly licensed tracks only: regional instrumentation (dhol, tasha, sitar, harmonium, nadaswaram, folk percussion), radio-style in-cab stations with fictional RJs. **No film music, and no unlicensed commercial songs.**

## 8. Cultural sensitivity rules

1. **Religion:** temples, mosques, dargahs, churches and gurudwaras appear as respectful parts of the townscape. There is never collision damage spectacle, vandalism, or a quest that mocks belief. Pilgrimage seasons (e.g. Pandharpur Wari) affect traffic *with dignity*. Deity decorations in cabs are optional player choices.
2. **Caste and community:** no jokes, no stereotyped occupations by community, no slurs. Characters are individuals first.
3. **Corruption and enforcement:** realities such as overloading fines and document checks are systemic gameplay. Bribery is **not** a player mechanic, and officials are not uniformly caricatured.
4. **Poverty and rural life:** portrayed with dignity. No "poverty tourism" visuals.
5. **Real companies and brands:** none are used without permission. All OEMs, fuel brands, logistics firms and industrial clients are fictional. Real cities, highways and natural landmarks are used as geography.
6. **Accidents:** road danger is real and treated seriously. There is no gore, and consequences are economic, reputational and emotional.
7. **Review process:** every region's content gets a **cultural review pass** before its stage acceptance. Ideally this is done by people from that region (open decision D-9: the user or community reviewers).

## 9. Visual reference library plan

| Category | Needed references | Source plan |
|---|---|---|
| Trucks | Indian cab types, bodies, interiors, decorations, chassis details | Wikimedia Commons (CC-licensed), user photos, public OEM brochures for *proportions only* (never copied designs) |
| Roads | Each road class per region, ghats, tolls, signage, markings, medians | Wikimedia Commons, user photos, Mapillary (CC-BY-SA, if accessible) |
| Roadside | Dhabas, tea stalls, puncture shops, transport nagars, fuel stations | Same as above |
| Architecture | Vernacular and contemporary per region [R26] | Same as above + architectural literature |
| Industry | Ports, MIDC/GIDC sheds, sugar factories, cement plants, mandis, coal sidings | Same as above |
| People and clothing | Regional clothing by occupation | Same + reviewed by regional reviewers |

**Constraint:** reference image hosts are not reachable from the sandbox (research log §7.7). The library will be assembled with the user's help as `docs/reference/` (low-resolution thumbnails + source links + licences only) from Stage 2. Reference images are **for study only**. Game assets are never traced from photos without a licence.
