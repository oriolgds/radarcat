# RadarCAT — Apple Liquid Crystal UI & Performance Architecture

## 1. Vision & Objective
RadarCAT is a premier real-time weather radar and atmospheric visualization app for Catalonia. The visual identity of RadarCAT is rooted in **Apple Liquid Crystal UI** (inspired by iOS, iPadOS, and VisionOS liquid glass design patterns), delivering an ethereal, luminous, and fluid aesthetic while rigorously upholding **locked 60/120 FPS high performance**.

Every control—whether a switch, slider, segmented pill, floating action button, or modal sheet—must feel like sculpted liquid crystal: high optical translucency, delicate specular rim lighting, realistic light refraction, subtle chromatic aberration, and organic spring/jelly physics.

---

## 2. Core Design Principles

### 2.1. Crystal Translucency Over Murky Opacity
- **Anti-Pattern**: Muddy, dark charcoal opaque boxes (`#161E28` with 95% opacity or heavy flat grey overlays) that conceal the vivid radar and satellite imagery.
- **Crystal Standard**: Translucent glass layers (`Color(0x30182438)` to `Color(0x451A2636)`) with hardware-accelerated backdrop blur (`sigma 20–28px`), allowing radar precipitation cores, satellite infrared clouds, and topographic contours to glow softly through the glass.

### 2.2. Specular Rim Lighting & Directional Highlights
- Every liquid crystal surface features an incident light source from the top/top-left:
  - **Top/Left Rim**: Brilliant, crisp specular reflection (`Colors.white.withValues(alpha: 0.35–0.50)`).
  - **Bottom/Right Rim**: Subtle falloff shadow / ambient occlusion (`Colors.white.withValues(alpha: 0.05–0.10)`).
- Use `LinearGradient` border strokes rather than solid single-color borders to simulate physical bevel reflections.

### 2.3. Continuous Superellipses & Squircles
- Avoid abrupt circular or boxy corners where possible; use Apple continuous curvature (`LiquidRoundedSuperellipse` or squircle border radii from 16px to 28px).

### 2.4. Organic Jelly & Spring Dynamics
- **Press Interactions**: `BouncyPressable` with Apple spring deceleration curve `Cubic(0.16, 1.0, 0.3, 1.0)` and scale damping (0.92–0.96).
- **Switches**: Fluid `GlassSwitch` with Apple's signature toggle jump animation, jelly thumb deformation, and light impact haptic feedback.
- **Sliders**: `GlassSlider` with organic thumb squash-and-stretch on drag, glowing liquid active track fill, and crisp center alignment.
- **Segmented Controls**: `GlassSegmentedControl` with sliding refractive glass pill, velocity-based snapping, and spring overshoot.

---

## 3. Component Standards

### 3.1. Liquid Glass Switches (`GlassSwitch`)
- Replaces standard flat `CupertinoSwitch`.
- Features a recessed crystal track with dynamic refraction, smooth toggle jump animation, glowing active fill (`#007AFF`), and subtle tactile haptics.

### 3.2. Liquid Glass Sliders (`GlassSlider` / `CupertinoLiquidSlider`)
- Replaces standard flat Material `Slider`.
- Features a translucent crystal capsule track, radiant gradient active fill (Meteo Blue to Cyan), organic jelly thumb with specular highlight and ambient shadow, and live percentage badges.

### 3.3. Liquid Segmented Controls (`GlassSegmentedControl`)
- Replaces flat rectangular segment toggles.
- Features a crystal capsule well with an animated sliding liquid glass pill, specular top rim, and high-contrast typography.

### 3.4. Liquid Modal & Control Sheets (`LayerControlPanel`, `PrecipBottomSheet`)
- Full liquid glass backdrops with high-transparency tinted refraction.
- Inset grouped cards (`CupertinoInsetGroup`) engineered with surface tinting and specular borders—**never** nesting redundant backdrop blur passes inside an already blurred sheet.

### 3.5. Liquid Timeline Player (`TimelineSlider`)
- Luminous floating crystal capsule.
- Liquid crystal play/pause gem with glowing state transition.
- High-refraction "En directe" live badge with pulsating indicator.
- Dual-spectrum observation & prediction crystal conduit track.

---

## 4. Performance & Frame-Rate Directives (Locked 60 / 120 FPS)

Liquid glass effects require careful GPU optimization to prevent raster thread jank, especially over interactive maps with heavy WebGL/Skia tile rendering:

1. **Strict GPU Layer Isolation (`useOwnLayer: true`)**:
   - Isolate glass backdrop rendering into dedicated GPU compositor layers so that canvas repaints do not trigger full shader re-evaluations.

2. **Decouple Dynamic Data from Glass Surfaces**:
   - Frequently changing elements (timeline timestamps, playback tick positions, slider thumb drag values) MUST be wrapped in their own `RepaintBoundary` widgets.
   - Dragging a slider or playing back radar frames must **never** repaint or re-blur the underlying glass container.

3. **Eliminate Nested Backdrop Filters**:
   - Never place a `BackdropFilter` or `AdaptiveGlass` inside another `BackdropFilter`.
   - For grouped inset sections inside a sheet, use tinted translucent container decorations with specular gradient borders.

4. **Quality Management**:
   - Default to `GlassQuality.standard` for high-throughput mobile performance (optimal hardware-accelerated blur + specular shaders).
   - Use `GlassQuality.premium` selectively on static standalone elements (e.g. hero buttons, modal sheet backdrops on high-end devices).

5. **Display Mode Optimization**:
   - Maintain Android high refresh rate unlock (`FlutterDisplayMode.setHighRefreshRate()`) to guarantee 90Hz / 120Hz smooth animations.

---

## 5. Performance First (overrides any visual rule above)
- See [PERFORMANCE.md](PERFORMANCE.md). One live glass surface per screen/sheet; items inside lists, sheets and pills use static glass (`CupertinoGlassContainer(live: false)`, `CupertinoGlassIconButton(live: false)` default).
- No `BackdropFilter`/`AdaptiveGlass` per list item or nested in another glass. No full-screen `FadeTransition` over glass in route transitions.
- Scope Riverpod watches per section (`Consumer`/`select`); debounce persistence writes during drags.
