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
| L3 | 6 | Translate every key (glossary, style guide) | In progress |
| L4 | 9, 11 | 100 % coverage; switch EN ↔ HI on every screen and flow in tests (crawler, overflow detector, career screens in Hindi) | |
| L5 | 12 | Typography QA: glyph coverage of every Hindi string through the font chain; shaped renders of sample screens' strings; clipping and overflow at the four test resolutions | |
| L6 | 8 | Review pack for the user (`hindi.py export-review`, review guide) | |
| L7 | 13 | Audit report `docs/localization/localization-audit.md`; stage report; gate; PR | |

## Log

- **L1.** `loc_lint --strict`: 2433 keys, 0 missing, 0 duplicate, 0 unused. A spelling pass over every English cell (pyspellchecker, lowercase words) found only intentional words (Indian terms, British spelling). Two skill names used American spelling; they are now *Specialised Transport* and *Logistics Optimisation* (IDs unchanged). Metadata was already lint-enforced (context and tone on every row, a character speaker on every spoken row).
- **L2.** Columns: `keys,en,hi,_context_note,_speaker,_tone,_max_length,_translator_note,_hi_src` (MasterText) and `keys,en,hi,_context_note,_max_length,_translator_note,_hi_src` (WorldText). `_hi_src` is a short SHA-1 of the English the Hindi came from; `upsert_rows.py` never touches either Hindi column, so a later English change shows up as "stale" in the lint. New row: `SET_LANGUAGE_NAME_HI` (हिन्दी, an autonym).
