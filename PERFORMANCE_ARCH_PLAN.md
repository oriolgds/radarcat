# RadarCAT — Apple Liquid Crystal UI & Performance Architecture Plan

## 1. Vision & Core Objective
RadarCAT is crafted to deliver the most premium **Apple Liquid Crystal UI** (inspired by iOS, iPadOS, and VisionOS liquid glass design patterns), providing an ethereal, luminous, and fluid aesthetic while rigorously upholding **locked 60 / 120 FPS high performance and instantaneous responsiveness**.

---

## 2. Identified Performance Bottlenecks & Root Causes

### 2.1. "Opcions del mapa" Modal (`LayerControlPanel`)
1. **Monolithic State Invalidation**:
   - `LayerControlPanel.build()` watches the entire `layerSettingsProvider`.
   - Every slider drag update (e.g. radar opacity, satellite opacity, text size) or switch toggle triggers a synchronous rebuild of the entire 800+ line widget tree at 60–120Hz.
2. **Backdrop Shader Recalculation on Scroll**:
   - The root `CupertinoGlassContainer` uses `AdaptiveGlass` with complex shader parameters (chromatic aberration, refraction, specular lighting).
   - As the inner `SingleChildScrollView` scrolls, every frame triggers full GPU shader passes across the large modal surface.
3. **Button Tap Latency**:
   - Tapping basemap cards (`_BasemapVisualCard`) or action tiles (`_LayerActionTile`) immediately triggers global state changes, stalling the UI thread during the `BouncyPressable` spring-scale start frame.

### 2.2. Favorites Screen (`FavoritesScreen`)
1. **N+1 Nested Backdrop Blur Explosion (40+ Blur Passes)**:
   - Every item (`_FavoriteItemCard`) in the list instantiates its own `CupertinoGlassContainer` with `AdaptiveGlass` (blur 24).
   - Inside each card, up to 3 `CupertinoCrystalPill` widgets each instantiate their own `BackdropFilter` (blur 12).
   - With 10 favorites, the GPU compositor runs **40+ concurrent backdrop blur and refraction passes** during scrolling.
2. **Double Entrance Animation Conflict**:
   - `LiquidPageRoute` executes 4 nested transitions (`SlideTransition`, `ScaleTransition`, `FadeTransition`, `ScaleTransition`), while `FavoritesScreen` concurrently runs its own `_entranceController` (`_entranceFade`, `_headerSlide`, `_listSlide`).
   - Running 7 concurrent transform animations over 40+ glass shaders causes massive GPU raster thread stalls.

### 2.3. Community & Networks Screen (`SocialMediaScreen`)
1. **Redundant Entrance Transitions**:
   - Duplication between `LiquidPageRoute` and the stateful `_entranceController`.
2. **Continuous Repaint Cycles**:
   - `_pulseController` ("Actiu 24/7" badge) continuously runs `..repeat(reverse: true)` without strict `RepaintBoundary` isolation, forcing unnecessary repaints of parent containers.

### 2.4. Top Bar Speed-Dial Floating Menu (`CupertinoLiquidSpeedDial`)
1. **Unused Animation Tick Invalidation**:
   - The trigger button's `AnimatedBuilder` listens to `_iconRotationAnimation` but never applies the rotation value to any widget, rebuilding `CupertinoGlassIconButton` and its underlying `AdaptiveGlass` 60–120 times/sec during the animation for zero visual benefit.
2. **Abrupt Icon State Snapping**:
   - The icon abruptly switches between `sparkles` and `xmark` instantly on tap without a fluid rotation or smooth crossfade.
3. **Animated `BackdropFilter` Scale & Fade Overload**:
   - The overlay animates `Transform.scale` and `FadeTransition` directly over a live `BackdropFilter(sigma: 24)`. In Flutter, scaling and fading a backdrop filter causes expensive full-framebuffer re-sampling and blur shader passes on every tick.

---

## 3. Systematic Architecture & Implementation Strategy

```mermaid
flowchart TD
    subgraph Glass_Architecture["Liquid Crystal Component Architecture"]
        A["Screen / Modal Glass Container"] --> B["Tinted Translucent Inset Group Surfaces"]
        B --> C["Directional Specular Rim Gradient Borders"]
        B --> D["Lightweight Crystal Pills (Zero Nested Blurs)"]
    end

    subgraph State_Decomposition["Granular Riverpod State Scoping"]
        E["layerSettingsProvider"] --> F["ref.watch(provider.select((s) => s.radarOpacity))"]
        E --> G["ref.watch(provider.select((s) => s.basemap))"]
        E --> H["Local Slider Drag State (120 FPS Isolated Repaint)"]
    end

    subgraph Performance_Pipeline["Locked 60 / 120 FPS Pipeline"]
        I["Single GPU Compositor Layer per Screen"]
        J["Streamlined Single Route Transition (LiquidPageRoute)"]
        K["RepaintBoundaries on Animated Badges & Sliders"]
    end
```

### Phase 1: Overhaul Modal "Opcions del mapa" (`LayerControlPanel`)
- **Widget Decomposition**: Break `LayerControlPanel` into independent, modular consumer widgets (`_BasemapSection`, `_RadarModeSection`, `_LayerTilesSection`, `_OpacitiesSection`, `_VisualizationSection`).
- **Surgical Selectors**: Use `ref.watch(layerSettingsProvider.select(...))` so changing one layer or opacity only rebuilds that individual control.
- **Isolated 120 FPS Slider Dragging**: Manage slider dragging state locally in `CupertinoLiquidSlider` so thumb movement repaints only the slider track and display text without triggering modal tree rebuilds.
- **Instantaneous Tap Response**: Trigger `BouncyPressable` and haptic feedback without synchronous blocking of UI frames.

### Phase 2: Optimize Favorites Screen (`FavoritesScreen`)
- **Eliminate Nested Blurs**: Replace per-card `AdaptiveGlass` in `_FavoriteItemCard` with Apple-style tinted crystal surfaces (`Color(0x28182436)` with directional specular gradient border strokes).
- **Lightweight Crystal Badges**: Update `CupertinoCrystalPill` to use solid translucent tinting and specular borders without nested `BackdropFilter` when placed inside cards.
- **Streamlined Navigation Transition**: Remove `_entranceController` inside `FavoritesScreen`, letting `LiquidPageRoute` provide a fluid, GPU-cached 120 FPS entrance.
- **Memoized Weather Futures**: Prevent future re-execution or layout shifts during scroll recycling.

### Phase 3: Optimize Community Screen (`SocialMediaScreen`)
- **Streamline Entrance Animation**: Remove redundant `_entranceController` in favor of `LiquidPageRoute`.
- **Isolate Pulse Animations**: Wrap `_pulseGlow` in a dedicated `_ActivePulseBadge` with `RepaintBoundary`.
- **High-Efficiency Glass Cards**: Retain radiant liquid crystal avatars and gradient bevels using hardware-accelerated shaders and zero nested blurs.

### Phase 4: Overhaul Top Bar Speed-Dial Menu (`CupertinoLiquidSpeedDial`)
- **Fluid Morph & Rotation**: Real hardware-accelerated icon rotation (`Transform.rotate`) and crossfade between the sparkles icon and close xmark, with organic Apple spring damping.
- **Optimized Glass Dropdown**: Decouple the glass backdrop from scale/opacity animations so the backdrop stays isolated while the menu container and items slide and spring in with staggered velocity snapping.
- **Eliminate Useless Ticks**: Remove the continuous rebuild of the trigger button's `AdaptiveGlass`.

### Phase 5: Core Glass Component Optimization (`cupertino_glass.dart`)
- **`CupertinoCrystalPill`**: Add `enableBlur: false` by default for nested elements; use `BackdropFilter` only for standalone floating badges.
- **`CupertinoGlassContainer`**: Ensure GPU layer isolation with `RepaintBoundary` and proper `GlassQuality` defaults.
- **`BouncyPressable`**: Optimize gesture arena coordination so scrolling lists do not conflict with press animations.

### Phase 5: Verification & Quality Assurance
- Run `dart analyze` to guarantee zero errors or warnings.
- Test at 120Hz/60Hz: verify smooth modal scrolling, zero-latency button response, fluid route transitions, and responsive sliders.
