# .github-resources/

Pinned reference clones for LONG HAUL. **Contents are git-ignored**; only this README
is committed. Recreate with:

```bash
tools/fetch_resources.sh          # sparse, shallow fetch at the pinned commits + provenance check
tools/fetch_resources.sh --verify # re-check vendored copies against the clones
```

| Directory | Repo @ pinned commit | Why it is here |
|---|---|---|
| `godot/` | `godotengine/godot` @ `ed1daf0` (tag 4.7.2-stable), sparse | API truth for `tools/godot/verify_api_notes.py --src` and source-cited notes |
| `Gut/` | `bitwes/Gut` @ `aeb5d4f` (tag v9.7.1), sparse `addons/gut` | Proves `game/addons/gut/` is unmodified upstream |
| `awesome-gamedev-agent-skills/` | `gamedev-skills/awesome-gamedev-agent-skills` @ `c6ca6c4` | Proves `.skills/awesome-gamedev-agent-skills/` is an unmodified subset |

Details, licences and the repositories deliberately **not** cloned:
`docs/production/cloned-repos.md`. Never auto-updated; never part of the game build.
