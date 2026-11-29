# Asset & Repository Acquisition Plan

**Status:** Proposed (Stage 0). **Nothing has been cloned or downloaded into the repository yet** (Stage 0 rule). All SHAs below are as observed on 2026-11-29 via the GitHub API and must be re-verified at clone time.

---

## 1. Repository layout and conventions (from Stage 1)

```
/.skills/                  # cloned agent-skill repositories (root-level, not nested)
/.github-resources/        # other cloned reference/source repositories (root-level)
/docs/                     # design, technical, production, QA docs
/docs/reference/           # reference library (Stage 2+), with licences and attributions
/apps/, /sim/, /render/, ... (see technical/architecture.md §3)
/assets-src/               # editable sources: .blend, layered textures (small, with git-tracked metadata)
/THIRD_PARTY.md            # licence and provenance register for every external asset/library
```

**Rules:**

1. **No Git LFS** (it is not available in the environment; research log). The repository holds **source data and pipeline scripts**. Large binary builds (KTX2 textures, compressed GLBs, tile packs) are **generated artefacts** excluded by `.gitignore`. They are rebuilt from sources by `tools/pipeline` or stored in an external artefact store (open decision D-10: GitHub Releases, which the sandbox cannot download (research log); an S3-compatible bucket; or itch.io/Cloudflare R2).
2. **Per-file size guard:** a pre-commit check rejects files over 10 MB unless allowlisted. The cumulative repo size is tracked in CI.
3. **Every external asset** gets a `THIRD_PARTY.md` row: name, source URL, author, licence (SPDX), version or commit SHA, date acquired, modifications, attribution text, and integration status (*evaluated / integrated / removed*).
4. **Cloned repos** in `.skills/` and `.github-resources/` are pinned to a commit SHA (recorded in `docs/production/cloned-repos.md`), never auto-updated, and excluded from the game build. Repositories under licences incompatible with redistribution are used as *reference only* and are never copied into the shipping code.

## 2. Agent-skill repositories (`.skills/`)

| Repo | SHA (observed) | Licence | Use | Priority |
|---|---|---|---|---|
| `anthropics/skills` | `e4bb5d960d87126ff3b3a8af1a104b7db67560ba` | See repo per skill (verify) | `webapp-testing` (Playwright-style browser testing), `frontend-design` | High (Stage 1) |
| `gamedev-skills/awesome-gamedev-agent-skills` | `c6ca6c41c839b68319ffc08430b99ab768debc32` | Apache-2.0 | three.js scene-setup, glTF loading, materials-lighting; game AI, procedural generation, dialogue, save systems, audio, input, game feel, UI/UX, camera, performance, RPG systems, game docs | High (Stage 1–2) |
| `VoltAgent/awesome-agent-skills` | pin at clone | MIT (verify) | Index for discovering further skills | Low (reference) |
| `sickn33/agentic-awesome-skills` | pin at clone | MIT (verify) | Index | Low |
| `rondorkerin/gamestack` | pin at clone | MIT (verify) | Game-dev agent workflows | Evaluate |

Skills are evaluated in Stage 1 and **only adopted if they demonstrably help** (documented with a one-paragraph evaluation each).

## 3. Reference / source repositories (`.github-resources/`)

| Repo | SHA | Licence | Purpose | Stage |
|---|---|---|---|---|
| `jrouwe/JoltPhysics.js` | `9d1d7aa73729b726c05402a28cbdbe129e5e2e43` | MIT | Vehicle examples (`vehicle_wheeled`, constraints), WASM build reference | 1 |
| `mrdoob/three.js` | tag r187 | MIT | WebGPU/TSL examples (terrain, instancing, shadows, post) | 1 |
| `eclipse-sumo/sumo` | pin | EPL-2.0 | **Reference only** for traffic models (IDM/MOBIL behaviour, junction logic); no code copied unless licence compliance is reviewed | 2 |
| `recast-navigation-js` | pin | MIT | Navmesh for depot and yard pedestrians and manoeuvring | 3 |
| `inkle/inkjs` | pin | MIT | Dialogue runtime examples | 4 |
| OSM tooling (e.g. `osmium`, `osm2geojson`-type parsers) | pin | Varies (verify) | Road extraction pipeline | 2 |

All npm dependencies with versions and licences are listed in `technical/architecture.md` §8.

## 4. Data sources

| Data | Source | Licence | Notes |
|---|---|---|---|
| Road network, place names, landuse | OpenStreetMap (Geofabrik India extracts) | ODbL 1.0: attribution "© OpenStreetMap contributors"; derived-database share-alike obligations to be reviewed (the produced work is generally OK; distributed derived DB → share-alike) | Download to an external store; only processed, compressed graph data in the build |
| Elevation | **Open decision D-6:** Copernicus GLO-30 (licence terms to verify) vs. SRTM 30 m (public domain, NASA) vs. ALOS AW3D30 (JAXA terms) | — | Heightfields for compressed terrain (ghats are hand-tuned) |
| Climate normals | IMD published normals (verify terms) or derived values written by us | — | Monthly rain, temperature and fog tables (values only, no copying of documents) |
| Signage specs | IRC:67-2022 / IRC:67-2012 (purchase/read) | Standards; reproduce *styles*, not documents | Signage design system |
| Fonts | Noto family | OFL 1.1 | UI and in-world signage |

## 5. 3D asset strategy

### 5.1 Sources (priority order)

1. **Original assets made in Blender 5.3** (headless `bpy` pipeline for batch processing; art by contributors). This covers all trucks, cabs, bodies, trailers, signature buildings (dhabas, toll plazas, transport nagars, mandis), truck-art decals and vernacular architecture kits.
2. **CC0 libraries:** Poly Haven (HDRIs, textures, some models), ambientCG (PBR materials), Kenney (prototype props), Quaternius (prototype/vegetation where style fits). These need no attribution but get recorded anyway.
3. **CC-BY assets** (e.g. Sketchfab downloads under CC-BY): only with attribution tracking and a quality review. **No CC-BY-NC / ND** in shipped content.
4. **Paid marketplace assets** (e.g. CGTrader, TurboSquid, Fab) with licences permitting game redistribution in a web build. These must be checked for "real-time / interactive" terms and **web-download extraction risk** (some licences require protection against asset extraction; web builds make assets easier to extract, a legal risk to evaluate per licence).
5. **Procedural generation:** building facades from kits, road meshes from the graph, vegetation scattering, decal-based truck art, traffic liveries.

> Image search and reference hosts were partially unreachable from the sandbox in Stage 0 (research log §7.7). Visual reference collection happens in Stage 2 under the attribution rules in `design/indian-authenticity-reference.md` §9.

### 5.2 Asset budgets (Recommended tier)

| Asset class | LOD0 tris | Textures | Count (launch) |
|---|---|---|---|
| Player truck exterior (cab + chassis) | 80–150k | 2–4 × 2K texture sets + decal atlas | 11 models |
| Player truck interior | 60–120k | 2K | 11 (variants share parts) |
| Bodies and trailers | 10–40k | 1–2K | ≈ 20 |
| Traffic vehicles | 5–25k (LOD0), 3 LODs + impostor | Atlas | ≈ 45 models + liveries |
| Building kits | 0.5–8k per module | Trim sheets + texture arrays | ≈ 30 kits, ≈ 600 modules |
| Props | 50–5k | Atlas | ≈ 800 |
| Vegetation species | 2–15k + impostor | Atlas | ≈ 40 species |

### 5.3 Pipeline (Stage 1 prototype, Stage 2 production)

`assets-src/*.blend` → headless Blender export (glTF 2.0) → `gltf-transform` (dedupe, weld, simplify LODs with meshoptimizer, KTX2 via `ktx2-encoder`, meshopt compression) → validation (triangle budget, naming, scale, pivots, material slots, licence metadata present) → built asset store.

**Blender availability risk:** the Blender binary download from GitHub is blocked in the sandbox, and `bpy` 5.3 needs Python 3.13 (the system has 3.11). Plan A is to build CPython 3.13 from source and then `pip install bpy` (untested). Plan B is to download Blender from download.blender.org if a network allowlist change is granted. Plan C is to author on the user's machine and commit sources. See RK-07.

## 6. Audio strategy

| Category | Source | Notes |
|---|---|---|
| Engine and vehicle | **Original recordings** (preferred: field recordings of Indian trucks with owner consent and release forms) + **procedural/granular synthesis** layers; CC0 libraries (freesound CC0 only) | Each fictional OEM gets a distinct engine character |
| Ambience | Original field recordings (markets, dhabas, mandis, highway, monsoon) + CC0 | Recording consent and no identifiable private conversations |
| Horns | Original recordings; synthesised multi-tone horns | |
| UI sounds | Original | |
| Music | **Original commissioned score** + royalty-free tracks with explicit game licences | **No film/commercial songs without a licence** |
| Voice | **Open decision D-8:** human voice actors per language (preferred for main cast) vs. AI TTS (with consent-cleared voice licences) for barks and secondary lines | Credits and consent records |

## 7. Licence compliance checklist (every acquisition)

- [ ] Licence permits commercial redistribution in a game (web build)
- [ ] Attribution text recorded
- [ ] No NC/ND clauses
- [ ] No trademarks (logos, brand names, distinctive grille designs) of real manufacturers [authenticity §3]
- [ ] Source and author verified; provenance URL archived
- [ ] Modifications noted
- [ ] `THIRD_PARTY.md` updated in the same commit
