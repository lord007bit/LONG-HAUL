# Stage L Report: English + Hindi Localization

**Date:** 2026-11-29. **Engine:** Godot 4.7.2-stable. **Branch:** `arena/930926a0-long-haul`. Stage 6 and its follow-ups are in PR #9. Stage L is on the same branch, in the PR named in §8.
**Status:** approved by you (merged in PR #11). Your Hindi review (step 8) is imported (§9). **Step 8 and D-9 are complete: signed off by the project owner** (D-9 on 2026-12-01, §6). Stage L is final.

Labels follow the Stage 0 convention:
- **Impl** means the thing exists in code.
- **Test** means an automated check proves it.

Everything ran **headless**, in a sandbox with no GPU, display or audio device. Hindi rendering was checked by HarfBuzz shaping and Godot layout tests, not by eye (§7).

Plan and per-package log: `docs/stage-l/stage-l-plan.md`. Full audit (step 13): **`docs/localization/localization-audit.md`**.

---

## 1. Verification summary

Running `GODOT=<4.7.2 binary> HB_PYTHON=.venv/bin/python tools/test.sh` on the final code (`ae316ca`) gave **exit 0, "ALL CHECKS PASSED"**. GUT: **562 tests, 562 passed, 54,970 asserts** (Stage 6 follow-up: 541). `compile_all` 263 scripts, 0 failed. Every other lint 0. Asset validator 34/34. Envelope bench 23/23. Smoke run clean, with no leaks.

| Check | Result |
|---|---|
| Hindi coverage | **2,520 / 2,520 keys (100 %)**, 0 stale, 0 missing |
| `loc_lint --strict` | 2,521 keys defined, 2,516 referenced, **0 errors / 0 warnings**, including the new Hindi rules (placeholders, BBCode, no stray English, Devanagari present, `_max_length` in grapheme clusters, `_hi_src` freshness) |
| `hindi_shaping` (HarfBuzz) | 2,520 strings plus 9 stress lines, **0 `.notdef`, 0 dotted circles** |
| `hardcoded_lint` | 0 |
| Overflow detector in Hindi | 16 screen groups × 4 resolutions, 0 findings |
| Screen crawl in Hindi | Every screen, journal tab and business tab: 0 missing keys, 0 English words, 0 unresolved placeholders |
| Hindi playthroughs | Merge, independent and Patil endings complete in Hindi, 0 problems; the sim state hash matches English |
| Live switch | en → hi → en on menus, HUD, world signs and painted fleet names, without restarting or rebuilding |

## 2. Deliverables

| Deliverable | Where | Label |
|---|---|---|
| `hi` column for every key, with `_hi_src` freshness hashes | `game/Data/Localization/MasterText.csv`, `WorldText.csv` | Impl + Test |
| English freeze | Commit `6305330`, tag `stage-l-english-freeze` | Impl |
| Glossary and style guide | `docs/localization/glossary.md`, `style-guide.md` | Doc |
| Hindi lint rules | `tools/loc/loc_lint.py` `check_hindi` | Impl + Test (gate) |
| Translation workflow | `tools/loc/hindi.py` (`apply`, `status`, `todo`, `export-review`, `import-review`) | Impl |
| Hindi in Settings, persisted; OS-language default | `LocaleService`, `SettingsScreen` | Impl + Test |
| Devanagari font chain and line spacing | `theme_factory.gd`; Noto Sans Devanagari; Noto Sans Math arrows subset (`THIRD_PARTY.md`) | Impl + Test |
| Driver names in Devanagari | 87 `NAME_*` rows; `LocaleService.person_name()` at every name display | Impl + Test |
| 3D world text follows the language live | `game/Game/World/loc_label_3d.gd` | Impl + Test |
| Shaping check | `tools/loc/hindi_shaping.py` (gate and CI) | Impl + Test |
| Hindi tests | `test_locale_settings` (21), `test_typography` (4), `test_hindi_playthrough` (4), Hindi modes in `test_layout_overflow` and `test_screens_crawler`, `test_sign_text` (+2) | Test |
| **Review pack for you** | `docs/localization/hindi-review.csv` and `hindi-review-guide.md` | Doc |
| Audit report | `docs/localization/localization-audit.md` | Doc |

## 3. Key decisions taken in this stage

- **Register.** आप with -एँ imperatives for the player in the UI; तुम from elders, and (your review decision) from Patil Seth and Inspector More; business contacts and other officials use आप. Character voices kept (Kulwant's पुत्तर, Datta's बाळा, Anwar's अपुन / नक्को, Mehta's केम छो, Ramesh's नमस्कारा). Trucker Hinglish where it is what drivers say (लोड, डीज़ल, परमिट, टोल, चालान, ईएमआई).
- **Protagonist voice (changed in your review).** The translation first kept every line by or to the player gender-neutral. In step 8 you switched story dialogue, phone messages and narrative choices to natural masculine Hindi; UI buttons, tutorials, errors and achievements keep polite imperatives (style guide §3).
- **Marathi ळ (changed in your review).** Kept in Maharashtra place names, Marathi surnames and cultural words that have it (तुळजापूर, चिपळूण, लोणावळा, काळे, कांबळे, पुरणपोळी …), with the Hindi गाँव suffix (glossary, style guide §5).
- **Western digits** in Hindi, as you asked. Plates stay in Latin script.
- **Driver names.** Saved in Latin script and shown in Devanagari through per-name-part rows. The simulation never sees the display language (tested by the state hash).
- **Overdraft and pace (your Stage 6 question §13).** You left this to me. I kept the shipped numbers (limit 20 % of annualised 30-day turnover, ₹50k floor, ₹50 lakh cap, 14 % APR, +400 bp over the limit, 7 grace days, then a 12-month working-capital loan at +300 bp). Reasons are in `business-economy.md` §11. In short: every ending finishes on every seed tried, in 59–116 game hours, and the slower pace comes from a company having to pay its overdraft down before it grows. That is the behaviour the credit line was meant to create.

## 4. Defects found and fixed during the stage

| Defect | Fix |
|---|---|
| `→` missing from both Noto fonts (route and before/after strings showed a box) | Noto Sans Math subset for U+2190–21FF as the last fallback |
| Driver names stayed Latin in Hindi | `NAME_*` rows and `person_name()` at five display sites |
| Road signs, yard fascias, name boards and painted fleet names stayed in the old language after a switch until their tile rebuilt | `LocLabel3D` re-resolves on Godot's translation-changed notification |
| Three different English terms shared one Hindi word (Reliable/Trustworthy, Mentor/Ustad, the CH2 title/the truck's name) | Distinct Hindi; the remaining pairs are listed for you |
| Four lines addressed the player with a masculine verb | Rewritten neutrally (the policy later changed in your review, §9) |
| Exported builds would not ship the ICU line-break data and would fall back to simpler line-breaking rules | `locale/include_text_server_data = true` |

## 5. What I did and what is yours

**Done by me:** steps 1–7 and 9–13. That covers the audit, the English pass, the freeze, all 2,520 translations, the lint rules, the Godot setup, the switching tests on every screen, typography QA, the review pack and this report.

**Yours:**
1. ~~**Step 8, the native-speaker review.**~~ **Done** on 2026-11-29: 235 lines corrected and imported, plus 9 port lines you approved afterwards (§9).
2. ~~**D-9, regional reviewers.**~~ **Complete:** signed off by you on 2026-12-01; no separate reviewers needed (§6).
3. ~~**Approve Stage L**, then trigger Stage 7.~~ Done.

## 6. Cultural review (D-9): complete, signed off by the project owner

You audited all four D-9 categories line by line during your full review of the 2,520-string sheet: Marathi touches (`char.datta`, `char.sunanda`, `WORLD_RADIO_SAHYADRI_LOK_*`): 55 rows, 12 edited, 43 approved. Dakhni voice (`char.anwar`, `WORLD_RADIO_DAKKHAN_EXPRESS_*`): 23 rows, 4 edited, 19 approved. Wari and Tuljapur Navratri (`*_WARI_*`, `*_YATRA_*`, `EVT_NAVRATRI_*`): 17 rows, 7 edited, 10 approved. Kannada and Punjabi register (`char.ramesh`, `char.kulwant`): 36 rows, 5 edited, 31 approved. That makes 129 unique rows: 28 edited, 101 approved as-is. The 28 edits are part of the 235 already imported from `hindi-review.csv`. No separate regional reviewers are needed.

The four areas, for the record (all closed):
- **Marathi idiom:** Sunanda-tai's and Datta's Marathi touches and the Sahyadri Lok RJ lines (`char.sunanda`, `char.datta`, `WORLD_RADIO_SAHYADRI_LOK_*`): 55 rows, 12 edited.
- **Dakhni:** Anwar's voice and the Dakkhan Express lines (`char.anwar`, `WORLD_RADIO_DAKKHAN_EXPRESS_*`): 23 rows, 4 edited.
- **Pilgrimage portrayal:** the Wari side story and event, and the Tuljapur Navratri quest (`*_WARI_*`, `*_YATRA_*`, `EVT_NAVRATRI_*`): 17 rows, 7 edited.
- **Kannada and Punjabi touches:** Ramesh Gowda's greeting and Ustad-ji's register (`char.ramesh`, `char.kulwant`): 36 rows, 5 edited.

Separate from D-9, and not a reviewer item: `docs/reference/` still has no photo references (the sandbox cannot reach image hosts).

## 7. Not verified in the sandbox (needs your hardware)

- Hindi by eye at your resolution: matras touching the line above, wrapping in narrow columns, and the readability of world signs at a distance.
- The Hindi font on a real GPU at small sizes (the HUD).
- Switching language while driving, with world signs in view.

## 8. Gate, CI and pull request

**Final gate (`ae316ca`): exit 0, ALL CHECKS PASSED.**

| Step | Result |
|---|---|
| `loc_lint` | 2521 keys, 2516 referenced, 0 errors / 0 warnings |
| `hindi_shaping` | 2520 strings + 9 stress lines, 0 errors |
| `hardcoded_lint`, `boundary_lint`, `deprecated_api_lint`, `ui_scene_lint`, `verify_api_notes` | 0 findings each |
| `story_lint` | 70 quests, 70 dialogues, 43 story contracts, 9 world events, 0 errors |
| Asset validator | 34 assets, 0 failed |
| `compile_all` | 263 scripts, 0 failed |
| GUT | 562 / 562, 54,970 asserts |
| Envelope bench | 23 verdicts, 0 failed |
| Smoke: main scene, 300 frames | No errors, no leaks |

**Earlier gate runs in this stage failed, and each failure was fixed:**
- **`deprecated_api_lint` reported 3 findings.** The new label's `resolve` property shared a name with a deprecated engine method, the same trap as `VoiceLines.resolve()` in Stage 6. It was renamed `text_source`.
- **Two runs were stopped on purpose** because files changed while they ran. Each was restarted on a clean tree.

**Disclosed:** the GUT process prints `8 ObjectDB instances were leaked at exit` after all tests pass. The gate does not count this as a failure (only the smoke run is checked for leaks, and it is clean). Each Stage L test file run alone has no leak, so the warning comes from some combination of the 60 test scripts. I could not tie it to Stage L, and the Stage 6 CI logs that would show whether it was already there have expired. It is listed for Stage 7.

**Pull request:** PR #10 from `arena/930926a0-long-haul` to `main`. CI on `c3ea161` passed: push run `46446944454` and PR run `46446988134`. CI is a cold checkout with the official 4.7.2 binary, and it installs the HarfBuzz requirements, so the shaping step really runs there. PR #9 (Stage 6 follow-up) was merged, so this PR contains only the Stage L commits.

## 9. Step 8: your native-speaker review

Imported on 2026-11-29. Full record: audit §9.
- **Import:** 235 corrected lines (233 MasterText, 2 WorldText), 0 comments. All other rows approved as-is. Before writing, every correction was checked against every Hindi lint rule: 0 problems.
- **Follow-up, decided with you:**
  - `बंदरगाह` → `पोर्ट` in 9 lines, including your own DLG_CH03_JNPA_001, which you approved.
  - BIZ_LOAN_NO_OFFER keeps "वर्किंग कैपिटल" (plain noun, as in the English).
  - Cash flow stays कैश-फ़्लो.
  - The review guide, this report and the `NAME_*` translator notes were updated to your new rules.
- **Rules changed:** masculine protagonist in story; Patil Seth and Inspector More on तुम; Marathi ळ kept in Maharashtra names (60 strings, all shape cleanly); the term changes listed in audit §9.
- **Gate on the reviewed text:** `tools/test.sh` exit 0, "ALL CHECKS PASSED".
  - GUT 562/562 (54,970 asserts), including Hindi overflow 16/16, crawler 16/16, locale 21/21, typography 4/4 and the three Hindi endings (0 problems).
  - `loc_lint` 0/0, shaping 0 errors, every other lint 0, envelope bench 23/23, smoke clean.
  - The GUT exit warning from §8 (8 ObjectDB instances leaked) is still present, as before.
- **Environment note:** the sandbox was reset between sessions, so the Godot 4.7.2 binary was rebuilt from the pinned source tag with `tools/godot/build_godot.sh` before this run. No repository files were lost; the working tree matched `fef2727` exactly.

## How to reproduce

    .venv/bin/python tools/loc/hindi.py status
    .venv/bin/python tools/loc/loc_lint.py --strict
    .venv/bin/python tools/loc/hindi_shaping.py
    GODOT=<4.7.2 binary> HB_PYTHON=.venv/bin/python bash tools/test.sh
