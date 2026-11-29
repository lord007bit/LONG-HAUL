# UI/UX Design Plan

**Status:** Proposed (Stage 0). Every control listed here must perform its function. Decorative-only buttons are forbidden (brief §17).

---

## 1. Visual language

- **Theme: "Transport ledger meets highway signage."** Clean dark and light panels inspired by the green, blue and white IRC road-sign palette [R10], warm accent colours (marigold, terracotta), and the subtle texture of hand-painted truck-art borders used *sparingly* (headers and dividers only). The result should feel professional, not cartoonish.
- **Typography:**
  - **Noto Sans** for Latin UI text.
  - **Noto Sans Devanagari** as a theme font fallback (OFL), ready for Hindi at the Localization Stage, with matched x-heights and a Devanagari line-spacing adjustment.
  - Further scripts (Gujarati, Kannada, Telugu) come only with post-launch locales or approved diegetic text (D-13).
  - Tabular figures for money.
- **Design tokens:** colour, spacing, radius, elevation and motion. Themes are Light (day), Dark (night) and High-Contrast.
- **Money formatting:** `₹12,34,567` grouping; compact `₹4.25 lakh` and `₹1.30 crore`. Suffix words are String IDs (`FMT_LAKH_SUFFIX`, `FMT_CRORE_SUFFIX`), so the Hindi suffix words can be supplied after the Localization Stage. Formatting lives in `Sim/Core/InrFormat` and is separate from the calculation.

## 2. Layout and devices

- Resolutions from 1280×720 to 3840×2160. Aspect ratios from 16:10 to 21:9 (safe zones, ultrawide HUD anchoring). UI scale 75–200%.
- Mouse, keyboard and **full gamepad focus navigation** on every screen. Wheel buttons are mappable to HUD actions.
- **While driving:** HUD-only interactions, a minimal radial quick menu (lights, wipers, cruise, map zoom), and no blocking modals. Phone calls arrive as non-modal toasts. The large menus (company, skills) open only when stationary or on pause.

## 3. Screen inventory and function

| Screen | Key functions (all functional) | Stage built |
|---|---|---|
| **Main menu** | New career (background, name, appearance, difficulty), Continue (latest autosave), Load (slots, autosaves, import `.lhsave`), Settings, Credits (with third-party licences), Quit to desktop (wrapper only) | 1 (foundation), 6 (final) |
| **Settings** | Graphics tiers + individual options, display, audio buses, controls (rebinding, devices, calibration), gameplay assists, language (only fully localized languages are listed), accessibility | 1 → 6 |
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
7. **Localization-ready** (`technical/localization-architecture.md`):
   - No text baked into images. Every visible string is a String ID in `MasterText.csv`.
   - Named `{placeholders}`; plurals via `tr_n` and the CSV `?plural` column.
   - Layouts survive 40% (pseudo) to 100% (stress) expansion without clipping essential text.

## 5. UI technology: the native Godot UI kit (built in Stage 1)

All UI is native Godot **Control** architecture. There is no web UI and no second UI framework. Screens in Stages 4–6 **compose** kit components. A new component is allowed only when genuinely necessary; it is added to the kit with a short justification and follows the same theme.

### 5.1 Design system (`game/UI/Theme/`)

| Element | Implementation |
|---|---|
| Theme | One `long_haul_theme.tres` (`Theme`), plus dark (default), light and high-contrast variants generated from tokens |
| Tokens | `UiTokens.gd`: colour (IRC sign green, blue, marigold, terracotta, neutrals; status ok/warn/error/info), spacing scale (4/8/12/16/24/32), radii, elevation and shadows, motion durations. Values are finalised in the Stage 1 design pass |
| Typography | Font sizes by role (Display, Title, Heading, Body, Caption, Mono-figures); `FontVariation` for tabular numerals |
| Type variations | `PanelCard`, `PanelInset`, `PanelHud`, `ButtonPrimary`, `ButtonSecondary`, `ButtonGhost`, `ButtonDanger`, `LabelTitle`, `LabelCaption`, `LabelMoney`, `LabelMoneyNegative`, `BadgeOk`, `BadgeWarn`, `BadgeError`, `BadgeInfo`, `InputField` |
| Panels and states | `StyleBoxFlat` per state (normal, hover, pressed, focus, disabled); a **visible focus ring** for gamepad and keyboard users |
| Icons | One monochrome SVG icon set (original or CC0), imported at UI scales; status icons are always paired with colour *and* shape (colour-blind safe) |
| Scaling | `display/window/stretch/mode = canvas_items`, `aspect = expand` (the defaults the 4.7.2 editor writes for new projects, verified in source); user UI-scale 75–200% via `Window.content_scale_factor` (member verified in the 4.7.2 class reference) |

### 5.2 Component catalogue (`game/UI/Components/`)

Each component is a `.tscn` + typed `class_name` script with typed setters, documented signals, and **String-ID-only text inputs**.

**Construction rules: hybrid scenes + code (user decision, 2026-11-29). Building UI purely in code is not accepted.**

| Lives in the `.tscn` scene (Inspector-editable) | Lives in GDScript (runtime only) |
|---|---|
| Every main layout: screens, HUDs, the app shell (`Game/App/main.tscn`), and each component's node tree | Instantiating scenes for **dynamic** content whose count or shape comes from data: table rows and cells, filter chips, tab buttons, tooltip lines, route stops, toasts, skill-tree nodes and links, one settings row per audio bus or input action, list entries |
| Static elements: titles, captions, fixed buttons and their String IDs (`key = &"…"`), type variations, spacing (`theme_override_constants/*`), size flags, minimum sizes, thresholds (`ProgressMeter.warn_below` …) | Populating values from view-models (`bind(vm)`, `set_value`, `set_money`) and state-driven styling (status colour, money sign, skill state) |
| Reusable widgets (buttons, cards, badges, slots) as their own scenes, instanced into other scenes | Navigation and calls into services or `SimHost` |
| Signal wiring between a scene's own nodes and its script (`[connection]` entries to `_on_*` handlers) | Connections to runtime-created nodes and to autoload signals |

Mechanics (probed against 4.7.2 before adoption):
- Child references are `@export var x: NodeType` properties assigned in the scene (`node_paths`). Never use `get_node` strings.
- Each class has a `const SCENE` path and a `static func create(...)` that instantiates it and applies arguments. This is needed because `PackedScene.instantiate()` cannot pass `_init` arguments. Kit classes are never created with `.new()`.
- Exported-property setters guard against null refs and are re-applied in `NOTIFICATION_SCENE_INSTANTIATED`, because script defaults never run setters. Defaults, Inspector values and values set by `create()` therefore all reach the child nodes.
- Variants use inherited scenes: `confirm_panel.tscn` inherits `dialog.tscn`, and `map_tooltip.tscn` inherits `tooltip.tscn`. Dialog buttons placed in a scene declare `metadata/dialog_result` and are registered automatically.
- Screens are a `MarginContainer` root with `theme_type_variation = ScreenMargin` (margins from `UiTokens.SPACE.xl`) and content in a vertical-only `BodyScroll`.
- Draw-only widgets (`ReportChart`, `LocationMarker`, `SkillLink`) are single-node scenes that render in `_draw()`.

Enforcement (part of `tools/test.sh`):
- `tools/lint/ui_scene_lint.py`, with a `--self-test` of 7 bad samples. It fails on:
  - Godot Controls or Timers built with `.new()` in `game/UI/**` or `game/Game/App/**`;
  - spacing overrides in code;
  - kit classes created with `.new()` anywhere, tests included;
  - Control-derived kit scripts without a scene rooted on them;
  - missing scene paths or ext_resources, and unassigned `node_paths`.
- `hardcoded_lint` scans `.tscn` text properties, and `loc_lint` validates String IDs set in scenes.
- `Tests/UI/test_scene_contract.gd` instantiates every UI scene. It asserts that every exported node ref is wired into the scene's own subtree, that no label shows a raw key, and that each `create()` returns its own scene.

| Category | Components | Key behaviour |
|---|---|---|
| Data presentation | `DataTable` (virtualised rows; only visible rows instantiated), `SortableHeader`, `TransactionRow`, `InfoCard`, `StatCard`, `FinancialSummaryCard`, `StatusBadge`, `ProgressMeter` | Sort and filter emit signals; the table pulls rows from a view-model provider, so the ledger can scale to thousands of rows |
| Business | `LedgerCard`, `RevenueExpenseSummary`, `FleetVehicleCard`, `DriverCard`, `DepotCard`, `ContractCard`, `ReportChart` (bar and line via `_draw`) | Bind to sim view-models (`LedgerSummaryView`, `DriverCardView` …); never compute money themselves |
| RPG | `AttributeRow` (with allocate/preview), `XpBar`, `SkillNode` (locked / available / owned / maxed, rank pips), `SkillLink` (`_draw` curves), `SkillTreeCanvas` (pan/zoom), `UnlockIndicator`, `AchievementCard`, `ReputationMeter` | Clicking an available node emits `allocate_requested(node_id)`; the screen sends `AllocateSkillPoint` to the sim |
| World / navigation | `MapPin` (types: city, contract, depot, fuel, dhaba, workshop, toll), `LocationMarker`, `MapTooltip`, `RoutePanel` (econ-km, time, tolls, fuel, rest stops) | Pins are pooled; the tooltip shows on hover/focus |
| General | `Dialog`, `ConfirmPanel` (with consequence preview slot), `TabNav`, `Dropdown`, `FilterBar`, `Toast` / `NotificationStack`, `Tooltip`, `ScrollList`, `SearchField`, `EmptyState`, `KeyValueRow` | Full focus navigation; Esc/B closes; confirm defaults are safe |

### 5.3 Initial working screens (Stage 1 demonstration, real data only)

- **Main menu:** New career, Continue, Load, Settings, Quit; real save slots.
- **Settings:** language (English only until the Localization Stage), UI scale, graphics tier, audio volumes, key rebinding.
- **Component gallery:** every component fed by fixtures.
- **Ledger prototype:** driven by the real `Sim/Ledger` module with seeded fixtures, showing lakh/crore formatting and sortable tables.

All are functional with no decorative controls. Stage 4–5 screens (job board, skills, fleet, depots, finance) are later compositions of the same kit.

The map is rendered from the road graph in a `SubViewport` (or as 2D `_draw` vector layers; decided in Stage 2), so the map *is* the real network.

## 6. UI testing (GUT, headless where possible)

- **Unit:** `InrFormat` (lakh/crore, negatives, rounding), date and time formatting, `LocaleService` placeholder resolution.
- **Component tests:** instantiate each component headless, feed fixture view-models, simulate input (`InputEventMouseButton`, `InputEventAction`, focus moves) and assert the emitted signals and state.
- **"No dead controls" crawler:** for every screen, walk all `BaseButton` / `Range` / `LineEdit` nodes; assert each has a connected handler and produces an observable effect (a sim command or a UI state change).
- **Localization checks:** zero missing keys; zero hard-coded strings (lint); pseudo-locale and 2× stress layouts at 1280×720 → 3440×1440 with an overflow detector (labels whose minimum size exceeds their container).
- **Screenshot regression:** rendered on CI with Mesa or on the user's machine (not possible in the headless sandbox). English + pseudo now; English + Hindi after the Localization Stage.
