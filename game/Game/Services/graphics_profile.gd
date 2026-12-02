class_name GraphicsProfile
extends RefCounted
## Stage 8 E2: what each graphics tier changes beyond the viewport settings in
## SettingsService.apply_graphics_tier. One table, so the bench, the settings
## screen and the world all agree.
##
## Ultra is the owner's reference look and must stay exactly as it was before
## E2: its row holds the pre-E2 values (sun shadows to 250 m in 4 splits on a
## 4096 atlas, soft-low filtering, full draw distances), and
## test_graphics_profile pins them. Low, Medium and High trade the levers the
## owner's iGPU benchmark showed to cost the most: shadow distance, splits
## and atlas size, then the draw distance of trees, shrubs, buildings, props,
## markings and traffic. Terrain and road ranges are never scaled (the horizon
## would pop; fog already hides the far edge).
##
## Values marked (cal) are starting points until measured on owner hardware
## with the bench route (docs/production/how-to-play-guide.md).

const ULTRA: Dictionary = {
	"shadow_distance": 250.0,
	"shadow_splits": 4,
	"shadow_atlas": 4096,
	"shadow_soft": RenderingServer.SHADOW_QUALITY_SOFT_LOW,
	"draw_scale": 1.0,
}

const TIERS: Dictionary = {
	"low": {   # (cal) iGPU target: 60 fps average
		"shadow_distance": 70.0,
		"shadow_splits": 2,
		"shadow_atlas": 2048,
		"shadow_soft": RenderingServer.SHADOW_QUALITY_HARD,
		"draw_scale": 0.55,
	},
	"medium": {   # (cal) iGPU target: 45 fps average, 1 % lows 30
		"shadow_distance": 110.0,
		"shadow_splits": 2,
		"shadow_atlas": 2048,
		"shadow_soft": RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
		"draw_scale": 0.7,
	},
	"high": {   # (cal) iGPU target: 30 fps average, 1 % lows 24
		"shadow_distance": 170.0,
		"shadow_splits": 4,
		"shadow_atlas": 4096,
		"shadow_soft": RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
		"draw_scale": 0.85,
	},
	"ultra": ULTRA,
}

## The tier the world was last told about (SettingsService keeps it current).
static var current: String = "medium"


static func of(tier: String) -> Dictionary:
	return TIERS.get(tier, TIERS["medium"])


static func now() -> Dictionary:
	return of(current)


## Draw-distance multiplier for the scalable layers (1.0 on Ultra).
static func draw_scale() -> float:
	return float(now()["draw_scale"])


## The sun's shadow settings for `tier`.
static func apply_sun(sun: DirectionalLight3D, tier: String = "") -> void:
	if sun == null:
		return
	var p: Dictionary = of(current if tier == "" else tier)
	sun.directional_shadow_max_distance = float(p["shadow_distance"])
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if int(p["shadow_splits"]) == 4 \
		else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS


## The global shadow atlas and filter (RenderingServer state, not per light).
static func apply_global(tier: String) -> void:
	var p: Dictionary = of(tier)
	RenderingServer.directional_shadow_atlas_set_size(int(p["shadow_atlas"]), true)
	RenderingServer.directional_soft_shadow_filter_set_quality(int(p["shadow_soft"]) as RenderingServer.ShadowQuality)
