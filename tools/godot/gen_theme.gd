extends SceneTree
## Regenerates res://UI/Theme/long_haul_theme.tres from UiTokens/ThemeFactory.
## Usage: godot --headless --path game -s res://../tools/godot/gen_theme.gd
## (or copy-run via tools/test.sh). The .tres is a build artefact of tokens.

func _init() -> void:
	var t: Theme = ThemeFactory.build(UiTokens.Variant.DARK)
	var err: Error = ResourceSaver.save(t, ThemeFactory.THEME_PATH)
	print("gen_theme: saved %s err=%d" % [ThemeFactory.THEME_PATH, err])
	quit(0 if err == OK else 1)
