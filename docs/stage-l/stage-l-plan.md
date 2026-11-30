# Stage L plan: English + Hindi localization

**Trigger:** `INITIATE LOCALIZATION STAGE`, confirmed by the user on 2026-11-29 (with Stage 6 approved).
**Procedure:** the 13 steps of `docs/technical/localization-architecture.md` §11.
**User decisions at the start:**
- The user reviews the Hindi as the native speaker (D-9 for Stage L).
- Western digits in Hindi mode.
- Overdraft numbers: the agent decides (kept; reasons in business-economy §11).

## Packages

| # | Step(s) | Work | Status |
|---|---|---|---|
| L1 | 1–3 | Audit the CSV (missing, duplicate, unused keys); English spelling and consistency pass; metadata review | Done |
| L2 | 4–5, 7, 10 | Freeze the English (commit hash in the audit); add the `hi` and `_hi_src` columns; Hindi checks in `loc_lint`; `tools/loc/hindi.py`; register the `hi` translations; Hindi in Settings; Devanagari line spacing; OS-language default | Done |
| L3 | 6 | Translate every key (glossary, style guide) | Done |
| L4 | 9, 11 | 100 % coverage; switch EN ↔ HI on every screen and flow in tests (crawler, overflow detector, career screens in Hindi) | Done |
| L5 | 12 | Typography QA: glyph coverage of every Hindi string through the font chain; shaped renders of sample screens' strings; clipping and overflow at the four test resolutions | Done |
| L6 | 8 | Review pack for the user (`hindi.py export-review`, review guide) | Done (awaiting your review) |
| L7 | 13 | Audit report `docs/localization/localization-audit.md`; stage report; gate; PR | Done |

## Log

- **Freeze.** Commit `6305330`, tag `stage-l-english-freeze`.
- **L1.** `loc_lint --strict`: 2433 keys, 0 missing, 0 duplicate, 0 unused. A spelling pass over every English cell (pyspellchecker, lowercase words) found only intentional words (Indian terms, British spelling). Two skill names used American spelling; they are now *Specialised Transport* and *Logistics Optimisation* (IDs unchanged). Metadata was already lint-enforced (context and tone on every row, a character speaker on every spoken row).
- **L2.** Columns: `keys,en,hi,_context_note,_speaker,_tone,_max_length,_translator_note,_hi_src` (MasterText) and `keys,en,hi,_context_note,_max_length,_translator_note,_hi_src` (WorldText). `_hi_src` is a short SHA-1 of the English the Hindi came from; `upsert_rows.py` never touches either Hindi column, so a later English change shows up as "stale" in the lint. New row: `SET_LANGUAGE_NAME_HI` (हिन्दी, an autonym).
- **L3.** 2520 keys translated in 22 batches (b01–b22; commits `c1544b7`, `c8f2f94`, `6523ed3`, `b61310e`, then fixes in `fbc8dc9` and `af8d3a7`). Glossary and style guide grew with the work. Driver names: 87 `NAME_*` rows (one per first name or surname); the save keeps the Latin name and the UI calls `LocaleService.person_name()`.
- **L4.** `hindi.py status` 2520/2520, 0 stale. Hindi modes in the overflow detector (16/16) and screen crawler (16/16); `test_locale_settings` 21/21; `test_hindi_playthrough` plays all three endings in Hindi with 0 problems and 0 missing keys, and the sim state hash is identical in English and Hindi. A Noto Sans Math arrows subset fills the `→` gap in both Noto fonts (`e9dd471`).
- **L5.** `tools/loc/hindi_shaping.py` shapes every Hindi string with HarfBuzz through the game's font chain: 0 `.notdef`, 0 dotted circles (gate step; CI installs `tools/loc/requirements.txt`). `test_typography` 4/4: the advanced text server with ICU line breaking, every conjunct fixture shapes without `.notdef`, and wrapped Hindi is never clipped; `test_locale_settings` checks Devanagari line spacing and font coverage of every character. `locale/include_text_server_data` set so exports ship the ICU break data (`758d8c3`).
- **L6.** `docs/localization/hindi-review.csv` (2520 rows, UTF-8 with BOM, opens in Excel) and `docs/localization/hindi-review-guide.md`. Three same-Hindi pairs made distinct; the rest are listed for you in the guide §4. `loc_lint` now also checks Hindi length against `_max_length` in grapheme clusters (`fbc8dc9`).
- **L7.** World signs and painted driver names re-resolve on a live language switch (`LocLabel3D`, `3d52924`). Four player-addressed lines rewritten without masculine verb endings (`af8d3a7`). Audit: `docs/localization/localization-audit.md`. Report: `docs/stage-l/stage-l-report.md`.
