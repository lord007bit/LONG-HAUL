# Stage 7 Report: Integration & Validation (final QA)

**Date:** 2026-12-01. **Engine:** Godot 4.7.2-stable (built from the pinned source in the sandbox; CI uses the official binaries). **Branch:** `arena/930926a0-long-haul`. **Version:** `0.7.0-rc1`.
**Status:** release-candidate code is complete, the gate is green, and the exported builds pass the release flow on Linux and Windows. The Windows export's CI smoke also caught an intermittent **crash on leaving the road**. It was traced to a freed engine-audio stream and fixed (S7-W1, §2 and §7). The synthesised engine sounds are **waived for this release by you** (2026-12-01, §5). D-9 is **complete and signed off by you** (§9). One acceptance item is still open, and you will do it later: numbers from the benchmark route on your Minimum and Recommended machines (D-4, §4).

Labels follow `docs/qa/testing-strategy.md` §1:
- **Implementation:** Fully implemented / Partially implemented / Prototype / Placeholder / Not implemented.
- **Verification:** Tested–passed (with test IDs) / Not tested / Failed.

Everything here ran **headless** in a sandbox with no GPU, display, audio device, gamepad or wheel. Performance claims are therefore limited to what §4 says.

Plan and per-package log: `docs/stage-7/stage-7-plan.md`.

---

## 1. Verification summary

`GODOT=<4.7.2> HB_PYTHON=.venv/bin/python tools/test.sh` on the final code: **exit 0, "ALL CHECKS PASSED"**.

| Check | Result |
|---|---|
| GUT | **596 tests, 596 passed, 55,695 asserts**, 64 scripts (Stage L: 562 / 54,970). Re-run after the S7-W1 fix: gate exit 0 |
| `compile_all` (warnings as errors) | 272 scripts, 0 failed |
| Lints | `loc_lint --strict` 2,550 keys, 0 errors / 0 warnings; `hardcoded_lint` 0; `story_lint` 0; `boundary_lint` 0; `deprecated_api_lint` 0 (467 deprecated members known); `ui_scene_lint` 69 scenes, 0 (self-test 7/7); `verify_api_notes` 0 |
| Hindi | 2,549 / 2,549 strings shaped by HarfBuzz, 0 errors; 29 new Stage 7 strings reviewed by you on 2026-12-01 (10 edited, 19 approved; §8) |
| Assets | `validate_asset` 34/34 plus its negative tests; import logs clean |
| Licence audit (new) | `release_audit`: **0 licence errors**, 11 placeholders (§5) |
| Envelope bench | 23 verdicts, 0 failed |
| Smoke (main scene, 300 frames) | clean, **no leaks** |
| Release flow (new) | `RELEASE_SMOKE OK`: new career → open world → pause → save → exit → Continue (same state hash) → Credits → quit; **no leaks** |
| Leak check (new) | The gate now fails on any "ObjectDB instances leaked" or "resources still in use" in the GUT, smoke and release logs. All three are clean |
| Exports (CI, new) | Linux and Windows release exports built with the official 4.7.2 templates. **Each export runs the release smoke on its own OS:** Linux and Windows passed. Windows runs the smoke 5 times per job; its intermittent crash S7-W1 is fixed (§2, §7) |

## 2. Defects found and fixed in Stage 7

| ID | Severity | Defect | Fix and evidence |
|---|---|---|---|
| **S7-G1** | **S1** (data loss) | **Careers were never saved in the real game.** Only a unit test called `SaveService.save_world`. There was no autosave, manual save or quit save; Continue and Load were always disabled; Esc on the road went straight to the menu | Each career gets its own folder (`career-N`). Autosave runs on new career, every screen change, every 5 real minutes on the road, each game day, Quit and window close. New **pause menu**: Resume, Save game, Settings, Save and exit, Save and quit. Continue and Load list careers by name. Tests: `test_app_root_saves.gd` (7), plus additions to `test_open_world.gd` and `test_save_service.gd`; the release smoke checks the whole flow |
| S7-G2 | S3 | The "8 ObjectDB instances leaked at exit" warning (carried since Stage 3). An instrumented engine build traced it to **`ResourceLoader::LoadToken`s**: threaded loads with sub-threads leave one token per shared dependency of the world kit | `WorldKit` loads without sub-threads (load time unchanged, about 3.5 s headless). `WorldKit.finish_pending()` collects loads still in flight when the game quits during world loading |
| S7-G3 | S3 | Truck engine OGG playbacks leaked when quitting from the road ("Save and quit") or right after leaving it | Quit leaves the world, stops all audio, waits 0.2 s, then quits. Closing the window takes the same path (`auto_accept_quit = false`), which also fixes the music leak on window close |
| S7-G4 | S3 | `emi_missed` notices formatted the allowed missed-EMI count as money | `limit` is a count there (`test_finance_notice_args.gd`) |
| S7-E1 | S2 | No colour-blind support (GDD §7) | Okabe–Ito status palette option (works with high contrast too); map patterns (§3) |
| S7-E2 | S3 | Menu narration read a settings control without its line, e.g. "80 %" with no "Music" | Narration reads the row caption plus the value or switch state ("Reduce camera motion: On") |
| S7-L1 | S3 | Pause menu 6 px too tall at 800×450 with 2× pseudo text; Access page too wide | Pause card scrolls; the preset dropdown sits under its label (`test_layout_overflow.gd::test_settings_tabs_fit`, `test_pause_menu_fits`) |
| **S7-W1** | **S1** (crash) | **Intermittent crash (access violation) on leaving the road**, seen only in the Windows export's CI smoke (2 crashes in 34 runs). Godot's `AudioStreamGeneratorPlayback` keeps a *raw pointer* to its `AudioStreamGenerator`. When the truck was freed, its player asked the audio server to stop the playback, then dropped the last reference, so the stream was freed at once. The audio thread then mixed the fading playback through the dangling pointer. The Linux heap hides this; the Windows heap faults | `TruckAudio` stops its player when it leaves the tree and keeps the generator in a small pool, reused by the next truck. `AppRoot._quit` calls `TruckAudio.settle_before_quit()`, which gives the audio thread 250 ms of wall-clock time, then releases the pool. Evidence: an instrumented engine build flagged every mix through a freed generator. **Before: 6 per release-smoke run** (38 in a 1,500-cycle stress script). **After: 0** in the smoke (5 of 5 runs), the stress script, and the whole gate (GUT 596/596). Test: `test_truck_audio_cockpit.gd::test_generator_stream_outlives_the_player_until_quit`. The engine was restored to the pristine build afterwards. Windows CI after the fix: 60 of 60 runs (§7) |
| S7-D1 | S2 (CI only) | A Windows release export has no console wrapper by default, so the CI smoke would have no output to read | `export_console_wrapper=2` |

## 3. Stage 7 deliverables

| Package | Impl | Test |
|---|---|---|
| **S7-A Baseline**: engine rebuilt from the pinned 4.7.2 source; full gate | Fully implemented | Tested–passed (§1) |
| **S7-B Audits**: `tools/audit/release_audit.py` (licences, provenance, placeholders) in the gate; `THIRD_PARTY.md` rewritten for the project's own assets; **Credits screen** (main menu → Credits) with the Godot MIT licence, the engine component licences and the Noto OFL texts; "no dead controls" crawler now covers Credits, Pause menu and every Settings tab | Fully implemented | Tested–passed: gate step, `test_screens_crawler.gd::test_credits`, `test_pause_menu`, `test_settings_tabs`; overflow tests for both screens |
| **S7-C Save migration**: `tools/save/make_golden_saves.sh` checks out the commit of each save version and writes a genuine v1–v5 save with that version's own code (72 game hours in, richest world each version supports), plus expected values | Fully implemented | Tested–passed: `test_golden_saves.gd` (3 tests, 145 asserts). All five migrate to v6; books balance; cash, trucks, game time and balances survive; the world keeps ticking; save→load round trip identical |
| **S7-D Exports** (D-2: Windows + Linux): `export_presets.cfg` (excludes `Tests/` and GUT, includes raw data and licence texts); `ReleaseSmoke` (`-- --release-smoke`, also checks the package contents); `.github/workflows/exports.yml` builds both with the official SHA512-verified templates and runs each export on its own OS | Fully implemented | Tested–passed on both OSes (runs `46579885449`, `46581109527`, `46581115516`); the intermittent Windows crash S7-W1 is fixed (§2) |
| **S7-E Accessibility** (GDD §7): new **Settings → Accessibility** tab | Fully implemented except where noted below | Tested–passed: `test_accessibility.gd` (10 tests), crawler and overflow on the tab |
| **S7-F Performance**: `BenchRoute` (`-- --bench-route --bench-tier=…`, `tools/bench_route.sh`). Pune → Solapur at 90 km/h along the lane through the real streamer, traffic, sky and HUD; **dusk to night (18:30 → 20:30), light rain, maximum congestion**. Reports average fps, 1 % and 0.1 % lows, worst frame, hitches over 50 ms, streaming and traffic cost, memory, and target met | Fully implemented | Headless smoke only: Tested–passed (it runs and reports). **Your hardware numbers: Not tested** (§4) |
| **S7-G Carried issues** | §2 | §2 |
| **S7-H** This report; PR | — | — |

**Accessibility, item by item:**

| GDD §7 item | Status |
|---|---|
| Full remapping | Present since Stage 1 (Settings → Controls) |
| Hold/toggle options | Tap-on/tap-off **handbrake** and **clutch**. Throttle and brake are analogue. The horn has no toggle on purpose: a latched horn would be a nuisance, and it can be remapped |
| Subtitles with speaker labels | Always on, in English and Hindi, every line (no recorded voice yet) |
| Colour-blind-safe palettes; route lines differ by pattern | **New.** Okabe–Ito status set (ok sky blue, warn yellow, error vermillion, info reddish purple). Map: expressways drawn as a double line, the active route dashed, side-story rings broken. Every status already pairs colour with a symbol |
| UI scale 75–200 % | Present |
| Reduce motion | **New**: steadier chase camera, no cab sway or roll |
| Menu text-to-speech | **New**: the OS voice for the current language reads the focused control and toasts. Silent where the OS has no voice. **Not heard in the sandbox (no audio device).** Logic tested |
| One-handed control presets | **New**: left-hand and right-hand keyboard layouts (gamepad unchanged) |
| Pause anywhere | **New** (pause menu) |
| High contrast | **New**: the HIGH_CONTRAST theme merged into the live theme |

## 4. Performance (acceptance item: your hardware)

| Machine | Target | Result |
|---|---|---|
| Your **Minimum** (iGPU, 1080p) | 30 fps average, 1 % low ≥ 24, tier low or medium | **Not tested (needs your machine)** |
| Your **Recommended** (GTX 1660 class, 1080p) | 60 fps average, 1 % low ≥ 45, tier high | **Not tested (needs your machine)** |
| Sandbox, headless (2-core Xeon, no GPU) | none (CPU side only) | Runs end to end: 0 hitches over 50 ms. Traffic about 1.5 ms per frame and streaming about 0.09 ms per frame on the CPU. The fps figure is meaningless without rendering |

**How to run it (about 8 minutes per run):**
```
GODOT=<your 4.7.2 editor> tools/bench_route.sh medium   # Minimum machine (also try: low)
GODOT=<your 4.7.2 editor> tools/bench_route.sh high     # Recommended machine
```
In an exported build: `LongHaul.exe -- --bench-route --bench-tier=high`. The JSON report is written to `user://bench/` and its path is printed (the wrapper copies it to `.test-out/bench_route.json`). Please send the JSON. If a target is missed, I'll document the deviation with a mitigation, as `performance-strategy.md` §6 item 7 requires.

**Soak:** the Stage 5 two-hour headless sim soak (`test_two_hour_soak_and_thirty_days`) still passes in the gate. A long rendered soak (memory over an hour of driving) is **Not tested**. The benchmark route (about 8 minutes, peak static memory in its report) is the closest check.

## 5. Placeholders and waivers

`release_audit` shows what still ships as a stand-in:

| Item | Severity | Status | What I need from you |
|---|---|---|---|
| **11 truck engine banks** are rendered by the project's own synthesiser, not recorded from real engines | **S2** (testing-strategy §8: a synth-only engine in the shipped build) | Placeholder, **waived** | **Waived by the project owner on 2026-12-01 ("engine sounds are fine for this release").** Recordings can replace them later with no code change: the game picks up `Assets/Audio/Trucks/<id>/engine.json` banks (guide: `docs/production/recorded-engine-sound-guide.md`) |
| Voice: 0 of 254 voiceable lines recorded | S3 (D-8 chose text-only with subtitles until voice production) | Not implemented (by decision) | Nothing for now. Lines play as text with speaker names |
| Greybox trucks | — | **0 left** | — |
| Screen-only workshop or dealer | — | **0 left**: all 4 yard roles have drive-in yards and buildings | — |

## 6. Final feature status (whole game)

| Feature | Implementation | Verification |
|---|---|---|
| Truck physics: custom `TruckBody`, Pacejka tyres with wet grip, leaf/parabolic/air suspension, air brakes with fade, retarders, exhaust brake, diff locks, lift axle | Fully implemented | Tested–passed: envelope bench 23/23, `test_fifth_wheel.gd`, vehicle unit suites. Feel on a real wheel or gamepad: Not tested |
| Trailers, fifth wheel, cargo shift and slosh, damage and wear | Fully implemented | Tested–passed (envelope slosh, jackknife, rollover verdicts; condition tests) |
| Roster: 11 trucks, 1.8–55 t, bodies, trailers | Fully implemented | Tested–passed (catalogue tests, all drivable verdicts) |
| Truck 3D models (exterior plus RHD interior) | Partially implemented: production models for all 11, but 4.7k–7.4k triangles against the GDD LOD0 target of 80–150k, and no decal-based truck art | Tested–passed (`validate_asset` 34/34). Visual quality: Not tested by eye |
| Engine sound | **Placeholder** (synthesised banks; §5) | Tested–passed (bank loading and mixing tests) |
| Open world: 130 places, 6 regions, road graph, authored macro relief (D-6 provisional), 1 km tile streaming on worker threads, floating origin, HLOD | Fully implemented (relief is authored, not DEM) | Tested–passed: `test_open_world.gd`, streaming suites, relief determinism check |
| Traffic AI (Indian mix, lane changes, overtaking, promoted company trucks) | Fully implemented | Tested–passed (`test_traffic_ai.gd`, `test_fleet_promotion.gd`) |
| Weather, monsoon, time of day, sky | Fully implemented | Tested–passed |
| Signage, POIs, tolls, dhabas, fuel, weighbridges | Fully implemented (dhabas, fuel and tolls use the Stage 2 kit, not hero set-pieces) | Tested–passed |
| World map, GPS routing, route panel | Fully implemented | Tested–passed (`test_routing_pois.gd`, `test_open_world.gd`) |
| Drive-in yards (workshop, dealer, depot, freight) with Tier-A buildings | Fully implemented | Tested–passed (`test_yards.gd`, `test_career_drive.gd`) |
| Career: contracts, job board, negotiation, fuel, tolls, rest and fatigue, skills, progression, DIY repairs | Fully implemented | Tested–passed; balance v1 PASS (Stage 4–6) |
| Fleet economy: dealer (new and used), finance, garage, workshop, upgrades | Fully implemented | Tested–passed (`test_fleet_screens.gd`, fleet suites) |
| Business: company, drivers, dispatch, depots, loans and the loan picker, insurance, tax, overdraft | Fully implemented | Tested–passed (business suites; 500-truck benchmark; parity tests) |
| Story campaign: 6 chapters, 70 quests, 3 endings, phone, journal, world events | Fully implemented (text only) | Tested–passed: `test_campaign_autopilot` reaches every ending; probe hours merge 96.1, independent 58.7, Patil 92.1 |
| **Save and load** | **Fully implemented (Stage 7 fix)**: autosave, manual save, pause menu, Continue, Load, v1–v6 migration | Tested–passed (§2, §3) |
| Localization English + Hindi, live switch | Fully implemented. **D-9 complete, signed off by you** (§9) | Tested–passed (Stage L suites and lints) |
| Photo mode | Fully implemented | Tested–passed |
| Settings: language, UI scale, graphics tiers, audio buses, remapping | Fully implemented | Tested–passed (`test_locale_settings.gd`, crawler) |
| Accessibility | Fully implemented (§3 table); TTS depends on OS voices | Tested–passed (logic); TTS audio: Not tested |
| Pause anywhere | Fully implemented | Tested–passed |
| Credits and licences | Fully implemented | Tested–passed |
| Gamepad | Partially implemented: every action has default gamepad bindings; no rumble | Not tested on a device |
| Steering wheel and force feedback | Not implemented | — |
| Packaged exports, Windows + Linux | Fully implemented | Tested–passed headless on Linux and Windows CI runners; with a display: Not tested |
| Performance on your hardware | Benchmark implemented | **Not tested (D-4)** |

**Known issues still open:**
- **S2, waived by you:** synthesised engine banks (§5).
- **S3:**
  - Truck models are below the GDD triangle target, and there is no decal truck art. *(Fixed in Stage 8 C: see [stage-8-report.md](../stage-8/stage-8-report.md).)*
  - Hero set-pieces (story-location interiors, unique dhaba, fuel and toll buildings) are not built. *(Stage 8 D: five story landmarks plus unique dhaba, fuel and toll buildings are built. Story locations are exteriors; the game has no on-foot mode to enter them.)*
  - Wheel and force feedback are not implemented.
  - Vidarbha level-1 boards are thin early on: fixed in Stage 6 A3 (every town has ≥ 2 takeable loads), kept on watch.
  - Fleet maintenance share is low-ish (10.8–11.6 %).
- **S4:** the Stage 3 cockpit seat and dashboard are simple shapes inside the production cab.

## 7. Exports and CI

- **`tests` workflow** (full gate on Linux).
- **`exports` workflow:** builds both presets and runs the Linux export with `--release-smoke`, then the Windows export on `windows-latest` with `--release-smoke`.
  - Push run `46579885449`: the Linux export and the **Windows export both passed** the release smoke.
  - The first attempt died in the download step on a transient GitHub error; the rerun passed. Downloads now retry on HTTP errors.
  - The Windows job now runs the exported smoke **5 times**. The smoke prints a marker before each step, and CI publishes the key lines as annotations, which can be read through the API without the log.

**S7-W1: how the Windows smoke found the crash**
- **First crash:** PR run `46580720226` exited with `0xC0000005` (access violation) between `open world playing` and `continue reloaded`. Godot's crash handler printed nothing, because it only covers the main thread.
- **Step markers added:** they placed the next crash (push run `46582672556`, 1 of 5 runs) after `step: exit to menu`, which is the world teardown. Fault plus silence pointed to another thread; the engine audio is the only thing in that teardown that runs on one.
- **Root cause and fix:** see §2.
- **Windows after the fix:** **60 of 60 runs passed**, in runs `46588191683` and `46588198031`, each with 6 attempts × 5 runs. Before the fix, 2 of 34 crashed. If the exported build ever closes by itself on your machine, please tell me what you were doing.

- **What CI cannot check:** the exported game with a real display, GPU and audio. Please launch `long-haul-windows` and `long-haul-linux` (artifacts of the `exports` run) once on your machines. Start a career, drive a minute, press Esc → Save and quit, relaunch → Continue.

## 8. Strings for your review (29 Hindi drafts)

**Reviewed by the project owner on 2026-12-01.** All 29 strings were reviewed:
- **19 approved as drafted.**
- **10 edited:**
  - `UI_PAUSE_AUTOSAVE_NOTE`, `ERR_SAVE_FAILED`, `UI_MAIN_CREDITS`, `CRD_TITLE`, `CRD_ABOUT`
  - `SET_TAB_ACCESS`, `SET_ACCESS_COLOUR_BLIND`, `SET_ACCESS_TOGGLE_HANDBRAKE`, `SET_PRESET_DEFAULT`, `SET_ACCESS_NOTE`
  - Your handbrake wording matched the draft, so that cell did not change.
- **Where the edits are:** applied word for word in `tools/loc/rows/stage7_save.py` and `MasterText.csv`.
- **Checks:**
  - `loc_lint --strict`, `hindi_shaping` and `hardcoded_lint` show 0 findings.
  - Every string is within `_max_length` (visible clusters): `CRD_ABOUT` 143/260, `SET_ACCESS_NOTE` 136/220.
  - The Hindi tests pass: `test_layout_overflow`, `test_screens_crawler`, `test_hindi_playthrough`, `test_accessibility` and `test_locale_settings`.

The table below keeps the original drafts for the record.

Source: `tools/loc/rows/stage7_save.py`. They follow the glossary and style guide (neutral polite UI imperatives, Western digits, पॉज़ / सेव). As with Stage L, I will not change your edits without asking.

| Key | English | Hindi draft |
|---|---|---|
| `UI_CAREER_NAME` | Career {n} | करियर {n} |
| `UI_PAUSE_TITLE` | Paused | पॉज़ |
| `UI_PAUSE_RESUME` | Resume | जारी रखें |
| `UI_PAUSE_SAVE` | Save game | गेम सेव करें |
| `UI_PAUSE_EXIT_MENU` | Save and exit to menu | सेव करके मेन्यू पर जाएँ |
| `UI_PAUSE_QUIT` | Save and quit | सेव करके बाहर निकलें |
| `UI_PAUSE_AUTOSAVE_NOTE` | Your career is also saved automatically: when you leave the road, every few minutes while driving, each new day and when you quit. | आपका करियर अपने-आप भी सेव होता है: सड़क छोड़ने पर, ड्राइव के दौरान हर कुछ मिनट में, हर नए दिन और बाहर निकलने पर। |
| `UI_PAUSE_NOT_SAVED` | This test drive is not saved. | यह टेस्ट ड्राइव सेव नहीं होती। |
| `HUD_GAME_SAVED` | Game saved | गेम सेव हो गया |
| `ERR_SAVE_FAILED` | The game could not be saved | गेम सेव नहीं हो सका |
| `UI_MAIN_CREDITS` | Credits | क्रेडिट |
| `CRD_TITLE` | Credits and licences | क्रेडिट और लाइसेंस |
| `CRD_ABOUT` | Made by the LONG HAUL project. The trucks, buildings, engine sounds, music and roads are original work, made with the project's own tools. Built with the Godot Engine. Text is set in Noto Sans and Noto Sans Devanagari. | LONG HAUL प्रोजेक्ट ने बनाया। ट्रक, इमारतें, इंजन की आवाज़ें, संगीत और सड़कें मौलिक काम हैं, जो प्रोजेक्ट के अपने टूल से बने हैं। गोडो इंजन पर बना। अक्षर नोटो सैंस और नोटो सैंस देवनागरी फ़ॉन्ट में हैं। |
| `CRD_LICENCES` | Licences | लाइसेंस |
| `CRD_LICENCES_HINT` | The licence texts of the engine, its components and the fonts, in their original language. | इंजन, उसके हिस्सों और फ़ॉन्ट के लाइसेंस, उनकी मूल भाषा में। |
| `SET_TAB_ACCESS` | Accessibility | सुलभता |
| `SET_ACCESS_HIGH_CONTRAST` | High-contrast colours | हाई-कंट्रास्ट रंग |
| `SET_ACCESS_COLOUR_BLIND` | Colour-blind-safe colours | कलर-ब्लाइंड के लिए सुरक्षित रंग |
| `SET_ACCESS_REDUCE_MOTION` | Reduce camera motion | कैमरे की हलचल कम करें |
| `SET_ACCESS_MENU_NARRATION` | Read menus aloud | मेन्यू पढ़कर सुनाएँ |
| `SET_ACCESS_TOGGLE_HANDBRAKE` | Handbrake: tap on, tap off | हैंडब्रेक: एक टैप से लगाएँ, अगले से हटाएँ |
| `SET_ACCESS_TOGGLE_CLUTCH` | Clutch: tap down, tap up | क्लच: एक टैप से दबाएँ, अगले से छोड़ें |
| `SET_ACCESS_CONTROLS_PRESET` | Keyboard layout | कीबोर्ड लेआउट |
| `SET_PRESET_DEFAULT` | Standard (both hands) | सामान्य (दोनों हाथ) |
| `SET_PRESET_LEFT_HAND` | Left hand only | सिर्फ़ बायाँ हाथ |
| `SET_PRESET_RIGHT_HAND` | Right hand only (arrow keys) | सिर्फ़ दायाँ हाथ (ऐरो कीज़) |
| `SET_ACCESS_NOTE` | Subtitles are always on: every spoken line is shown as text with the speaker's name. Status colours always come with a symbol. Changing the keyboard layout replaces your own key bindings. | सबटाइटल हमेशा चालू रहते हैं: हर बोली गई लाइन बोलने वाले के नाम के साथ लिखी दिखती है। स्टेटस के रंगों के साथ हमेशा एक निशान भी होता है। कीबोर्ड लेआउट बदलने पर आपकी अपनी की-बाइंडिंग बदल जाती है। |
| `UI_COMMON_ON` | On (spoken by narration) | चालू |
| `UI_COMMON_OFF` | Off (spoken by narration) | बंद |

## 9. D-9 regional and cultural review: complete

**Signed off by the project owner on 2026-12-01.** You audited all 129 rows in the four areas line by line during your full Hindi review:
- Marathi: 55 rows, 12 edited.
- Dakhni: 23 rows, 4 edited.
- Wari and Tuljapur: 17 rows, 7 edited.
- Kannada and Punjabi: 36 rows, 5 edited.

The 28 edits were already imported with the 235. No separate regional reviewers are needed. Details: `docs/localization/localization-audit.md` §9.

Separate from D-9: `docs/reference/` has no photo references (the sandbox cannot reach image hosts).

## 10. Gate, CI and pull request

- Gate: §1 (exit 0 on the merged branch, which includes `main` up to PR #11).
- CI on the final code commit `9157f13`: `tests` passed (push `46588191849`, PR `46588197963`). `exports` passed (push `46588191683`, PR `46588198031`); the Windows release smoke passed 60 of 60 runs.
- Pull request: [#12](https://github.com/lord007bit/LONG-HAUL/pull/12) into `main`.

## How to reproduce

```
GODOT=<4.7.2> HB_PYTHON=.venv/bin/python tools/test.sh           # full gate
GODOT=<4.7.2> tools/save/make_golden_saves.sh                     # regenerate golden saves v1-v5
<godot> --path game -- --release-smoke                            # release flow
GODOT=<4.7.2> tools/bench_route.sh high                           # benchmark route (your hardware)
python3 tools/audit/release_audit.py [--strict]                   # licences and placeholders
```
