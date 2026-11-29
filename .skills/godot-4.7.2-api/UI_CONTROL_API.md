# UI / Control API

The UI kit (`game/UI/`) is the only UI framework (ui-ux-plan §5). Components take
String IDs, never literal text. `[RUN]` here means *a test asserts the behaviour*;
APIs that the kit only uses are `[XML]` (name and signature verified).

## Layout and theme

| API | Fact | Tag | Evidence |
|---|---|---|---|
| `Theme.set_type_variation` / `Control.theme_type_variation` | Every variation in `ThemeFactory.VARIATIONS` exists in the built theme | [RUN] | `game/Tests/UI/test_components.gd` (test_theme_defines_all_variations) |
| `ThemeDB.get_project_theme` | Returns the theme set by `gui/theme/custom`; its default font is used by the shaping probe | [RUN] | `game/Tests/Integration/test_engine_probes.gd` |
| `Viewport.gui_get_focus_owner` / `Control.grab_focus` | Dialogs focus the safe (cancel) button; focusing a map pin shows its tooltip | [RUN] | `game/Tests/UI/test_components.gd` (confirm_panel, map_pin) |
| `Object.get_signal_connection_list` | Crawler proves every visible enabled `BaseButton`, `Range` and editable `LineEdit` is connected | [RUN] | `game/Tests/UI/test_screens_crawler.gd` |
| `Control.custom_minimum_size` / `Control.size_flags_horizontal` / `Control.SIZE_EXPAND_FILL` | Container-driven sizing; no fixed text widths | [XML] | `Control` |
| `Control.set_anchors_preset` / `Control.PRESET_FULL_RECT` | Screen roots and overlays | [XML] | `Control` |
| `HFlowContainer` / `ScrollContainer` | Wrapping chip rows; table body scroll area | [XML] | `HFlowContainer`, `ScrollContainer` |
| `StyleBoxFlat` | All panels, badges, buttons; theme generated into `res://UI/Theme/long_haul_theme.tres` by `tools/godot/gen_theme.gd` | [XML] | `StyleBoxFlat` |
| `Control.add_theme_constant_override` / `Control.add_theme_color_override` / `Control.add_theme_stylebox_override` | Per-instance overrides | [XML] | `Control` |
| `Control.mouse_filter` / `Control.MOUSE_FILTER_IGNORE` | Decorative children pass clicks to the parent | [XML] | `Control` |
| `Control.focus_mode` / `Control.FOCUS_ALL` | Keyboard and gamepad focus on custom controls | [XML] | `Control` |
| `CanvasItem._draw` / `CanvasItem.draw_line` / `CanvasItem.draw_circle` / `CanvasItem.queue_redraw` | Custom-drawn skill links, meters, map pins | [XML] | `CanvasItem` |
| `Control._make_custom_tooltip` / `Control.tooltip_text` | Rich tooltips | [XML] | `Control` |
| `Window.content_scale_factor` | Driven by the UI-scale setting (value persistence is tested; the visual effect is not) | [XML] | `Window` |

## Translation

| API | Fact | Tag | Evidence |
|---|---|---|---|
| `Node.NOTIFICATION_TRANSLATION_CHANGED` | Value 2010; sent on locale change, so labels re-render live (pseudo-locale switch and back) | [RUN] | `game/Tests/Unit/Services/test_locale_settings.gd` (test_pseudo_locale_switch_live_and_back) |
| `TranslationServer.set_locale` / `TranslationServer.translate` | CSV keys resolve to English; locale switch is live and persisted | [RUN] | `game/Tests/Unit/Services/test_locale_settings.gd` |
| `TranslationServer.find_translations` | Returns the `Translation` objects for a locale; the pseudo-locale is built from them | [RUN] | `game/Tests/UI/test_screens_crawler.gd` (test_gallery_under_pseudo_locale) |
| `Node.auto_translate_mode` / `Node.AUTO_TRANSLATE_MODE_DISABLED` | Kit labels translate String IDs via `LocaleService` (named placeholders); the crawler asserts no raw key is ever shown | [RUN] | `game/Tests/UI/test_screens_crawler.gd` |
| `Translation.get_message_list` on compressed tables | `OptimizedTranslation` (CSV `compress=1`) does not keep source texts and warns, which broke the pseudo-locale; import CSVs with `compress=0` | [SRC] | `core/string/optimized_translation.cpp` (line 323) |
| `TranslationServer.format_number` | Locale-aware digits (the `TextServer` variant is deprecated) | [XML] | `TranslationServer` |

## Text and fonts

| API | Fact | Tag | Evidence |
|---|---|---|---|
| `FontVariation` / `Font.fallbacks` | Noto Sans with Noto Sans Devanagari fallback; every cluster of the Devanagari fixture got a real glyph | [RUN] | `game/Tests/Integration/test_engine_probes.gd` |
| `TextServer.FEATURE_SHAPING` / `TextServerManager.get_primary_interface` | Advanced text server (HarfBuzz) active headless | [RUN] | `game/Tests/Integration/test_engine_probes.gd` |
| `TextLine.add_string` / `TextServer.shaped_text_get_glyphs` | Conjuncts shape to fewer glyphs than code points; glyph index 0 = missing | [RUN] | `game/Tests/Integration/test_engine_probes.gd` |
| `Label.autowrap_mode` / `TextServer.AUTOWRAP_WORD_SMART` / `TextServer.AUTOWRAP_OFF` | Body text wraps; one-line labels do not | [XML] | `Label`, `TextServer` |
| `Label.text_overrun_behavior` / `TextServer.OVERRUN_TRIM_ELLIPSIS` | Ellipsis for constrained one-line labels | [XML] | `Label`, `TextServer` |
| `LineEdit` / `OptionButton` / `AcceptDialog` | Bases of the kit's search field (debounce tested), dropdown and dialogs | [RUN] | `game/Tests/UI/test_components.gd` (test_search_field_debounces) |
