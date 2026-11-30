# Localization audit: English + Hindi (Stage L, step 13)

**Date:** 2026-11-29. **Engine:** Godot 4.7.2-stable. **Branch:** `arena/930926a0-long-haul`.
**Scope:** `game/Data/Localization/MasterText.csv` and `WorldText.csv`, the `hi` locale, and every screen and flow that shows text.
**Procedure:** `docs/technical/localization-architecture.md` §11. Work plan and log: `docs/stage-l/stage-l-plan.md`.

Every number below was produced by a tool in the repository. "How to re-check" at the end gives the commands.

---

## 1. Summary

| Check | Result |
|---|---|
| Keys defined | **2,521** (MasterText 2,495 incl. the `META_WORLD_TEXT_TABLE` marker row, WorldText 26) |
| Keys translated | **2,520 / 2,520 (100 %)**, **0 stale**, 0 missing (`hindi.py status`) |
| Keys referenced by code or data | 2,516; the 5 others are listed in §3 |
| `loc_lint --strict` | **0 errors, 0 warnings** |
| Placeholders preserved | 422 placeholders in 312 strings; **0 mismatches** (lint-enforced) |
| BBCode preserved | No string uses BBCode today; the tag-match rule is in place for when one does |
| Hard-coded UI strings | `hardcoded_lint`: **0** |
| Stray English in Hindi | **0** (lint: no Latin word except an allow-list, see §4) |
| Hindi longer than `_max_length` | **0** (lint, measured in grapheme clusters). Closest: `UPG_STATUS_NOT_COMPATIBLE`, 14 of 16 |
| Glyph coverage and shaping | HarfBuzz through the game's font chain: 2,520 strings plus 9 stress lines, **0 `.notdef`, 0 dotted circles** |
| Overflow and clipping | Overflow detector in Hindi at 1600×900, 2150×900, 1280×720 and 800×450 on 16 screen groups: **0 findings** |
| Missing keys at runtime | **0** over three full Hindi playthroughs and the Hindi screen crawl |
| Gameplay in both languages | All three endings complete in Hindi; the sim state hash is **identical** in English and Hindi |
| Native-speaker review (step 8) | **Pending: yours.** Review pack in `hindi-review.csv`, guide in `hindi-review-guide.md` |

## 2. The 13 steps

| # | Step | Status | Evidence |
|---|---|---|---|
| 1 | Audit the master CSV | Done | `loc_lint --strict` at the start: 2,433 keys, 0 missing, 0 duplicate, 0 unused |
| 2 | Validate the English | Done | Spelling pass over every English cell; two American spellings fixed (*Specialised Transport*, *Logistics Optimisation*) |
| 3 | Review dialogue metadata | Done | Already lint-enforced: context and tone on every row, a `char.<id>` speaker on every spoken row |
| 4 | Freeze the English | Done | Commit `6305330`, tag `stage-l-english-freeze` |
| 5 | Add the `hi` column | Done | Plus `_hi_src` (8-character SHA-1 of the English the Hindi was made from) |
| 6 | Translate | Done | 22 batches; `glossary.md`, `style-guide.md` |
| 7 | Preserve placeholders, BBCode, escapes | Done | `loc_lint` Hindi rules (§4) |
| 8 | Native-speaker review | **Waiting for you** | `hindi-review-guide.md` §2–§5; regional reviewers §6 (D-9) |
| 9 | Coverage | Done | 100 %, 0 stale |
| 10 | Import and configure `hi` in Godot | Done | Both CSVs import to `hi` translations; Hindi in Settings; follows the OS language on first run; persisted in settings |
| 11 | Switch on every screen and flow | Done | §5 |
| 12 | Typography QA | Done | §6 |
| 13 | This report | Done | |

## 3. Coverage and unused IDs

**English freeze → today.** MasterText went from 2,408 to 2,495 rows. The 87 added rows are `NAME_*` (one per driver first name or surname, §7). No row was removed and **no English cell changed** after the freeze, so no Hindi was translated from outdated English. WorldText: 26 rows, unchanged.

**Per area** (rows; all 100 % done):

| Area | Rows | Area | Rows | Area | Rows |
|---|---|---|---|---|---|
| MAP | 269 | NAME | 87 | END | 28 |
| BIZ | 267 | UI | 73 | WORLD | 26 |
| DLG | 267 | CON | 65 | RES | 19 |
| RPG | 236 | VEH | 57 | COS, EVT, PHOTO | 18 each |
| QST | 213 | STORY | 54 | MSG | 17 |
| FIN | 118 | SET | 53 | SKL | 12 |
| ERR | 110 | ACH | 50 | FMT, STY | 11 each |
| HUD | 97 | DLR | 44 | PERF | 7 |
| GAR | 87 | CARGO | 43 | SHOP | 3 |
| WSH | 40 | PRF | 36 | SYSTEM | 1 |
| UPG | 35 | JOB | 30 | | |

**Defined but not referenced (5).** Strict lint accepts these on purpose; all five are translated.
- `META_WORLD_TEXT_TABLE`: the marker row that tells the importer which table this is.
- `WORLD_SIGN_DHARASHIV`, `WORLD_SIGN_SPEED_BREAKER`, `WORLD_SIGN_LOADING_BAY`, `WORLD_TRUCK_ART_HORN_OK_PLEASE`: world text reserved for set dressing (decision D-13).

**Strings identical in both languages (35).** These have no translatable words: number formats (`FMT_MONEY_VALUE`, `UI_COMMON_PERCENT_VALUE`…), arrows and ranges (`CON_ROUTE_FROM_TO`, `GAR_VALUE_BEFORE_AFTER`), gear letters (`HUD_GEAR_NEUTRAL` N, `HUD_GEAR_REVERSE` R), the language autonyms (`SET_LANGUAGE_NAME_EN` English, `SET_LANGUAGE_NAME_HI` हिन्दी), `UI_GAME_TITLE` (LONG HAUL), and `WORLD_SIGN_ROUTE_NH`. The lint allows them through an explicit list, so an untranslated word cannot slip in this way.

## 4. Formatting rules (lint-enforced on every Hindi cell)

1. `hi` is not empty.
2. `_hi_src` equals the hash of the current English. If anyone edits the English later, the row shows as stale until the Hindi is redone.
3. The same `{placeholders}` as the English (any order) and the same BBCode tags.
4. No Latin-script word, except tokens containing digits, key names (`F5`, `Esc`), `LONG`, `HAUL` and `English`. Plates stay Latin because they are generated values, not text.
5. Contains Devanagari, unless the key is in the identical-string list (§3).
6. Fits `_max_length`, counted in grapheme clusters (ट्रक counts as 2), with placeholders and tags removed.

**Number style:** Western digits (0–9), as you asked. Money stays `₹` with Indian grouping, from the shared formatter.

**Formatting issues found and fixed during the stage:** placeholder-only strings wrongly flagged as untranslated (the test rule was replaced by `HindiCheck.problems`); `→` missing from both Noto fonts (fixed with a Noto Sans Math arrows subset, `THIRD_PARTY.md`). **Open:** none.

## 5. Switching EN ↔ HI (step 11)

| Test | What it proves |
|---|---|
| `test_screens_crawler.gd` `test_every_screen_in_hindi` | Every screen, tab and modal is built in Hindi with no missing key, no unresolved `{placeholder}` and no English word left on any control (a raw key would also show up as English) |
| `test_layout_overflow.gd`, Hindi mode | No control spills out of its parent at the four resolutions, on 16 screen groups (menus, settings, garage, dealer, workshop, job board, profile, skill tree, dialogue, business with every company tab, journal tabs and ending, photo mode, gallery) |
| `test_locale_settings.gd` (21 tests) | Hindi is offered and complete; live switch en → hi → en; placeholders and nested keys; the choice persists and is restored; the OS language sets the default; driver names follow the language; every generated name part has Hindi |
| `test_hindi_playthrough.gd` | The autopilot plays the merge, independent and Patil endings with the game in Hindi and checks every dialogue line, toast and journal entry shown. The language never reaches the simulation: the state hash is the same in both languages |
| `test_sign_text.gd` | World signs and painted driver names on fleet trucks change language live, without waiting for the tile to rebuild |

**Hindi playthroughs:**

| Ending | Seed | Game hours | Dialogue lines | Toasts | Problems | Missing keys |
|---|---|---|---|---|---|---|
| Merge | 4242 | 96.1 | 182 | 257 | 0 | 0 |
| Independent | 4343 | 58.7 | 179 | 215 | 0 | 0 |
| Patil | 4444 | 92.1 | 185 | 258 | 0 | 0 |

**Defect found and fixed in this step.** The 3D world text (road signs, yard fascias, roadside name boards, driver names painted on fleet trucks) was set once when its tile was built, so after a language switch it stayed in the old language until you drove away and back. A new `LocLabel3D` re-resolves its text on Godot's translation-changed notification (`3d52924`).

## 6. Typography (step 12)

- **Fonts.** Noto Sans (Latin) with fallbacks Noto Sans Devanagari, then a Noto Sans Math subset for the Arrows block (U+2190–21FF). All OFL-1.1, listed in `THIRD_PARTY.md`.
- **Shaping.** `tools/loc/hindi_shaping.py` shapes every Hindi string with HarfBuzz through the same font chain. It fails on any `.notdef` glyph or dotted circle (a broken matra or conjunct). It runs in the gate, and CI installs its requirements. Result: 0 errors on 2,520 strings and 9 stress lines (conjunct-heavy words, nukta, chandrabindu, reph, half forms).
- **Engine.** `test_typography.gd` checks for the advanced text server with ICU line breaking, that every stress line shapes without `.notdef` inside Godot, and that wrapped Hindi is never clipped. `locale/include_text_server_data` is on, so exported builds ship the line-break data.
- **Line height.** Devanagari has tall matras above and below the line. The theme switches to Devanagari line spacing when the language is Hindi (`apply_script_metrics`, tested).
- **Length.** Hindi takes 47,448 grapheme clusters where the English has 72,414 characters (0.66×). Measured in code points it is 0.99×. Hindi is shorter on screen in most places.
- **Not verified here:** how the Hindi looks on your monitor at your resolution. The sandbox has no display, so all of the above are headless measurements.

## 7. Decisions recorded

- **Driver names.** The save keeps the Latin name. Each name part (first name, surname) has a `NAME_<PART>` row, and screens call `LocaleService.person_name()`. The simulation passes only plain `{"person": name}` values (the boundary lint keeps text out of the sim). A name part with no row is shown as written and is not reported as missing, so a future name never breaks a screen. Transliterations follow Hindi spelling; Marathi ळ is written as ल (पाटिल, not पाटीळ).
- **Register.** The player is addressed as आप with -एँ imperatives; elders and Patil use तुम. Player lines and lines addressed to the player avoid gendered verb endings, because the game does not know the player's gender (style guide §3). Four lines that slipped were fixed in `af8d3a7`.
- **Same Hindi for different English.** Three pairs were made distinct (Reliable / Trustworthy tiers, Mentor trait / Ustad tier, CH2 title / truck name). The rest are listed for your decision in the review guide §4.

## 8. Remaining defects and open items

| Item | Severity | Owner |
|---|---|---|
| Native-speaker review of all 2,520 strings (step 8) | Required before release | You (`hindi-review-guide.md`) |
| Regional and cultural review: Marathi idiom, Dakhni, pilgrimage scenes, Kannada and Punjabi touches (D-9) | Required before release | Reviewers still to be arranged (guide §6) |
| Hindi on real hardware: by eye at your resolution | Verify in Stage 7 | You |
| No voice recordings in either language (D-8) | Known gap, text-only dialogue | Open |
| `emi_missed` notice formats a count as money in one unused argument | Cosmetic, nothing visible today | Stage 7 |
| GUT prints "8 ObjectDB instances leaked at exit" after the full suite (not in any Stage L test file alone; smoke run clean) | Test hygiene | Stage 7 |

No known placeholder, BBCode, coverage, overflow or glyph defects remain.

## How to re-check

    .venv/bin/python tools/loc/hindi.py status
    .venv/bin/python tools/loc/loc_lint.py --strict
    .venv/bin/python tools/loc/hindi_shaping.py
    .venv/bin/python tools/loc/hardcoded_lint.py
    GODOT=<4.7.2 binary> HB_PYTHON=.venv/bin/python bash tools/test.sh
