# Stage 8: post-release items (2026-12-01)

The project owner's list after Stage 7 (items A–G). It covers what was done, where it lives, how it was verified, and what is still open.

| Item | Request | Status | Where |
|---|---|---|---|
| A | Synthesised engine sounds are fine for this release | **Done.** Waiver recorded; `release_audit` honours it | `tools/audit/waivers.json`, Stage 7 report §5 (commit `26f091a`) |
| B | Review the 29 Hindi draft strings | **Done for the 29** (2026-12-01): 10 edited and applied word for word, 19 approved. The 4 truck-art decal names from item C were reviewed as well and set to your wording (उत्तर भारत की ट्रक आर्ट, राजस्थानी ट्रक आर्ट, महाराष्ट्र की ट्रक आर्ट, दक्षिण भारत की ट्रक आर्ट). All lints and the Hindi layout tests pass (Stage 7 report §8). **No Hindi drafts are pending** | `tools/loc/rows/stage7_save.py`, `tools/loc/rows/stage8_truck_art.py` |
| C | Truck models up to the GDD detail target, with decal truck art | **Done** | See the C section below |
| D | Big story buildings plus unique dhaba, fuel and toll buildings | **Done** | See the D section below |
| E | D-4 performance numbers | **Open, owner action.** Run the Pune → Solapur benchmark on minimum and recommended hardware | `docs/production/how-to-play-guide.md` (benchmark section) |
| F | Step-by-step guide from GitHub to playing on a PC | **Done** | `docs/production/how-to-play-guide.md` (commit `c140349`) |
| G | D-9 signed off; docs, lints and tests | **Done** | Commit `26f091a`; gate results at the end of this report |

## C: trucks (commit `76d8026`)

- **Exteriors:** all 11 trucks are rebuilt by `tools/blender/truck_models.py`. They are 44k–82k triangles in the file and 83k–120k rendered, because the tyre templates are stored once and instanced.
- **Interiors:** separate right-hand-drive interiors of 60k–75k triangles, loaded only for the player's truck.
- **Load bodies:** rebuilt by `truck_bodies.py`.
- **Textures:** shared 2K atlas, cabin and decal sheets (`tools/art/truck_textures.py`).
- **Decals:** four new regional truck-art sets: northern, Rajasthani, Maharashtrian and southern.
- **Materials:** at most 4 per truck. The object contract is unchanged.

Details: asset-repository-plan §5.3.7 ("Stage 8 C rebuild").

## D: story landmarks and unique roadside buildings

All are built by `tools/blender/story_buildings.py` and exported with `export_glb.py -- --buildings all`. Each has one palette material and box collision on its closed blocks. Full table: asset-repository-plan §5.3.9.

- **Story landmarks:**
  - Sunanda's Sahyadri Dhaba at Mohol.
  - Datta's puncture and tea stall at Dharashiv.
  - Anwar Shaikh's garage, the Solapur workshop.
  - The JNPA port gate.
  - The Tuljapur APMC mandi.
- **New site rows:** Mohol and Dharashiv had no world presence, so they became `landmark` rows in `sites.json`. Their map pin uses the dhaba glyph.
  - This is a **deliberate world change**: 198 → 200 POIs. The 510 road segments are byte-identical.
  - The `test_world_seed.gd` network fingerprint pin is updated with that note.
- **Yard sites:** landmarks on yard sites keep the yard's building line, so docking is unchanged.
- **Dhabas:** three styles (Punjabi highway dhaba, Maharashtrian tiled "hotel", tin shed). Each dhaba's style is fixed by its POI id.
- **Fuel stations:** built in the colours of each of the three fictional brands.
- **Toll plazas:** each gets an office 12 m clear of the outer island. It is two storeys on NH and expressway plazas, and tiled single storey on state highways.

**Not built:** walk-in interiors of the story places, because the game has no on-foot mode. Story scenes play through the phone and dialogue as before.

**Fix found on the way:** the Stage 8 C rewrite of `truck_models.py` removed the palette kit that `yard_buildings.py` imported. The gate does not re-export assets, so it did not catch this. The kit now lives in `tools/blender/palette_kit.py`, and the yards re-export unchanged.

## Verification

- `validate_asset --all`: 68 assets, 0 failed.
- `compile_all`: 275 scripts, 0 failed.
- New tests: `test_story_buildings.gd`, 5 tests and 414 asserts.
- `test_yards.gd`: 7/7. Its generic-building check now skips the landmark sites.
- Full gate and `release_audit`: see the commit message of the Stage 8 D commit.
