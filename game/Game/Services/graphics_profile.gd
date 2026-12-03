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
	"tree_shadows": true,
	"sky_radiance": Sky.RADIANCE_SIZE_256,
	"traffic_density": 1.0,
	"traffic_physical": 24,
	"mirror_hz": 30,
	"mirror_px": 256,
}

const TIERS: Dictionary = {
	"low": {   # (cal) iGPU target: 60 fps average
		"shadow_distance": 70.0,
		"shadow_splits": 2,
		"shadow_atlas": 2048,
		"shadow_soft": RenderingServer.SHADOW_QUALITY_HARD,
		"draw_scale": 0.55,
		"tree_shadows": false,
		"sky_radiance": Sky.RADIANCE_SIZE_64,
		"traffic_density": 0.55,
		"traffic_physical": 8,
		"mirror_hz": 0,
		"mirror_px": 0,
	},
	"medium": {   # (cal) iGPU target: 45 fps average, 1 % lows 30
		"shadow_distance": 110.0,
		"shadow_splits": 2,
		"shadow_atlas": 2048,
		"shadow_soft": RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
		"draw_scale": 0.7,
		"tree_shadows": false,
		"sky_radiance": Sky.RADIANCE_SIZE_128,
		"traffic_density": 0.75,
		"traffic_physical": 14,
		"mirror_hz": 15,
		"mirror_px": 160,
	},
	"high": {   # (cal) iGPU target: 30 fps average, 1 % lows 24
		"shadow_distance": 170.0,
		"shadow_splits": 4,
		"shadow_atlas": 4096,
		"shadow_soft": RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
		"draw_scale": 0.85,
		"tree_shadows": true,
		"sky_radiance": Sky.RADIANCE_SIZE_256,
		"traffic_density": 0.9,
		"traffic_physical": 20,
		"mirror_hz": 30,
		"mirror_px": 224,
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


## Traffic density multiplier (1.0 on Ultra; headless TrafficSim defaults to 1.0).
static func traffic_density() -> float:
	return float(now()["traffic_density"])


## Active kinematic physics bodies around the player's truck (24 on Ultra).
static func traffic_physical() -> int:
	return int(now()["traffic_physical"])


## Cab rear-view mirror refresh rate in Hz (0 on Low = static tint).
static func mirror_hz() -> int:
	return int(now()["mirror_hz"])


## Cab rear-view mirror SubViewport width in pixels (height = width * 1.4).
static func mirror_px() -> int:
	return int(now()["mirror_px"])


## Whether MultiMesh trees cast directional shadows (off on Low/Medium).
static func tree_shadows() -> bool:
	return bool(now()["tree_shadows"])


## Sky ambient radiance cubemap size per tier.
static func sky_radiance() -> Sky.RadianceSize:
	return int(now()["sky_radiance"]) as Sky.RadianceSize


## The sun's shadow settings for `tier` (Stage 8 E2/E3 V7: bias, normal bias
## and cascade blending eliminate the road-edge shadow comb and split seam).
static func apply_sun(sun: DirectionalLight3D, tier: String = "") -> void:
	if sun == null:
		return
	var p: Dictionary = of(current if tier == "" else tier)
	var four_splits: bool = int(p["shadow_splits"]) == 4
	sun.directional_shadow_max_distance = float(p["shadow_distance"])
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if four_splits \
		else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_blend_splits = four_splits
	sun.directional_shadow_split_1 = 0.08 if four_splits else 0.25
	sun.directional_shadow_split_2 = 0.22
	sun.directional_shadow_split_3 = 0.48
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.35


## The global shadow atlas and filter (RenderingServer state, not per light).
static func apply_global(tier: String) -> void:
	var p: Dictionary = of(tier)
	RenderingServer.directional_shadow_atlas_set_size(int(p["shadow_atlas"]), true)
	RenderingServer.directional_soft_shadow_filter_set_quality(int(p["shadow_soft"]) as RenderingServer.ShadowQuality)
