# World & Geography Design Document

**Status:** Proposed (Stage 0). Real place names are used as geographic references. Exact corridor alignments and NH numbers marked *(verify)* must be confirmed in Stage 2 before they appear in-game (research log §7).

---

## 1. Launch map: "Paschim–Dakshin Corridor" (Western India & the Deccan)

### 1.1 Why this footprint

The brief asks for at least five distinctive, connected regions that support genuinely long-distance freight. Western India and the Deccan are a strong fit:

- **Freight logic.** It contains India's two largest container gateways, JNPA and Mundra [R24]. It also has major auto, pharma, chemical, textile and engineering clusters, the Maharashtra sugar belt [R18], cement belts [R25], coal, cotton, onions, pulses and grapes. Real freight flows exist in every direction: port↔hinterland, farm→mandi→city, mine→plant→construction.
- **Visual and cultural diversity within one connected landmass.** It spans the Konkan coast and Western Ghats escarpment, the black-soil Deccan plateau, the Vidarbha teak forests and coal country, Gujarat's industrial plains and the salt desert of Kutch, and the granite-boulder country of the southern Deccan. The main languages are Marathi, Gujarati, Kannada, Telugu, Hindi, Konkani/Malvani, Kutchi and Dakhini.
- **Road diversity.** India's longest operational expressway (Samruddhi Mahamarg, 701 km [R4][R5]), the Mumbai–Pune Expressway, 6-lane NH48, 4-lane NH52/NH65, two-lane state highways, village roads, mining haul roads, and some of the country's best-known ghat sections. The ghats also bring real monsoon hazards [R19].
- **A personal anchor.** The career starts in **Dharashiv (Marathwada)**, on the junction of NH52, NH65 (nearby), NH361 and NH652 [R6]. It is a modest, drought-prone agricultural district: an authentic "first mile" for an owner-driver, and close to real freight hubs (Solapur, Latur, Pune, Hyderabad).

### 1.2 Regions (launch)

| # | Region | Approximate real extent | Identity | Main languages |
|---|---|---|---|---|
| 1 | **Konkan & Mumbai Metropolitan Region** | Mumbai/Navi Mumbai/Thane/Raigad south along the coast to Ratnagiri; Ghats escarpment as eastern edge | Ports, warehouses, dense megacity, monsoon-soaked coast, laterite, coconut and mango, dramatic ghats | Marathi, Hindi, Konkani/Malvani (coast), Gujarati and others in Mumbai |
| 2 | **Desh — Western Deccan** | Pune, Satara, Karad, Kolhapur, Sangli/Miraj | Auto and engineering clusters, sugar factories, grapes, rain-shadow plateau, wadas, modern RCC towns | Marathi |
| 3 | **Marathwada & Solapur** *(start region)* | Dharashiv, Tuljapur, Solapur, Latur, Beed, Pandharpur, Chh. Sambhajinagar, Jalna | Semi-arid black-soil plateau, soybean/tur/jowar/sugarcane/cotton, textiles (Solapur), pilgrimage towns, drought, small transporters | Marathi (Marathwadi), Dakhini/Urdu, Kannada and Telugu communities around Solapur *(verify)* |
| 4 | **Vidarbha & Central** | Nagpur, Wardha, Amravati, Akola, Chandrapur, Butibori | Logistics hub at India's geographic centre, cotton, oranges, coal mines, cement, thermal power, teak forest, extreme summer heat | Marathi (Varhadi), Hindi |
| 5 | **Gujarat Industrial Corridor & Kutch** | Vapi, Surat/Hazira, Bharuch/Ankleshwar/Dahej, Vadodara, Ahmedabad, Morbi, Gandhidham/Kandla, Mundra | Chemicals, textiles, diamonds, ceramics, ports, salt pans, arid Kutch, pol houses and bhungas [R26] | Gujarati, Kutchi, Hindi |
| 6 | **Southern Deccan — North Karnataka & Telangana** | Vijayapura, Kalaburagi, Belagavi, Hubballi-Dharwad, Zaheerabad, Hyderabad | Granite boulders, red soil, Deccani sultanate monuments, cement belt (Sedam/Wadi), pulses, pharma (Hyderabad) | Kannada, Telugu, Dakhini/Urdu, Marathi (border) |

**Edge of the map: state-border transfer yards.** The map ends at real routes leading out of the region, for example NH52 north toward Indore, NH48 north toward Rajasthan, NH44 south toward Bengaluru, and NH53 east toward Raipur. These exits are not invisible walls. Each one is a **border transfer yard** (a transshipment terminal plus RTO enforcement point *(verify current practice)*). Contracts can originate from or terminate at "off-map" destinations through these yards. This gives the economy national reach without pretending the rest of India is modelled. The yards also serve as the attachment points for future expansions (§8).

## 2. Scale, footprint and distances

### 2.1 Scale model

| Element | Scale | Rationale |
|---|---|---|
| Global layout (city positions) | **1 : 20** in a local equirectangular projection centred at 19°N 75°E | Keeps true relative geography: north stays north, and neighbours are real neighbours. This is comparable to established trucking sims (about 1:19–1:20). |
| Rural highway segments | ≈1 : 18 – 1 : 22 (stored per segment as `econScale`) | Real curvature compressed, keeping key bends, bypasses and town crossings. |
| **Ghat sections** | ≈1 : 6 – 1 : 10 | A ghat is the *experience*. Switchbacks are preserved so the climb takes several minutes and loaded trucks crawl. Elevation is compressed about 1 : 3 – 1 : 4 to keep grades plausible (6–9%), not real metre-for-metre heights. |
| City cores | ≈1 : 4 – 1 : 6 footprint, with the surrounding countryside compressed more (1 : 25 – 1 : 30) to absorb it | Cities must feel like cities: industrial estates, transport nagars, markets, a ring road and an inner road. |
| Time | **1 real minute = 20 game minutes** (default; options 10×/15×/20×/30×) | Matches the distance scale, so game-time journey durations feel real. Mumbai→Nagpur takes about 13–15 game-hours. |

**Economic distance.** Every segment stores `realKm`. Fuel, wear, tolls, freight pay, driver hours and statistics all use *economic distance*, not the metres physically driven. This lets the economy use realistic rupee values ([R7][R9][R12]) on a compressed world. The rule appears in the UI as "Route: 312 km", which is the real-equivalent distance.

### 2.2 Footprint

- Bounding box at 1 : 20: about **52 km (E–W) × 47 km (N–S)**, covering roughly 68.8°E–79.6°E and 15.2°N–23.6°N. That is about 2,450 km², of which about **1,900 km² is land**. The rest is the Arabian Sea, the Gulf of Kutch and the Rann.
- **Every land tile has real geometry**: terrain, fields, vegetation, hamlets and minor roads. Detail density is tiered (§6), but nothing is a backdrop image.
- The tile grid is 1 km × 1 km, giving about 1,900 land tiles. About 700 of them are "corridor detail" tiles within roughly 600 m of a primary or secondary road or a settlement.

### 2.3 Launch road network

Real distances are approximate *(verify in Stage 2 against official sources and OpenStreetMap, ODbL with attribution)*. Game lengths are targets.

| ID | Corridor | Main route | ≈ Real km | ≈ Game km | Character |
|---|---|---|---|---|---|
| C1 | JNPA/Navi Mumbai – Pune | Mumbai–Pune Expressway (94.5 km [R9]) + approaches; **old NH48 via Khandala** as alternate | 120 | 9 | 6-lane expressway, **Bhor ghat**, tolls, heavy truck traffic |
| C2 | Pune – Solapur | NH65 | 250 | 13 | 4-lane NH, sugar belt, dhaba row |
| C3 | Solapur – Hyderabad | NH65 via Omerga, Zaheerabad | 300 | 15 | Crosses MH→KA (briefly)→TS, granite country near Hyderabad |
| C4 | Solapur – Tuljapur – **Dharashiv** – Beed – Chh. Sambhajinagar | NH52 | 310 | 16 | Start corridor, plateau, pilgrimage town, cotton |
| C5 | Solapur – Vijayapura – Hubballi | NH52 | 300 | 15 | MH→KA border, Deccani monuments, black→red soil transition |
| C6 | Pune – Satara – Karad – Kolhapur – Belagavi – Hubballi | NH48 | 435 | 22 | 6-lane, **Khambatki ghat** *(verify alignment)*, sugar and foundry towns |
| C7 | Thane – Nashik (+ Lasalgaon spur) | NH160 via **Kasara ghat** *(verify NH no.)* | 220 | 12 | Ghat, onion belt, grapes |
| C8 | Samruddhi Mahamarg: Amane (Thane) – Igatpuri – Shirdi – Chh. Sambhajinagar – Jalna – Mehkar – Karanja – Amravati – Wardha – Nagpur | Expressway [R5] | 701 | 34 | Access-controlled, 120/100 km/h cars and 80 km/h trucks [R5][R16], long tunnels near Igatpuri, wayside amenities |
| C9 | Nagpur – Chandrapur | NH *(verify)* | 150 | 8 | Coal, cement, power plants, forest edge |
| C10 | Hazira/Surat – Dhule – Jalgaon – Akola – Amravati – Nagpur | NH53 *(verify segment names)* | 800 | 40 | Central India's east–west freight spine, cotton country |
| C11 | Mumbai – Vapi – Surat – Bharuch – Vadodara – Ahmedabad | NH48 (+ DME sections where open *(verify)*) | 530 | 26 | Busiest freight corridor, chemical belt, river bridges (Narmada at Bharuch) |
| C12 | Ahmedabad – Morbi – Gandhidham (Kandla) – Mundra | NH *(verify)* | 390 | 19 | Kutch desert, salt pans, port queues, ceramics |
| C13 | Nagpur – Hyderabad | NH44 | 500 | 25 | Central→South link, forests near Adilabad *(verify)* |
| C14 | Kolhapur – Amba ghat – Ratnagiri | NH *(verify, possibly NH166)* | 130 | 9 | Ghat descent to the coast, laterite and mango country |
| C15 | Pune – Ahilyanagar – Chh. Sambhajinagar | NH/SH *(verify)* | 235 | 12 | Industrial towns, Shirdi traffic |
| C16 | Solapur – Kalaburagi | NH *(verify)* | 115 | 6 | Cement belt access |
| C17 | Panvel – Mahad – Chiplun – Ratnagiri (Konkan coast) | NH66 | 330 | 18 | Coastal hills, **Kashedi ghat**, river creeks, monsoon flooding |
| C18 | Dhule – Chh. Sambhajinagar (+ **Autram/Kannad ghat**) | NH52 *(verify)* | 150 | 9 | Notorious ghat, alternate north–south link |
| C19 | Tuljapur – Latur | NH361 [R6] | 75 | 4 | Start-region feeder, pulses trade |
| **Primary/secondary total** | | | **≈ 6,040** | **≈ 312** | |
| Urban, industrial, rural and village roads | City grids, MIDC/GIDC estates, mandis, farm and mine access, village lanes | | — | **≈ 120** | Narrow, mixed traffic, potholes, unpaved |
| **Total drivable network** | | | | **≈ 430 km** | |

**Longest typical haul:** Mundra → Chandrapur (C12 + C11 + C10 + C9) is about 1,500 real km and about 75 game km. That is roughly **75–90 real minutes** of driving, or about 1.2 game-days with mandatory rests: a genuine long-haul trip.
**Typical first-hour job:** Dharashiv → Latur (pulses) or Dharashiv → Solapur (sugar). About 70–80 real km, 4–5 game km, about 6 real minutes.

### 2.4 Alternative routes and shortcuts (exploration payoffs)

Examples: the old NH48 Khandala ghat versus the Expressway (toll vs. time vs. difficulty); NH53 versus Samruddhi (toll-free and slower vs. fast and tolled); a state road from Solapur to Pandharpur avoiding NH65 congestion during the Wari season; the Autram ghat versus a longer plain route; a Konkan coastal road versus a ghat descent in the monsoon. Twelve or more discoverable shortcuts are planned, including hidden village-road links that are only suitable for smaller trucks (with a weight restriction and a weak bridge).

## 3. Settlements and freight sites (launch)

| Tier | Settlements |
|---|---|
| **Metros (district-scale cores)** | Mumbai/Navi Mumbai (JNPA, Taloja, Vashi APMC, Bhiwandi warehousing), Pune (Chakan, Talegaon, Ranjangaon), Ahmedabad, Surat (Hazira), Hyderabad, Nagpur (MIHAN, Butibori) |
| **Cities** | Thane, Nashik, Chh. Sambhajinagar (Waluj, Shendra), Solapur, Kolhapur, Satara, Belagavi, Hubballi-Dharwad, Vadodara, Bharuch/Ankleshwar, Vapi, Gandhidham (Kandla), Amravati, Akola, Chandrapur, Kalaburagi, Vijayapura, Latur, Dhule |
| **Towns** | **Dharashiv** (start), Tuljapur, Pandharpur, Beed, Jalna, Karad, Sangli/Miraj, Lasalgaon, Igatpuri, Lonavala, Morbi, Mundra, Wardha, Ratnagiri, Chiplun, Mahad, Omerga, Zaheerabad, Jalgaon |
| **Villages** | About 60 procedurally assembled and hand-curated villages, with about 15 named story villages (fictional names in real districts) |

**Freight-site archetypes** (around 60 at launch): container port gates and CFS yards, ICDs, MIDC/GIDC industrial estates, auto plants (fictional OEMs), pharma parks, textile markets and processing units, sugar factories, jaggery units, APMC mandis, cold storages, dairy chilling centres, cement plants, coal sidings, steel plants and re-rolling mills, ceramics units, salt works, timber depots, construction sites, retail DCs, fuel depots (fictional), border transfer yards.

**Roadside network targets (launch):** about 40 dhabas, 45 fuel stations (fictional brands), 20 truck workshops and tyre shops, 8 dealerships, 10 purchasable depot plots, about 20 toll plazas, 6 weighbridges/enforcement points, 6 transport nagars, 10 "Vishram Ghar" trucker rest stops (inspired by Apna Ghar [R21]), 30+ scenic or landmark discoveries.

Landmarks are depicted respectfully, as recognisable silhouettes from the road. Examples: Gol Gumbaz silhouette (Vijayapura), Tuljapur temple town, Lonar crater signage off Samruddhi, Narmada bridge (Bharuch), salt pans of Kutch, Igatpuri tunnels, the Nagpur Zero Mile area. Religious sites are never used as gameplay props (see `design/indian-authenticity-reference.md` §8).

## 4. Regional environmental identities

| Region | Terrain and soil | Vegetation | Architecture kit | Road character | Climate highlights |
|---|---|---|---|---|---|
| Konkan & MMR | Steep escarpment, coastal plain, creeks; laterite | Coconut, mango, cashew, mangroves, paddy, monsoon green | Megacity towers, chawls, sheds, Konkan tiled-roof houses with laterite walls | Expressway, crowded urban arterials, ghats, creek bridges | Heaviest monsoon, landslides, waterlogging, humidity haze |
| Desh | Rolling plateau, mesas, basalt outcrops; brown/black soil | Sugarcane, grapes, babul, neem, banyan | Wadas, sugar-factory colonies, modern RCC with shop-fronts | 6-lane NH48, Khambatki ghat, service roads | Moderate monsoon, pleasant winters |
| Marathwada & Solapur | Flat-to-undulating black cotton soil, dry streams, small dams | Jowar, soybean, tur, cotton, sugarcane patches, thorny scrub | Flat-roofed stone and brick houses, painted village homes, temple towns, textile sheds (Solapur) | 4-lane NH52/65, many 2-lane SH, dusty village roads | Semi-arid (≈760 mm/yr at Dharashiv [R6]), heat, drought years, dust |
| Vidarbha | Plains, low hills, open-cast coal pits; black soil | Cotton, oranges, teak dry deciduous forest | Tiled-roof villages, Nagpur mixed urban, mining colonies, power plants | Samruddhi, NH44, haul roads with coal dust | Extreme summer heat, strong monsoon storms |
| Gujarat & Kutch | Flat alluvial plains → salt flats and desert scrub; sandy | Cotton, groundnut, prosopis scrub, date palms (Kutch) | Pol houses (Ahmedabad), GIDC estates, bhungas (Kutch), port warehousing | 6-lane NH48, high-quality highways, port-queue roads | Arid heat, dust storms, cyclone risk on coast |
| Southern Deccan | Granite boulder hills, red soil, tanks (reservoirs) | Tur, jowar, sunflower, grapes (Vijayapura), tamarind | Deccani monuments, stone flat-roof houses, Telangana villages, Hyderabad suburbs | NH65/52/48/44 4-lane, rough rural roads | Hot semi-arid, intense monsoon bursts |

## 5. Road classes and cross-sections (data-driven templates)

| Class | Lanes | Surface | Furniture | Speed (trucks) [R16] | Signage colour [R10] |
|---|---|---|---|---|---|
| Expressway | 6–8, divided, access-controlled | Concrete/asphalt, good | Crash barriers, gantries, emergency lay-bys, wayside amenities | 80 km/h | Blue/white |
| NH 4–6 lane | Divided, service roads in towns | Asphalt/concrete, good to fair | Median plants, flyovers in towns, toll plazas | 80 km/h | Green/white |
| NH 2-lane, SH | Undivided, paved shoulders sometimes | Fair, patched | Milestones, village speed-breakers | 60 km/h | Green/white |
| MDR / rural | 1–2 lanes | Patchy, potholes | Minimal | 60 km/h (practically lower) | Green/white or white/black |
| Village road | Single lane | Broken asphalt/gravel/earth | None | — | White/black |
| Urban arterial | 2–6 lanes | Variable | Signals, medians, bus stops, hawkers | 60 km/h | Blue/white |
| Industrial / haul | 2 lanes | Concrete or dust-covered | Gates, weighbridges | Site rules | — |
| Ghat | 2 lanes (divided on expressways) | Good to fair | Retaining walls, parapets, "blow horn" curves, catch nets, runaway risk | Posted lower limits | Green or blue |

Road **quality** (0–1) is per segment. It drives pothole density, roughness (suspension and cargo damage), friction variance and puddle formation in rain. Construction zones and diversions are *dynamic overlays* on segments (see `design/game-design-document.md` §6).

## 6. World fidelity tiers

| Tier | Where | Content |
|---|---|---|
| **A — Hero** | Story locations, depots, dealerships, key dhabas, freight sites, landmark set-pieces | Hand-curated layout, unique signage, NPC routines, interiors where needed |
| **B — Corridor** | ≤ 600 m from primary/secondary roads and inside settlements | Rule-based buildings from regional kits, curated in a review pass; full props, vegetation and traffic |
| **C — Countryside** | All other land | Real terrain, field patterns, scattered trees, hamlets, minor tracks (drivable, low traffic); lower-density props |

Stage 2 builds **the entire network at Tier B/C with all Tier-A locations blocked out**. Stage 6 raises Tier-A presentation and fills content.

## 7. Source data and tools

- **Elevation:** a macro-terrain shaped from a public DEM (SRTM or Copernicus GLO-90, public-domain or open licences), heavily resampled and *artistically compressed*. Ghats are hand-authored. **The sandbox cannot reach DEM hosts.** The user may need to supply a pre-cut DEM extract, or we hand-author macro relief from public topographic knowledge (open decision D-6).
- **Road alignments:** traced from OpenStreetMap-derived references with ODbL attribution, then simplified and compressed in our own road-graph format. No Google Maps tracing (terms of service).
- **World compiler** (`tools/world`, Stage 2): road graph + region data + rules → tiles (terrain, road meshes, lane graph, placement lists, colliders, HLOD). Deterministic and seeded, so the same source always yields the same world.

## 8. Expansion path (post-launch; *not* in current scope)

These attach at the border transfer yards and reuse all the same systems:

1. **Rajasthan & Thar** (NH48/DME north of Ahmedabad).
2. **Malwa & Madhya Pradesh** (NH52 north of Dhule: Indore and Pithampur).
3. **South coast & Goa–Mangaluru** (NH66 south of Ratnagiri).
4. **Tamil Nadu trucking heartland** (Namakkal/Tiruchengode body-building cluster [R11]) via NH44 south.
5. **Ganga plains** and **Punjab–Haryana**.
6. **East and North-East.**

Including more of these at launch is **not recommended**. The 6-region map is already a large content commitment (≈430 game km of road). Quality and density matter more than raw area (see the risk register, RK-03).
