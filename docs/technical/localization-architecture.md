# Localization Architecture (English source → Hindi at the Localization Stage)

**Status:** Proposed (Stage 0, 2026-11-29). **Not implemented.** This adopts the user's *Localization and Multi-Language Architecture Directive* in full.

> **Standing rule:** English is the only source language during core development. **No Hindi translation and no placeholder foreign-language text** is produced until the user sends the exact trigger **`INITIATE LOCALIZATION STAGE`**. Ordinary requests, progress reviews and approvals are *not* that trigger.

Godot facts below were verified against the 4.7.2-stable source and class reference (research log T9). Items marked *(verify in Stage 1)* still need a runtime test.

---

## 1. What changed from Stage 0 revision 1

| Rev. 1 proposal | Now (directive) |
|---|---|
| UI at launch in EN + HI + MR; ICU MessageFormat | **English source** throughout core development; **Hindi added only in the dedicated Localization Stage** (between Stage 6 and Stage 7); Godot `TranslationServer` + master CSV |
| Marathi UI at launch; GU/KN/TE etc. post-launch | Marathi and other UI languages are **post-launch** additions. The architecture supports N locales (one CSV column each). This is a user-directed scope change and is recorded here (D-5) |
| Regional-language NPC barks with subtitles | Still desired for authenticity (brief). How diegetic regional text fits the EN + HI model is **open decision D-13** (§10) |

## 2. Master text file

- **Path:** `res://Data/Localization/MasterText.csv` (repository path `game/Data/Localization/MasterText.csv`).
- **Encoding:** UTF-8 **without BOM**, comma delimiter, RFC-4180 quoting. LF line endings are enforced by `.gitattributes`.
- **The single authoritative source** of all player-facing text. Feature-specific localization files are not allowed without an approved ADR.

**Columns during core development:**

| Column | Role | Godot import behaviour (verified, `resource_importer_csv_translation.cpp`) |
|---|---|---|
| `keys` | String ID | Column 0 is always the message key; the header name itself is not interpreted |
| `en` | English source text | Becomes the `en` `Translation` resource |
| `?plural` | English plural source, for count-dependent strings used with `tr_n()` | Recognised special column (row format to verify in Stage 1) |
| `_context_note` | Where and how the text appears | **Ignored**, because the header starts with `_` |
| `_speaker` | Character ID for dialogue (e.g. `char.kulwant`) | Ignored |
| `_tone` | Emotional tone / register | Ignored |
| `_max_length` | Soft character budget (UI) | Ignored |
| `_translator_note` | Instructions (terminology, wordplay, don't-translate items) | Ignored |
| `_placeholders` | Declared placeholders and types, e.g. `amount:money; player_name:name` | Ignored |
| `_language_context` | Diegetic language the line is *spoken in* (e.g. `mr` for a Marathi bark), per D-13 | Ignored |
| `_feature` / `_status` | Owning feature; `active` / `deprecated` | Ignored |

- **Added at the Localization Stage only:** the `hi` column.
- **Import options** (verified option names): `compress=Auto`, `delimiter=Comma`, `unescape_keys=false`, `unescape_translations=true` (so `\n` in text becomes a line break).
- The generated `.translation` resources are registered in `internationalization/locale/translations`.
- **Fallback locale** is `internationalization/locale/fallback = "en"` (the default per the class reference).

## 3. String ID convention

**Format:** `DOMAIN_AREA_NAME[_NNN]`, uppercase ASCII and underscores, matching the regex `^[A-Z][A-Z0-9]*(_[A-Z0-9]+)+$`.

**Rules:**

- IDs are **stable**. Rewording the English text never changes the ID.
- Retired IDs are marked `_status=deprecated` and removed only during an audit. An ID is never reused for a different meaning.

| Domain | Use | Examples |
|---|---|---|
| `UI` | Menus, buttons, labels, screens | `UI_MAIN_NEW_CAREER`, `UI_MAIN_CONTINUE`, `UI_CONTRACT_ACCEPT`, `UI_FLEET_MANAGEMENT`, `UI_VEHICLE_UPGRADE` |
| `HUD` | Driving HUD | `HUD_FUEL_LOW`, `HUD_NEXT_TURN_DISTANCE` |
| `SET` | Settings | `SET_LANGUAGE`, `SET_GRAPHICS_SHADOWS` |
| `RPG` | Attributes, skills, levels, reputation | `RPG_SKILL_DRIVER_FUEL_EFFICIENCY`, `RPG_SKILL_DRIVER_FUEL_EFFICIENCY_DESC` |
| `ACH` | Achievements | `ACH_FIRST_GHAT_DESCENT_TITLE` |
| `CARGO` | Cargo names / descriptions | `CARGO_CEMENT_NAME`, `CARGO_CEMENT_DESCRIPTION` |
| `VEH` | Vehicles, parts, specs | `VEH_SAHYADRI_LP1109_NAME`, `VEH_SPEC_GVW` |
| `CON` | Contract text | `CON_TYPE_FTL_NAME`, `CON_PENALTY_LATE` |
| `BIZ` / `FIN` | Business and finance | `BIZ_DEPOT_WORKSHOP`, `FIN_LEDGER_FUEL` |
| `MAP` | Places and POIs | `MAP_CITY_SOLAPUR`, `MAP_POI_DHABA_SAHYADRI` |
| `CHAR` | Character names / bios | `CHAR_KULWANT_NAME`, `CHAR_KULWANT_BIO` |
| `DLG` | Dialogue (chapter, speaker, sequence) | `DLG_CH01_MENTOR_INTRO_001`, `DLG_CH01_MENTOR_RESPONSE_002` |
| `MISSION` | Mission titles and objectives | `MISSION_CH01_FIRST_DELIVERY_TITLE`, `MISSION_CH01_FIRST_DELIVERY_OBJ_01` |
| `TUT` | Tutorials | `TUT_DOCKING_REVERSE_HINT` |
| `SYSTEM` | Alerts and notifications | `SYSTEM_CARGO_DAMAGED_ALERT`, `SYSTEM_TRUCK_DAMAGED` |
| `ERR` | Command rejections from the sim | `ERR_CONTRACT_TRUCK_INCOMPATIBLE` |
| `LOAD` | Loading screens and tips | `LOAD_TIP_REST_AT_DHABA` |
| `FMT` | Formatting words | `FMT_LAKH_SUFFIX`, `FMT_CRORE_SUFFIX`, `FMT_KM_UNIT` |

**Data resources store keys, never text.** For example, `VehicleDef.name_key: StringName = &"VEH_SAHYADRI_LP1109_NAME"`. Fictional brand and place names also go through the CSV, so the Localization Stage can decide on transliteration.

## 4. Runtime architecture

| Layer | Behaviour |
|---|---|
| `Sim/` (pure) | **Never calls `tr()`.** Produces keys + typed args, e.g. `SimResult.error = {key = &"ERR_CONTRACT_TRUCK_INCOMPATIBLE", args = {"truck": &"veh.sahyadri.lp1109"}}`. This keeps the sim language-agnostic and testable |
| `LocaleService` (autoload) | Two methods. `text(key: StringName, args: Dictionary = {}) -> String` does `tr(key)` → resolves typed args (money → `InrFormat`, names → nested `tr`, input actions → glyphs) → `String.format(args)` (verified: Dictionary-based `{name}` replacement). `set_language(code)` calls `TranslationServer.set_locale` and persists the choice to `user://settings.cfg`. Debug builds log any key missing from the CSV and any unresolved `{placeholder}` |
| UI kit components | Accept **keys and args**, never literals. They refresh on `NOTIFICATION_TRANSLATION_CHANGED` (verified constant on `Node`, value 2010). Static labels may rely on `Node.auto_translate_mode` (verified) with `text` set to the key; formatted labels set `auto_translate_mode = DISABLED` and render through `LocaleService` |
| Scenes (`.tscn`) | Any `text`/`tooltip_text` property may only contain a String ID. Enforced by the lint (§7) |

**Money and numbers.** Formatting is separated from calculation.

- `Sim/Core/InrFormat` turns integer paise into `₹12,34,567` or compact `₹4.25 lakh` / `₹1.30 crore`.
- The suffix words come from `FMT_LAKH_SUFFIX` and `FMT_CRORE_SUFFIX`, so the Hindi words can be supplied at Stage L.
- Digits are Western Arabic by default in both languages. Whether Hindi mode uses Devanagari numerals (`TranslationServer.format_number`, verified; `TextServer.format_number` is **deprecated in 4.7**) is decided at the Localization Stage.

## 5. Placeholders, BBCode and special content (Rule 4)

- **Named placeholders only:** `{player_name}`, `{amount}`, `{level}`, `{distance}`. Positional `{0}` and `%s` are banned in player-facing text, so Hindi word order can change freely.
- **Declaration:** every placeholder is declared in `_placeholders` with a type: `money`, `int`, `km`, `name`, `key` (nested ID), `input`, `time` or `date`.
- **Allowed BBCode** (for `RichTextLabel`, `bbcode_enabled`) is an allowlist: `[b] [i] [u] [color=token] [img=icon_id] [url=…]`. Tags must be balanced, and the tag multiset must be identical across languages.
- **Input glyphs:** `{input:accelerate}` tokens are resolved by `InputGlyphService` to the device-specific glyph image.
- **Line breaks:** `\n` in CSV text (`unescape_translations=true`). Hard-coded spacing is not allowed.
- **Translator protection:** the Localization Stage lint fails the build if a `hi` cell changes a placeholder name, drops or adds a tag, or breaks escaping.

## 6. Context metadata (Rule 4)

- **Required fields:** every `DLG_*` row needs `_speaker`, `_tone` and `_context_note`. Every UI row needs `_context_note` and, where space is constrained, `_max_length`.
- **Character voice:** relationship and regional voice are recorded in `_translator_note`.
- **Example:**

| keys | en | _speaker | _tone | _context_note | _translator_note |
|---|---|---|---|---|---|
| `DLG_CH01_MENTOR_INTRO_001` | We've got a long road ahead of us. | `char.kulwant` | Encouraging, experienced, conversational | Veteran Punjabi-Nagpur trucker greeting the new driver at Sunanda's dhaba | Warm *ustad*-to-apprentice register; natural trucker idiom welcome; not formal Hindi |

## 7. Enforcement tooling (continuous, Rule 9)

| Check | Tool | When |
|---|---|---|
| CSV integrity: UTF-8 without BOM, header order, unique keys, key regex, non-empty `en`, placeholder syntax, balanced BBCode, `_max_length` (en), required metadata | `tools/loc/loc_lint.py` + a GUT test that reads the CSV | Every commit / test run |
| **No hard-coded player-facing strings** | Static scan: `.tscn`/`.tres` text properties must match the key regex; `.gd` assignments to `text`, `tooltip_text`, `placeholder_text` and `set_text()` / `add_item()` / `Toast.show()` must not take non-key literals. Allowlist via a `# loc-ignore: <reason>` comment (dev-only tools) | Every commit |
| Key resolution | Every key referenced in code, scenes and data exists in the CSV; unused keys are reported | Every stage end |
| Runtime missing keys | Debug-build log + a GUT integration test that renders each screen with fixtures and asserts there are zero missing keys | Every stage end |
| **Pseudolocalization** | Our own runtime pseudo-locale (dev setting). It builds a `Translation` in memory (`Translation.add_message`, verified) from the `en` column with about 40% expansion, accents and `⟦ ⟧` brackets, **preserving `{placeholders}` and BBCode**. Built-in pseudolocalization is *not* used, because its `skip_placeholders` protects only `%s/%c/%d/%o/%x/%X/%f`, not `{named}` (verified, `TranslationDomain::_is_placeholder`). Nothing is written to the master CSV | UI tests each stage |
| Long-string stress | Same tool with 2× expansion at 1280×720, 1920×1080, 2560×1440 and 3440×1440 | UI tests each stage |
| Devanagari readiness | **Test-fixture-only** Devanagari sample strings (conjuncts, matras, nukta, mixed Latin/Devanagari, ₹ and digits) in `Tests/Fixtures/Typography/`. They are never shipped and never in the master CSV, and they verify font coverage, shaping, line height and wrapping before any translation exists | Stage 1 (UI kit), Stage 6 |

## 8. UI and typography (Rule 5)

- **Layout:** UI kit components use Containers, size flags, anchors, `Label.autowrap_mode`, scrollable dialogue boxes and minimum sizes rather than fixed widths. `text_overrun_behavior` ellipsis is only allowed on non-essential secondary labels and always comes with a tooltip that shows the full text.
- **Fonts:** Noto Sans (Latin) with **Noto Sans Devanagari** as the fallback (both OFL-1.1), configured in the theme's default font fallbacks. A Devanagari-specific `line_spacing` adjustment is applied in the theme for `hi`.
- **Text server:** `TextServerAdvanced` (HarfBuzz + ICU) is required for correct conjunct shaping.
- **Exports:** `internationalization/locale/include_text_server_data` is evaluated for exported builds, because it adds UAX #14 line-breaking data (about 4 MB, per the class reference) *(verify impact on Hindi wrapping in Stage 1)*.

## 9. Language switching (Rule 7)

- **Location:** Settings → Language. The dropdown lists **only locales that have a complete, audited column**. Until the Localization Stage that means English only, so there is no decorative "Hindi" option.
- **Live switching:** `TranslationServer.set_locale()` triggers `NOTIFICATION_TRANSLATION_CHANGED` and every kit component re-renders. Neither the scene nor the career reloads.
- **Persistence:** the preference lives in `user://settings.cfg` and applies globally, so reopening any career uses it. Career saves do not override it, which avoids surprising switches.
- **Tests:** an integration test switches `en → pseudo → en` (and `en → hi → en` after the Localization Stage) on every screen and asserts no missing keys, no overflow flags and a persisted preference.

## 10. Regional authenticity vs. the EN + HI model (open decision D-13)

**The tension:** the master brief requires regional languages ("not Hindi everywhere"), but the localization directive limits translated text to English and Hindi and forbids premature foreign-language text.

**Proposal for the user's decision:**

1. **Diegetic world text** (shop boards, NH sign secondary scripts, truck-art slogans, depot signage) is *world art*. It doesn't change with the UI language: a Marathi shop board stays Marathi in English and Hindi modes.
   - It would live in `res://Data/World/DiegeticText.csv`, a separate file justified by this ADR.
   - Each entry has the script, the language, an English gloss for accessibility tooltips, and a native-speaker review flag.
   - It is authored in Stage 2 *only if approved*.
2. **Regional NPC barks** keep player-facing *subtitles* in the master CSV (`en` now, `hi` later), with `_language_context=mr|gu|kn|te|…` describing the spoken language.
   - The audio is recorded or produced in that regional language, which depends on the voice decision D-8.
3. **Alternative:** postpone all regional-script content until after the Localization Stage, with world signage in English and Hindi only. This is less authentic.

**Recommendation:** options 1 + 2.

## 11. Localization Stage (Stage L: between Stage 6 and Stage 7)

**Trigger:** exactly `INITIATE LOCALIZATION STAGE`.

**Steps:**

1. Audit the master CSV: missing, duplicate and unused IDs.
2. Validate the English source: spelling, consistency, tone.
3. Review the dialogue metadata.
4. Freeze the English source for translation (a tagged commit).
5. Add the `hi` column.
6. Translate everything into natural, contextual Hindi. Keep character voices; use Hinglish trucker terms where natural (load, diesel, permit, toll, *challan*); keep regional flavour.
7. Preserve placeholders, BBCode and escapes (lint-enforced).
8. Grammar, spelling and readability review by a native speaker (reviewers, D-9).
9. Coverage check: 100% of active keys.
10. Import and configure the `hi` locale in Godot 4.7.2.
11. Switch between English and Hindi in-game on every screen and flow (menus, HUD, contracts, vehicles, RPG, finance, fleet, depots, dialogue, missions, notifications, tutorials).
12. Typography QA: glyphs, conjuncts, clipping, line height at all resolutions.
13. Produce the **localization audit report** (`docs/localization/localization-audit.md`): coverage, missing IDs, formatting issues, overflow issues, remaining defects.

**Supporting artefacts:** `docs/localization/glossary.md` (terminology, created at Stage L start from the English term list) and `docs/localization/style-guide.md` (register per character type).

**Completion criteria:** localization is declared complete only after *gameplay* has been verified in both languages. A successful CSV import is not enough.
