# QA & Testing Strategy

**Status:** Proposed (Stage 0). **No tests exist yet** except the Stage 0 sandbox feasibility checks T1–T7 (research log §6), which verified the *environment*, not the game.

---

## 1. Honesty rules for reporting (brief §21)

Every feature in a stage report carries two labels:

- **Implementation:** Fully implemented / Partially implemented / Prototype / Placeholder / Not implemented.
- **Verification:** Tested–passed (with test IDs and evidence) / Not tested / Failed (with issue link).

A feature is **"fully implemented"** only if it is reachable in normal gameplay, has no placeholder content in its critical path, and has passing automated or recorded manual tests. Performance claims require a measured report on named hardware (`technical/performance-strategy.md` §5).

## 2. Test pyramid

| Layer | Tooling | Scope | When |
|---|---|---|---|
| Static | TypeScript strict, ESLint, zod schema validation of all data files, licence-metadata lint | Every commit | Stage 1+ |
| Unit | Vitest | Pure sim modules: economy formulas, XP curve, pricing, INR formatting, ledger, route search, tyre model, gearbox, clutch, fatigue, contract generation | Stage 1+ |
| Property-based | fast-check | Invariants: ledger always balances; money never NaN or negative paise overflow; XP monotonic; contract pricing within bounds; save→load round-trip equality; route costs non-negative | Stage 1+ |
| Simulation / determinism | Vitest + fixed-seed headless sim | Same seed + same inputs → bit-identical state hash after N ticks (vehicle, traffic, fleet) | Stage 1+ |
| Physics validation | Headless Jolt scenarios | Acceleration, gradeability, braking distance, rollover SSF, trailer sway damping, jack-knife thresholds, cargo shift (vehicles-physics §9) | Stage 1 (basic), 3 (full) |
| Integration | Headless game boot (Node + Chromium) | Systems together: accept contract → drive scripted route (autopilot input) → deliver → payment + XP + reputation posted | Stage 4+ |
| Fleet parity | Headless | Macro-sim trip vs. physically simulated autopilot trip: time ±10%, fuel ±8% *(initial tolerances)* | Stage 5 |
| Balance (Monte Carlo) | `tools/balance` | 1,000 simulated careers by player archetype (cautious, aggressive, business-first); compare progression to the GDD §5 pacing table; detect exploits (positive-loop money) | Stage 4–7 |
| UI functional | Puppeteer/Playwright + Chromium (SwiftShader) | Navigate every screen with keyboard and gamepad emulation; the "no dead controls" crawler (ui-ux-plan §6); form validation | Stage 1+ |
| Visual regression | pixelmatch screenshots | Fixed camera and time and seed scenes; thresholds per scene; 3 resolutions × 3 languages for UI | Stage 2+ |
| Localisation | Pseudo-locale (`[Ŝåmþļé ~~~]`), glyph-coverage test per font, overflow detection | All UI strings | Stage 1+ |
| Save compatibility | Golden save files per version + migration tests | Every schema change | Stage 1+ |
| Performance | `npm run bench` (CPU) in sandbox; benchmark route on user hardware | Budgets in performance-strategy §2 | Every stage |
| Soak | Headless 2-hour sim run (no rendering) + user-hardware long play | Memory growth, leaks, drift | Stage 5, 7 |
| Manual playtest | Scripted checklists + free play; user sessions | Feel, fun, authenticity, clarity | Every stage |
| Cultural review | Regional reviewers (D-9) | Language, depictions, signage, clothing | Stage 2, 6 |

## 3. Test environments

1. **Sandbox (agent):** Debian 12, 2 vCPU, 3.8 GiB RAM, no GPU; Node 22; headless Chromium 158 with SwiftShader (WebGL2 and WebGPU verified, T2). Suitable for correctness and visual smoke tests, **not** for GPU performance.
2. **User hardware:** via the live preview URL. Benchmark-route reports are exported as JSON and stored in `docs/qa/performance/<date>-<machine>.json` with a summary.
3. **CI (if enabled, D-3):** GitHub Actions running the same scripts as the sandbox (`npm test`, `npm run test:e2e`, `npm run bench -- --ci`).

## 4. Debug and verification tools (built in Stage 1, extended later)

- Dev console: teleport, spawn vehicle or cargo, set time and weather, give money (dev builds only; excluded from release by build flag).
- Overlays: road-graph and lane view, physics debug (contacts, tyre forces, CoG, load per axle), traffic AI state, streaming tiles and memory, perf HUD (frame breakdown, draw calls, GPU timings where `timestamp-query` is available).
- **Deterministic replay:** record inputs + seed → replay for bug reproduction.
- Telemetry log (local only, no network): events and errors, exportable with the save for bug reports.

## 5. Stage acceptance (summary)

Each stage closes with:

1. A stage report (`docs/stage-N/stage-N-report.md`) with a feature table using the honesty labels.
2. All automated suites green (results archived; counts reported).
3. A manual test checklist with pass/fail per item, including who tested and on what hardware.
4. A known-issues list with severity.
5. User approval before the next stage.

## 6. Bug severity

| Severity | Definition | Release rule |
|---|---|---|
| S1 Blocker | Crash, save corruption, progression block, data loss | Must fix before stage sign-off |
| S2 Major | Feature broken but with a workaround; major exploit | Fix or explicit user waiver |
| S3 Minor | Cosmetic or rare issues | Tracked |
| S4 Trivial | Polish | Backlog |
