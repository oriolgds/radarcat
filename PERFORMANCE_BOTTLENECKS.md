# RadarCAT — Performance Bottleneck Analysis

**Date:** 2026-05-12  
**Scope:** Main app files (lib/)  
**Goal:** Identify root causes of non-smooth animations and sluggish UI, targeting locked 60/120 FPS per AGENTS.md.

---

## Executive Summary

RadarCAT’s sluggishness and janky animations stem from **five categories** of issues:

1. **GPU raster overload** — `useOwnLayer: false` on glass components, nested backdrop blur explosions, animated `BackdropFilter` scale/fade.
2. **Unnecessary widget tree invalidation** — monolithic `LayerControlPanel` rebuild on every slider drag, polling-driven provider notifications.
3. **Missing `RepaintBoundary` isolation** — animated playheads, sliders, pulses, and speed-dial elements repaint their parents (including glass surfaces).
4. **Redundant/conflicting entrance transitions** — `LiquidPageRoute` plus per-screen `_entranceController` run 7 concurrent transform animations over glass shaders.
5. **Satellite/radar tile layers not GPU-isolated** — cross-fade tile layers repaint fully every frame.

Per AGENTS.md §4, the app must enforce:
- `useOwnLayer: true` on glass surfaces (GPU layer isolation)
- Decouple dynamic data from glass surfaces (no repaint/re-blur during drag/playback)
- Eliminate nested `BackdropFilter`/`AdaptiveGlass`
- `RepaintBoundary` on all high-frequency animated elements
- Default `GlassQuality.standard`, `GlassQuality.premium` only on static hero elements

---

## Bottleneck Details

### 1. `useOwnLayer: false` on GlassSlider, GlassSwitch, and CupertinoGlassIconButton

**Files:** `lib/presentation/widgets/cupertino_glass.dart`

| Line | Widget | `useOwnLayer` |
|------|--------|---------------|
| 1042 | `GlassSwitch` | `false` |
| 1267 | `GlassSlider` | `false` |
| 1352 | `CupertinoGlassIconButton` (`AdaptiveGlass`) | not specified (package default) |

**Impact:** Every slider drag frame (60–120 Hz) or icon-button tap animation re-rasterizes the entire glass surface. The adaptive glass backdrop’s refraction shader recomputes on every frame instead of being isolated to a dedicated GPU compositor layer. Per AGENTS.md §4.1, `useOwnLayer: true` is mandatory so that canvas repaints do not trigger full shader re-evaluations.

**Fix:** Set `useOwnLayer: true` on all three widgets.

### 2. Nested Backdrop Blur Explosion (Favorites Screen)

**File:** `lib/presentation/screens/favorites_screen.dart`

**Impact:** Per PERFORMANCE_ARCH_PLAN.md §2.2, each `_FavoriteItemCard` instantiates its own `CupertinoGlassContainer` with `AdaptiveGlass` (blur 24), and inside each card up to 3 `CupertinoCrystalPill` widgets each instantiate their own `BackdropFilter` (blur 12). With 10 favorites, the GPU compositor runs **40+ concurrent backdrop blur and refraction passes** during scrolling.

This violates:
- AGENTS.md §4.3 (eliminate nested backdrop filters)
- `.agent/skills/apple-liquid-glass/SKILL.md` budget: maximum 3 simultaneous `BackdropFilter` on screen

**Fix:** Replace per-card `AdaptiveGlass` with Apple-style tinted translucent surfaces (`Color(0x28182436)` + directional specular gradient border). Update `CupertinoCrystalPill` to use solid translucent tinting + specular borders without nested `BackdropFilter` when placed inside cards.

### 3. Monolithic State Invalidation in LayerControlPanel

**File:** `lib/presentation/widgets/layer_control_panel.dart`

**Where:** Lines 31–160 — `LayerControlPanel.build()` wraps everything in a single `CupertinoGlassContainer` with `AdaptiveGlass(blurSigma: 24)` containing a `SingleChildScrollView`.

**Impact:** Per PERFORMANCE_ARCH_PLAN.md §2.1, every slider drag update (radar opacity, satellite opacity, text size) or switch toggle at 60–120 Hz triggers a synchronous rebuild of the entire widget tree. As the inner `SingleChildScrollView` scrolls, every frame triggers full GPU shader passes across the large modal surface because the root `CupertinoGlassContainer` uses `AdaptiveGlass` with complex shader parameters (chromatic aberration, refraction, specular lighting).

**Fix (per PERFORMANCE_ARCH_PLAN.md Phase 1):**
- Decompose `LayerControlPanel` into independent consumer widgets: `_BasemapSection`, `_RadarModeSection`, `_LayerTilesSection`, `_OpacitiesSection`, `_VisualizationSection`, `_CommunitySection`
- Use `ref.watch(layerSettingsProvider.select((s) => s.<field>))` surgical selectors so changing one opacity only rebuilds that individual control
- Manage slider dragging state locally so thumb movement repaints only the slider track and display text without triggering modal tree rebuilds

### 4. Timeline Playback & Radar Frame Transitions Repaint Parent Glass

**Files:** `lib/presentation/widgets/timeline_slider.dart`, `lib/presentation/widgets/radar_map_view.dart`

**Where:** `_RadarAnimationLayer` (line 1511) and `_SatelliteLayerWidget` (line 1734) use `AnimatedBuilder` with `AnimationController` inside `RepaintBoundary`. However, the timeline playhead thumb drag value and the slider’s `_isDragging` local state are not wrapped in their own `RepaintBoundary` at the point of consumption.

**Impact:** Per AGENTS.md §4.2, frequently changing elements (timeline timestamps, playback tick positions, slider thumb drag values) MUST be wrapped in their own `RepaintBoundary`. Dragging a slider or playing back radar frames must never repaint or re-blur the underlying glass container. Without isolation, the playhead drag at 60–120 fps triggers full parent repaint.

**Fix:** Wrap the timeline playhead/tick thumb and slider drag values in dedicated `RepaintBoundary` widgets so drag animation does not invalidate parent glass surfaces.

### 5. Animated `BackdropFilter` Scale & Fade Overload (Speed-Dial Menu)

**File:** `lib/presentation/widgets/cupertino_more_menu.dart` (and `cupertino_glass.dart` `CupertinoGlassIconButton`)

**Where:** `CupertinoLiquidSpeedDial` overlay animates `Transform.scale` and `FadeTransition` directly over a live `BackdropFilter(sigma: 24)`. `CupertinoGlassIconButton` uses `TweenAnimationBuilder` driving an `AdaptiveGlass` backdrop with changing `t` values for shadow, gradient, rim, and sheen — rebuilding the glass 60–120 times/sec during the animation.

**Impact:** Per PERFORMANCE_ARCH_PLAN.md §2.4, scaling and fading a backdrop filter causes expensive full-framebuffer re-sampling and blur shader passes on every tick. The trigger button’s `AnimatedBuilder` listens to an animation but never applies the value to any widget, rebuilding `CupertinoGlassIconButton` and its underlying `AdaptiveGlass` for zero visual benefit.

**Fix:**
- Decouple the glass backdrop from scale/opacity animations so the backdrop stays isolated while the menu container and items slide/spring in
- Remove the useless continuous rebuild of the trigger button’s `AdaptiveGlass` (only rebuild when `isActive` actually changes)
- Use `RepaintBoundary` around animated elements over glass

### 6. Redundant Entrance Transitions + Continuous Pulse Without `RepaintBoundary`

**Files:** `lib/presentation/screens/favorites_screen.dart`, `lib/presentation/screens/social_media_screen.dart`

**Impact:** Per PERFORMANCE_ARCH_PLAN.md §2.2 & §2.3:
- `LiquidPageRoute` executes 4 nested transitions (`SlideTransition`, `ScaleTransition`, `FadeTransition`, `ScaleTransition`) while screens concurrently run their own `_entranceController` (`_entranceFade`, `_headerSlide`, `_listSlide`). Running 7 concurrent transform animations over 40+ glass shaders causes massive GPU raster thread stalls.
- `_pulseController` (Actiu 24/7 badge) continuously runs `repeat(reverse: true)` without strict `RepaintBoundary` isolation, forcing unnecessary repaints of parent containers.

**Fix:**
- Remove per-screen `_entranceController`; let `LiquidPageRoute` provide a single fluid, GPU-cached 120 FPS entrance
- Wrap animated badges (`_pulseGlow`) in dedicated `RepaintBoundary` widgets

### 7. Satellite Tile Layers Not GPU-Isolated

**File:** `lib/presentation/widgets/radar_map_view.dart` (lines 1734–2034)

**Where:** `_SatelliteLayerWidget` builds two `TileLayer` instances stacked with `Opacity` cross-fade. Neither `TileLayer` is wrapped in `RepaintBoundary` at the individual layer level. Additionally, `_findNextDifferentIsoTime` iterates through all frames on every animation-frame completion.

**Impact:** The satellite cross-fade at `AppConstants.animationSpeedMs` interval causes full repaint of both tile layers. Without `useOwnLayer: true` or `RepaintBoundary`, every frame tick re-rasterizes the satellite tiles over the map.

**Fix:** Add `RepaintBoundary` around each satellite slot’s tile layer; consider GPU layer isolation for the tile layers themselves.

### 8. Polling Radar Timeline Every `radarPollBaseMs`

**File:** `lib/presentation/providers/radar_providers.dart` (lines 244–257)

**Where:** `_startPolling()` uses a `Timer` that calls `refreshTimeline(mode)` on every poll cycle, which fetches from the network and calls `state = state.copyWith(...)`, notifying all `ref.watch(timelineProvider)` listeners including `_RadarAnimationLayer` and `_SatelliteLayerWidget`.

**Impact:** Frequent network polling triggers full state rebuilds across all timeline-dependent widgets. If the polling interval is too short relative to the frame budget, this causes jank during radar animation playback.

**Fix:** Throttle polling more aggressively when the app is backgrounded or when animations are active; consider debouncing provider notifications so rapid successive frames don’t cause cascading rebuilds.

---

## Priority Fix Order

| Priority | Issue | File(s) | Recommended Fix |
|----------|-------|---------|-----------------|
| 1 | `useOwnLayer: false` on GlassSlider / GlassSwitch / CupertinoGlassIconButton | `cupertino_glass.dart:1042,1267,1352` | Set `useOwnLayer: true` |
| 2 | Monolithic LayerControlPanel rebuild | `layer_control_panel.dart` | Decompose into sections + `.select()` watches |
| 3 | Nested backdrop blur explosion | `favorites_screen.dart` | Replace per-card `AdaptiveGlass` + pill blur with tinted translucent surfaces |
| 4 | Animated BackdropFilter scale/fade | `cupertino_more_menu.dart`, `cupertino_glass.dart` | Decouple glass backdrop from scale/opacity; remove useless ticks |
| 5 | Redundant entrance transitions | `favorites_screen.dart`, `social_media_screen.dart` | Remove `_entranceController`; use `LiquidPageRoute` only |
| 6 | Pulse animations without `RepaintBoundary` | `social_media_screen.dart` (+ others) | Wrap animated badges in `RepaintBoundary` |
| 7 | Timeline playhead drag not isolated | `timeline_slider.dart` | Wrap thumb/tick values in `RepaintBoundary` |
| 8 | Satellite tile layers not GPU-isolated | `radar_map_view.dart` | Add `RepaintBoundary` around each tile layer slot |
| 9 | Radar timeline polling | `radar_providers.dart` | Throttle polling; debounce provider notifications |

---

## Cross-References

- **AGENTS.md §4** — Performance & Frame-Rate Directives (Locked 60 / 120 FPS)
- **PERFORMANCE_ARCH_PLAN.md** — Systematic architecture & implementation strategy (Phases 1–5)
- **UX_POLISH_PLAN.md** — UX polish findings table (sections V1–V5, D1–D2)
- **.agent/skills/apple-liquid-glass/SKILL.md** — GPU budget: max 3 simultaneous `BackdropFilter`; no `BackdropFilter` in `MarkerLayer` or `ListView.builder`/`SliverList`
- **app_glass_theme.dart** — `platformDefaultQuality`, `heroQuality`, `crystalControlInline()` (blur 0 for inline controls)

