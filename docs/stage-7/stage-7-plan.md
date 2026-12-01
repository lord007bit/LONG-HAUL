# Stage 7 plan: Integration & Validation (final QA)

**Trigger:** the user, 2026-11-29: "Proceed to stage 7 now". Stage L is approved; only the regional review (below) is moved to after Stage 7.
**Definition:** `docs/stage-0/stage-0-report.md` §10 (Stage 7), `docs/qa/testing-strategy.md` §7–§8, `docs/technical/performance-strategy.md` §6.
**Acceptance:** zero S1/S2 bugs (or user waivers); performance targets met on measured hardware (or deviations documented); exports run on the target OSes; a final honest feature-status report.

## Reminder owed to the user when Stage 7 finishes

> **Closed 2026-12-01:** the user signed D-9 off (129 rows already audited in the full review; no separate reviewers). Do not ask for regional reviewers again. Original note:
>
> **D-9 regional reviewers.** The user asked (2026-11-29) to be reminded after Stage 7 to do the regional review work:
> - Marathi (Sunanda-tai, Datta, the Sahyadri Lok RJ);
> - Dakhni (Anwar, Dakkhan Express);
> - the Wari and Tuljapur scenes;
> - the Kannada and Punjabi touches (Ramesh Gowda, Ustad-ji);
> - photo references for the visual library.
>
> Rows to filter are in `docs/localization/hindi-review-guide.md` §6, and open points in `docs/stage-6/cultural-self-review.md`. **The Stage 7 report and the final message must carry this reminder.**

## Packages

| # | Work | Status |
|---|---|---|
| S7-A | Baseline: rebuild the pinned engine; full gate on the starting code | Done: gate exit 0 |
| S7-B | Automated audits in the gate: engine version check, licence audit (`THIRD_PARTY.md` vs the files), placeholder check (no greybox truck, screen-only workshop/dealer or synth-only engine), "no dead controls" crawler on every screen, asset import log scan | Done |
| S7-C | Save migration: golden saves v1–v5 written by each version's own code (git history), loaded and migrated to v6 in tests | Done: v1–v5 → v6 |
| S7-D | Exports (D-2: Windows + Linux, the Stage 0 recommendation): `export_presets.cfg`, tests/tools/dev gallery excluded from release, CI export job with the official 4.7.2 templates, exported builds run headless on Linux and Windows runners | Done; Linux and Windows export smokes passed in CI |
| S7-E | Accessibility audit against GDD §7 and closing the gaps that can be closed | Done (horn toggle declined, see log) |
| S7-F | Performance and soak: the benchmark route (Pune → Solapur, dusk to night, light rain, dense traffic, JSON report) for the user's machines; headless soak for memory growth; sandbox CPU numbers | Benchmark done; your hardware numbers pending (D-4) |
| S7-G | Known issues carried from earlier stages (`emi_missed` money wrap, GUT ObjectDB leak at exit, music leak on window close, open decisions) | Done (G1–G4 in the report) |
| S7-H | Final report `docs/stage-7/stage-7-report.md`: feature-status table with honesty labels, known issues with severity, waivers, the user-hardware checklist, the D-9 reminder; gate; PR | Report written; PR |

## Log

- **S7-G1 (S1, fixed): careers were never saved in the real game.** `SaveService.save_world` was called only by its unit test. Nothing in the game saved: no autosave, no manual save, no save on quit. Continue and Load were therefore always disabled for players. Esc on the road went straight to the main menu, and there was no pause menu.
  - **Fix:** `SimHost.career_id` plus `SaveService.next_career_id()` (`career-N`) give each career a folder. AppRoot saves a career at its start, on every screen change and when leaving the road, every 5 real minutes on the road, each new game day, on Quit and on window close. `save_active()` stores the reason and `saved_unix`, and `latest_career()` uses them for Continue.
  - **Pause menu:** `PauseMenu` (`UI/Screens/pause_menu.tscn`, "pause anywhere") offers Resume, Save game, Settings, Save and exit to menu, and Save and quit. It pauses the tree, so the sim clock stops too. Back from a screen opened on the road drives on.
  - **Main menu:** the load list says "Career N". The dev entries (Gallery, Ledger, Verification) are hidden outside debug builds, and the release Garage needs an active career.
  - **Tests:** `Tests/Integration/test_app_root_saves.gd` (new), plus additions to `test_open_world.gd` and `test_save_service.gd`.
  - **Strings:** 10 new strings in `tools/loc/rows/stage7_save.py`. Their Hindi is a draft for the user's review.
- **S7-B (licences, credits, placeholders):** `tools/audit/release_audit.py` lists every shipped asset with its source. It finds 0 licence errors. All assets are made by the project: 34 GLBs exported from Blender, 30 palette PNGs, 145 engine OGGs and 7 music OGGs (all synthesised), and authored world data. The Noto fonts ship with their OFL texts. `THIRD_PARTY.md` now describes the project's own assets. A new Credits screen (main menu → Credits) shows the Godot MIT licence, the licences of the engine's components and the font licences. The audit runs in `tools/test.sh`; `--strict` turns placeholders into failures.
  - **Placeholders still in the game:** 11 truck engine banks are synth-only (S2: needs real recordings or a user waiver). There are 0 greybox trucks, all 4 yard roles have models, and 0 of 254 voice lines are recorded (the game shows text with subtitles instead).
- **S7-C (save migration):** `tools/save/make_golden_saves.sh` checks out the commit for each save version (v1–v5) with `git archive`. In each one it builds the richest world that version supports, runs it for 72 game hours, and writes `game/Tests/Fixtures/Saves/save_vN.lhsave.json` plus an `.expect.json` (cash, trucks, ledger balances, state hash). `test_golden_saves.gd` checks that every fixture loads into v6 through the migration chain, the books balance, the expected values survive, the world keeps ticking, and a save and reload round trip gives the same state.
- **S7-D (exports):** `export_presets.cfg` covers Windows and Linux (decision D-2). Exports leave out GUT and the tests. The version is `0.7.0-rc1`. `ReleaseSmoke` (`-- --release-smoke`) runs the real flow: new career, drive, pause, save, exit, Continue, Credits, delete, quit. It runs in `tools/test.sh`, and `.github/workflows/exports.yml` runs it against both exported builds.
- **S7-E (accessibility, GDD §7):** a new Settings → Accessibility tab with these options: high contrast, colour-blind-safe colours, reduce motion, read menus aloud (the OS text-to-speech reads the focused control and toasts), tap-on/tap-off handbrake and clutch, and one-handed keyboard layouts (left hand and right hand).
  - **Colour-blind safety:** the status colours switch to the Okabe–Ito set (ok sky blue, warn yellow, error vermillion, info reddish purple). This works with high contrast too. Map lines differ by pattern as well as colour: expressways are a double line, the active route is dashed, and side-story rings are broken. Every status already comes with a symbol.
  - **Horn:** there is no hold/toggle option. The horn is a momentary sound, a latched horn would be a nuisance, and it can be remapped like every other key.
  - **Subtitles:** always on, with speaker names.
  - **Tests:** `test_accessibility.gd`, plus every Settings tab in the crawler and overflow tests.
- **S7-F (performance):** `BenchRoute` (`-- --bench-route --bench-tier=…`, wrapped by `tools/bench_route.sh`) drives a throwaway career from Pune to Solapur at 90 km/h, along the lane, through the real streamer and traffic. It reports average fps, 1 % and 0.1 % lows, the worst frame, hitches over 50 ms, streaming and traffic time and memory, and whether the tier target was met. Real numbers need the user's Minimum and Recommended machines (decision D-4). The sandbox can only run a headless smoke of it.
- **S7-G (carried issues):** the `emi_missed` notice now passes `limit` as a count of missed EMIs, not as money (`test_finance_notice_args.gd`). Closing the window now goes through the game's own quit path: save, stop the music, then quit (`auto_accept_quit = false`). This removes the source of the Ogg playback leak at window close.
- **UI overflow and narration:** the pause menu now scrolls, `toggle_row` wraps, and the Access preset sits in a VBox (`test_layout_overflow`). Menu narration reads each row's caption with its value or On/Off state.
- **Quit audio:** quitting leaves the world first, stops all audio, waits 0.2 s (`QUIT_AUDIO_DRAIN_S`), then quits. Window close takes the same route.
- **ObjectDB leak at exit (S7-G2):** traced with an instrumented engine build to `ResourceLoader::LoadToken`s from sub-thread loads. `WorldKit.request()` now loads without sub-threads, and `WorldKit.finish_pending()` is called on quit and in `test_app_root_saves`. The engine binary was restored to the pristine build afterwards.
- **Gate:** `tools/test.sh` fails on "ObjectDB instances were leaked" or "resources still in use at exit" in the GUT, smoke and release-smoke logs.
- **Bench wrapper:** report path parsed with `sed` (the user-data folder name contains spaces).
- **Bench conditions:** the route now runs 18:30 → 20:30 game time, in `rain` in every region, with every corridor's congestion at `CONGESTION_MAX`. The JSON report has a `conditions` block. This matches performance-strategy §5: dusk into night, rain, dense traffic.
- **Windows export:** `debug/export_console_wrapper=2`, so the release package has `LongHaul.console.exe` for the CI smoke's stdout.
- **CI:** one transient download failure (curl 22) in the exports run; downloads now use `--retry 5 --retry-all-errors`.
- **Hindi drafts:** `SET_ACCESS_TOGGLE_HANDBRAKE`/`_CLUTCH` redrafted to say tap-to-latch ("एक टैप से लगाएँ, अगले से हटाएँ"). These were my drafts, still awaiting your review.
- **S7-W1 (S1, fixed):** the Windows export crashed now and then (`0xC0000005`). Step markers put it in the world teardown on "exit to menu". Cause: the truck's `AudioStreamGenerator` was freed with its player while the audio thread still mixed the stopped playback, which keeps only a raw pointer to the generator. Fix: `TruckAudio` stops the player on exit and pools the generator; `AppRoot._quit` → `TruckAudio.settle_before_quit()` waits 250 ms of wall-clock time, then releases it. (A `SceneTreeTimer` hold was tried first, but a long frame consumed it in 28 ms.) Proof: an instrumented engine counted mixes through a freed generator, 6 per smoke run before and 0 after, including the whole gate. The pristine engine was restored afterwards.
- **S7-H:** report written (`stage-7-report.md`); PR #12.
