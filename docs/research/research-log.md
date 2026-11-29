# Research Log — Stage 0

**Status:** Stage 0 (planning only). Last updated 2026-11-29.

This log records every external fact the Stage 0 plan relies on. It also records the technical feasibility tests run in the development sandbox and the open uncertainties. Other documents cite entries by ID (for example `[R6]` or `[T2]`).

**How reliable each source is:**

- **A** — primary or official source: a gazette, government report, or the code standard itself.
- **B** — reputable press or a well-maintained reference.
- **C** — secondary blog, vendor page, or aggregator. Use these only for game calibration, never as stated fact.

> Rule: no number marked **C** may appear in in-game text as a real-world claim. These numbers only calibrate a *fictional* economy (see `design/business-economy.md`).

---

## 1. Indian commercial vehicles and regulation

| ID | Finding | Source | Rel. |
|---|---|---|---|
| R1 | MoRTH advisory of 16/18 July 2018 raised permissible GVW: 2-axle 16.2→18.5 t (some sources say 19 t for specific configurations), 3-axle 25→28.5 t, 5-axle 37→43.5 t. The overall caps are 49 t for rigid vehicles and 55 t for semi-articulated or truck-trailer combinations (modular hydraulic trailers are excepted). This was the first revision since 1983. | Moneycontrol, 24 Jul 2018 — https://www.moneycontrol.com/news/india/increased-axle-load-limit-freight-tariffs-could-remain-stagnant-life-of-roads-could-reduce-say-experts-2755381.html ; Motor India, Sep 2018 — https://www.motorindiaonline.in/industry-news/industry-braces-for-new-truck-axle-load-norms/ ; Intangles (container trucks, 4-axle TT 40 t) — https://www.intangles.ai/blog/container-trucks-in-india-types-sizes-and-what-fleet-operators-need-to-know/ | B |
| R2 | MoRTH N-category bands: N1 ≤3.5 t; N2 3.5–7.5 t (N2A) and 7.5–12 t (N2B); N3 2-axle rigid 12–18.5 t (N3A); multi-axle rigid 18.5–28 t (N3B) and 28–49 t (N3C); tractor 30–55 t GCW (N3D). Registered trucks, Jan 2024: LCV 9.95 M, MDV 0.85 M, HDV 5.68 M. | Climate Policy Initiative, *Just Transition to Zero-emission Trucking in India*, Aug 2024 — https://www.climatepolicyinitiative.org/wp-content/uploads/2024/08/Just-Transition-to-Zero-emission-Trucking-in-India.pdf | A/B |
| R3 | Gazette notification: N2 and N3 vehicles manufactured on or after 1 Oct 2025 must have an air-conditioned cabin, tested to IS 14618:2022. | Livemint, Dec 2023 — https://www.livemint.com/news/india/govt-mandates-ac-fitted-truck-cabins-from-october-2025-details-here-11702184694003.html | B |
| R15 | Used-truck price observations: Tata LPT 1109 (2012–2018) listed at ₹2.25–14 lakh depending on age and condition; Tata 1613 (2009–2018) at ₹4.5–17.5 lakh. | trucksbuses.com — https://www.trucksbuses.com/used-trucks-for-sale/tata/1613/ ; tractorkarvan — https://tractorkarvan.com/used-commercial-vehicle/tata/lpt-1109 ; gaadibazaar — https://www.gaadibazaar.in/used-second-hand-tata-motors-lpt1109ex2-trucks-in-navi-mumbai-for-sale | C |
| R16 | MoRTH S.O. 1522(E), 6 Apr 2018, maximum speeds for goods vehicles (N category): 80 km/h on access-controlled expressways, 80 km/h on 4+ lane divided NH, 60 km/h on other roads and within municipal limits. | signalpe NH-365 page — https://www.signalpe.com/national-highways/nh-365 ; Grokipedia summary — https://grokipedia.com/page/Speed_limits_in_India | C (**verify against gazette text in Stage 2**) |
| R17 | Motor Transport Workers Act 1961: at most 8 h/day and 48 h/week, with long-route exceptions of 10 h/52 h, and 30 min rest after 5 h of driving. Enforcement is weak in practice, and the Supreme Court and MoRTH have pushed for compliance. | Times of India, Oct 2014 — https://timesofindia.indiatimes.com/india/Road-safety-bill-should-take-care-of-drivers-working-conditions-say-experts/articleshow/44555826.cms ; Global Fleet, Feb 2022 — https://www.globalfleet.com/en/safety-environment/global/article/india-seeking-enforce-decades-old-driving-laws | B |
| R11 | Namakkal and Tiruchengode (Tamil Nadu) form India's best-known lorry body-building cluster: about 300 units in Namakkal and 100 in Tiruchengode, around 25,000 people employed, active since 1956. | Wikipedia, Namakkal district — https://en.wikipedia.org/wiki/Namakkal_district | B |

## 2. Roads, infrastructure, signage

| ID | Finding | Source | Rel. |
|---|---|---|---|
| R4 | NH network about 146,145–146,204 km (2024–Aug 2025), up from about 91,000 km in 2014. Samruddhi Mahamarg (Mumbai–Nagpur, 701 km) was fully opened on 5 June 2025. The Delhi–Mumbai Expressway (about 1,386 km) is largely operational, with end-to-end completion expected in 2026. | bookofexams — https://www.bookofexams.in/notes/national-highways-in-india-list/ ; bharatnotes — https://bharatnotes.com/subjects/economy/indian-economy/logistics-transport-infrastructure/ | C (consistent across sources) |
| R5 | Samruddhi Mahamarg directly links 10 districts: Nagpur, Wardha, Amravati, Washim, Buldhana, Jalna, Chh. Sambhajinagar, Ahilyanagar, Nashik and Thane. It has 25 interchanges, a 120 km/h limit on flat terrain and 100 km/h in ghat sections, and five twin tunnels in the Igatpuri–Thane section (the widest is about 8 km long and 17.61 m wide). | Indian Express, 5 Jun 2025 — https://indianexpress.com/article/cities/mumbai/samruddhi-mahamarg-opens-cuts-down-travel-time-mumbai-nagpur-9-hours-10050795/ ; Pune Pulse — https://www.mypunepulse.com/final-phase-complete-travel-mumbai-to-nagpur-in-8-hours-on-701-km-samruddhi-mahamarg-with-25-entry-points/ | B |
| R6 | Dharashiv (formerly Osmanabad) district highways: **NH-52** (Sangrur … Dhule–Aurangabad–Beed–Dharashiv–Tuljapur–Solapur–Vijayapura–Hubballi–Ankola), **NH-65** (Pune–Solapur–Omerga–Hyderabad–…), **NH-361** (Tuljapur–Latur–Nanded–Yavatmal–Wardha–Butibori), **NH-652** (Tuljapur–Naldurg–Akkalkot). Dharashiv railway station sits at about 679 m elevation. Average annual rainfall is about 760 mm. | Wikipedia, Dharashiv district — https://en.wikipedia.org/wiki/Dharashiv_district ; Dharashiv railway station — https://www.wikiwand.com/en/Osmanabad_railway_station | B |
| R9 | Tolls: NHAI revises fees every 1 April (WPI-linked). Without a valid FASTag, NHAI plazas accept UPI at 1.25× the toll. Mumbai–Pune Expressway (94.5 km): LCV ₹495, 2-axle truck ₹685, higher for multi-axle. Rough NH averages: about ₹5/km for 2–3-axle trucks and about ₹8/km for 4–6-axle. | TollGuru — https://tollguru.com/maharashtra-toll-roads ; sabtools — https://sabtools.in/tools/toll-calculator | C |
| R10 | IRC:67 direction-sign colours: Expressway = **blue/white**; NH, SH and MDR = **green/white**; village roads = **white/black**; urban roads = **blue/white**. Fonts: "Transport Medium" (English) and "Hindi7". Mandatory signs are circular, warning signs triangular, informatory signs rectangular. | IRC:67-2012 (archived copy) — https://dn721503.ca.archive.org/0/items/govlawircy2012sp67_0/irc.gov.in.067.2012.en.html ; Zurich Kotak — https://www.zurichkotak.com/knowledge-center/rto/traffic-signs-in-india | A |
| R19 | Ghat hazards: a landslide hit Malshej Ghat (NH-61) on 15 Jul 2025, with one-way clearing and then reopening by evening. In July 2026 the NH-61 Malshej stretch near Karanjale collapsed, and the ghat was closed to all vehicles until further notice. Trucks and ST buses were restricted first. | Rediff, Jul 2025 — https://m.rediff.com/news/commentary/2025/jul/16/landslide-hits-malshej-ghat-in-maharashtra-highway-traffic-disrupted/1ec6bde8cf761dd187c6a758676dbe2f ; NDTV, Jul 2026 — https://www.ndtv.com/travel/malshej-ghat-closed-after-nh-61-collapses-amid-heavy-rainfall-check-alternate-routes-11832989 | B |
| R21 | "Apna Ghar" trucker rest facilities (IOCL/BPCL/NHAI) at wayside amenity stations: dormitory beds, bathing, self-cooking kitchen, dhaba and secure parking, at ₹112 (incl. GST) for 8 h of rest, booked via app or at the pump. | Financial Express, Jun 2025 — https://www.financialexpress.com/business/roadways-beds-baths-and-dhabas-nhais-wayside-amenity-stations-on-delhi-mumbai-expressway-offer-relief-to-truckers-3894182/ ; Bhaskar English — https://www.bhaskarenglish.in/local/gujarat/news/gujarats-first-rest-house-for-comfort-of-truck-drivers-apna-ghar-in-tapi-offers-ac-rooms-food-and-safety-135304315.html | B |
| R20 | Transport Nagars (described as 2,000+ nationwide; treat this count as unverified) bring together transport company offices, booking agents and brokers, repair shops, warehouses and driver amenities. | goodseva — https://www.goodseva.com/blog/transport-nagar-a-vital-hub-for-truckers-and-transporters-in-india/ | C |

## 3. Freight economy and logistics

| ID | Finding | Source | Rel. |
|---|---|---|---|
| R7 | Retail diesel, Nov 2026: Mumbai ₹97.83/L (unchanged since 25 May 2026), Delhi ₹95.20, Kolkata ₹99.82, Chennai ₹99.55. | NDTV fuel prices — https://www.ndtv.com/fuel-prices/diesel-price-in-mumbai-city-city ; MENAFN, 26 Nov 2026 — https://menafn.com/1112023562/Petrol-Diesel-Prices-Today-November-26-Crude-Oil-Jumps-35-Check-Fuel-Rates-In-Your-City | B |
| R8 | Truck driver pay: Indeed average ₹20,518/month (10th–90th percentile ₹8,086–52,703). Long-haul drivers are quoted at ₹18–25k for freshers and ₹40–60k+ when experienced. | Indeed India — https://in.indeed.com/career/truck-driver/salaries ; whatis.in — https://whatis.in/what-is-salary-of-truck-driver-in-india/ | B/C |
| R12 | DPIIT logistics cost assessment (2025): logistics cost ≈ 7.97% of GDP; road freight averages **₹3.78 per tonne-km** nationally, with wide variation by haul length, terrain and volume. | DPIIT — https://master-dpiit.digifootprint.gov.in/static/uploads/2025/09/7d467e0f4aee2362e4bf90b84b7a5332.pdf | A |
| R13 | More than 75% of the road freight market is run by small owners with fewer than 5 goods carriers. The active truck fleet was about 4.5 M in 2025. | Ken Research — https://www.kenresearch.com/industry-reports/india-road-freight-market | C (commonly repeated; verify) |
| R14 | Vendor FTL rate cards: about ₹24/km (0.75 t) up to ₹42/km (3.5 t), ₹52/km (7 t), ₹68/km (10 t), ₹95/km (32 ft MXL, 15 t) and ₹160/km (40 t ODC flatbed). Other vendors quote ₹40–75/km for a "standard truck". | Mukund Logistics — https://mukundlogistic.com/india/transport-rates/ ; PrimeShift — https://primeshift.in/blog/truck-transportation-charges/ | C |
| R18 | Maharashtra's 2026–27 sugarcane crushing season was officially allowed from 15 Oct, with about 90–100 days of crushing. Solapur and Ahilyanagar led the early mill starts. Farmer agitations over cane price included highway blockades (Pune–Solapur, 3 h) and stopped tractors in Sangli. | ChiniMandi, Oct 2026 — https://www.chinimandi.com/sugar-season-2026-27-55-mills-already-crushing-in-maharashtra-pace-set-to-pick-up-from-october-15/ ; https://www.chinimandi.com/maharashtra-65-sugar-mills-begin-crushing-amid-farmer-protests-and-drought-concerns/ | B |
| R24 | Ports, FY 2025–26: JNPA 8.17 M TEU (about 54% of Major-Port container traffic), 102 MMT. Mundra about 8.5 M TEU, about 192 MMT. Deendayal (Kandla) 160 MMT. | Vanguard Logistics — https://www.vanguardlogistics.com/busiest-ports-in-india-top-10-by-cargo-volume/ ; Financial Express, Aug 2026 — https://www.financialexpress.com/business/infrastructure-jawaharlal-nehru-port-authority-jumps-7-spots-to-rank-21st-among-worlds-top-container-ports-4326438/ | B/C |
| R25 | Cement clusters include Chandrapur (Awarpur, Gadchandur/Manikgarh, Ghugus), Kalaburagi (Sedam, Wadi, Malkhed, Chittapur), Solapur (Hotgi), Kutch, Satna–Rewa and Chittorgarh. | cementindustry.in — https://cementindustry.in/ ; desimachines — https://desimachines.com/blog/cement-companies-in-india/ ; IBM Minerals Yearbook 2021 — https://ibm.gov.in/writereaddata/files/169052447764c35b3dd9249Cement_2021.pdf | A/C |

## 4. Culture, traffic, architecture

| ID | Finding | Source | Rel. |
|---|---|---|---|
| R22 | "Horn OK Please" and hand-painted truck art are long-standing traditions. Maharashtra's transport department tried to ban the slogan in 2015 (noise pollution), and the attempt failed. Origin stories vary and are folklore, so do not present any of them as fact. One source's claim of "legal heritage protection" is **unverified and rejected**. | Orissa Post — https://www.orissapost.com/why-do-indian-trucks-say-horn-ok-please-meaning-decoded/ ; trucksfloor — https://trucksfloor.com/en/blog/horn-ok-please-on-indian-truck | C |
| R23 | Registered vehicles, CY2024: about 382 M in total. Two-wheelers 74.1%, three-wheelers 3.1%, four-wheelers 14.4%, others (goods vehicles, buses, tractors, etc.) 8.1%. | Voronoi (Vahan-derived) — https://www.voronoiapp.com/automotive/-Number-of-ICE-Vehicles-Registered-in-India-5282 | C |
| R26 | Vernacular typologies: Kutch **bhunga** (circular mud-and-thatch huts with conical roofs, wind- and quake-resistant), Ahmedabad **pol** houses (narrow-fronted row houses with courtyards and carved wood), Maharashtra **wada** (courtyard mansions with timber pillars). | RTF — https://re-thinkingthefuture.com/architectural-styles/a10327-vernacular-designs-in-rural-communities-in-india/?amp= ; studiomatrx — https://www.studiomatrx.org/guides/vernacular-architecture-india-modern-homes | C (supplement with photo references in Stage 2) |

## 5. Technology landscape

| ID | Finding | Source | Rel. |
|---|---|---|---|
| R27 | WebGPU ships by default in Chrome/Edge 113+, Firefox 141+ (Windows) and 145+ (Apple-silicon macOS), and Safari 26. Firefox on Linux/Android and Intel Macs is still pending. MDN still labelled it "limited availability" in Sept 2026. A WebGL2 fallback remains necessary. | Mainstay Digital, Sep 2026 — https://mainstaydigital.com/newsroom/webgpu-baseline-2026-webxr-unified/ ; TestMu — https://www.testmuai.com/learning-hub/webgpu-browser-support/ | B/C |
| R28 | Godot 4.7.2 is the current stable release (published 18 Aug 2026). Godot's web export is still **WebGL 2 through the Compatibility renderer only**: no WebGPU, no Forward+, and SDFGI, volumetric fog and SSR are unavailable on the web. Version 4.7 added wasm64 web exports. C# projects cannot export to the web. | GitHub API (godotengine/godot releases); oryn.dev — https://oryn.dev/blog/godot-web-export ; Cinevva — https://app.cinevva.com/news/2026-06-19-godot-4-7-released | A/B |
| R29 | three.js r187 (npm `three@0.187.0`, MIT) ships WebGPU examples for CSM shadows, clustered lights, GTAO, SSR, TRAA, sky, ocean, TSL compute particles and procedural terrain. It is actively maintained (repo pushed 2026-11-28, about 120k stars). | GitHub API (`mrdoob/three.js/contents/examples`) | A |
| R30 | JoltPhysics.js (npm `jolt-physics@1.1.2`, MIT; repo pushed 2026-11-21) ships wheeled-vehicle, tank and motorcycle examples. Upstream JoltPhysics: about 12.5k stars, pushed 2026-11-28. Rapier.js (npm `@dimforge/rapier3d-compat@0.21.0`, Apache-2.0; pushed 2026-07-12) is the alternative. | GitHub API, npm registry | A |

---

## 6. Sandbox feasibility tests (run 2026-11-29)

These tests were run in throwaway directories under `/tmp`. Nothing was installed into the repository, and all test artefacts were deleted afterwards.

| ID | Test | Result |
|---|---|---|
| T1 | Download the Godot 4.7.2 Linux editor from GitHub Releases | **Failed.** Release assets redirect to `objects.githubusercontent.com` / `release-assets.githubusercontent.com`, which are outside the sandbox allow-list. Godot (and any GitHub *release binary*) cannot be fetched here. Building Godot from source via `git clone` is theoretically possible but untested; it would take an estimated 1–3 h on 2 vCPU. |
| T2 | Headless Chromium from npm (`@sparticuz/chromium@158` + `puppeteer-core`) | **Passed.** Chromium 158 launched with bundled NSS libraries. **WebGL2 works** (ANGLE → SwiftShader Vulkan 1.3), and **WebGPU `requestAdapter()` succeeds** from a localhost page (SwiftShader). Automated screenshot, smoke and visual-regression testing is therefore possible here. Performance numbers from SwiftShader are **not** representative of real GPUs. |
| T3 | Blender 5.3 Python module on PyPI | `bpy==5.3.0` exists (Linux wheel 428 MB) but **requires Python 3.13**. The sandbox has Python 3.11.2. Plan: build CPython 3.13 from the GitHub source (an allowed host) in Stage 1, then pip-install `bpy`. Not yet tested. |
| T4 | npm availability and licences | `three@0.187.0` MIT · `jolt-physics@1.1.2` MIT · `@dimforge/rapier3d-compat@0.21.0` Apache-2.0 · `@gltf-transform/core@4.5.1` MIT · `meshoptimizer@1.3.0` MIT · `three-mesh-bvh@0.10.0` MIT · `postprocessing@6.39.6` Zlib · `recast-navigation@0.44.0` MIT · `yuka@0.7.8` MIT · `inkjs@2.4.0` MIT · `zod@4.6.7` MIT · `preact@11.2.0` MIT · `idb@8.0.4` ISC · `fast-check@4.11.0` MIT · `pixelmatch@8.0.0` ISC · `vite@8.4.0` MIT · `vitest@5.1.2` MIT · `typescript@7.0.2` Apache-2.0 · `ktx2-encoder@0.6.0` MIT · `@fontsource/noto-sans-{devanagari,gujarati,kannada,telugu}@5.3.0` OFL-1.1 · `electron@45.5.0` MIT (but its postinstall binary comes from GitHub Releases, so it is blocked here). |
| T5 | GitHub Actions on `lord007bit/LONG-HAUL` (private repo) | Permission endpoint returned 403 to this integration. **Unknown** whether workflows will run, so this is an open decision for the user. |
| T6 | Git LFS | Not installed and not installable from allowed hosts. Large binary assets need a different strategy (see `production/asset-repository-plan.md`). |
| T7 | Sandbox hardware | 2 vCPU, 3.8 GiB RAM, no GPU, 20 GB free disk, Debian 12, Node 22.22.3, gcc available. |

## 7. Open research questions (to be resolved in the stage indicated)

1. Exact current NH numbers for every launch-map corridor, especially Kolhapur–Ratnagiri, Solapur–Kalaburagi and Ahmedabad–Gandhidham. **Stage 2.** No route number appears in-game until it is verified.
2. Regional signage language practice per state (which languages, and in what order, appear on NH signs in Maharashtra, Gujarat, Karnataka and Telangana). **Stage 2**, using photo references.
3. Truck fuel efficiency by class under Indian load conditions. Indicative range: ICV about 5–7 km/L, MAV about 2.5–4 km/L. Currently *unverified*. **Stage 3.**
4. Truck finance interest rates (NBFC/bank) and insurance premium structure. **Stage 5.** Only fictionalised values will be used.
5. GST treatment for Goods Transport Agencies (forward charge vs reverse charge). **Stage 5.** It will be represented as a simplified, clearly fictional "business tax" unless confirmed with an authoritative source.
6. Indian brake-performance and gradeability test references for vehicle validation envelopes. **Stage 3.**
7. Visual reference library: Creative-Commons-licensed photographs (Wikimedia Commons) of each region's roads, dhabas, transport nagars and truck bodies. **Stage 2 and Stage 3.** Wikimedia hosts are not reachable from the sandbox, so the user may need to supply them.
8. Pulses and dal-milling concentration in Latur, Lasalgaon's onion-market role and Morbi's ceramic-tile cluster are widely reported but not yet cited here. **Stage 2.**
