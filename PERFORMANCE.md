# RadarCAT — Premium Liquid Crystal UI *and* Best-in-Class Performance

**Non-negotiable goal:** an Apple-grade liquid crystal look that imitates iOS, with smooth scrolling, instant button response and fluid screen transitions. Visual beauty never justifies jank. The map is already fast; every other surface (layer options modal, Favorites, Community) must reach the same level.

## Problem observed
- Layer options modal: low FPS while scrolling, laggy buttons.
- Favorites and Community screens: low FPS scrolling and a janky enter animation.
- Root cause: `CupertinoGlassContainer` ([cupertino_glass.dart](lib/presentation/widgets/cupertino_glass.dart)) uses `AdaptiveGlass` (shader and backdrop per instance). It is used per list item and per card in `favorites_screen.dart`, `social_media_screen.dart` and `layer_control_panel.dart`. N live backdrop and shader passes run on top of the map and are re-evaluated every scroll frame and every transition frame.

## Rules (always follow)
1. **One live glass surface per screen/sheet.** The sheet or app bar backdrop may use real glass. Items inside it (list tiles, cards, groups) use `StaticGlassDecoration`: a tinted translucent fill, a gradient specular border and a soft shadow. They never use a backdrop blur or shader.
2. **Never put a live glass inside a scrolling list item.**
3. **Freeze glass during motion.** Under route transitions, sheet slides and fast scrolls, use the cheap variant. Switch to live glass after the animation settles, or keep it static for good.
4. **Cheap route transitions.** Don't blur or run shaders during page transitions. Use a fade or slide on a `RepaintBoundary`-wrapped page, and build heavy content after the transition (`ModalRoute.animation` status completed).
5. **`RepaintBoundary` around** every list item, pressable and animated value. Buttons use `BouncyPressable` with transform-only animation, with no rebuild of the parent.
6. **Lists:** `ListView.builder`/slivers only, `itemExtent` or `prototypeItem` where possible, `const` widgets, no `Opacity` over big subtrees (use `FadeTransition`), no `saveLayer` (avoid `ClipRRect` with `antiAlias` on big areas; prefer decoration radius).
7. **Setting state:** `ValueListenableBuilder`/`Selector` scoped to the smallest widget. Never `setState` a whole sheet on a toggle.
8. **Measure, don't guess:** profile in `flutter run --profile` with the Performance overlay and DevTools. Check the raster thread, shader compilation and `saveLayer` count. Warm up shaders (Impeller on Android where possible). Acceptance: no frames over 8 ms raster at 120 Hz on a mid-range device while scrolling every screen.

## Plan
1. **Profile** the layer modal, Favorites and Community to confirm the raster-thread cost of `AdaptiveGlass` instances.
2. **Add `CupertinoGlassContainer.static` (or a `quality: GlassQuality.flat` option)** that renders a gradient-border, translucent, tinted decoration with no backdrop or shader. Make it the default for any container with a scrollable ancestor.
3. **Layer modal** ([layer_control_panel.dart](lib/presentation/widgets/layer_control_panel.dart)): keep a single glass backdrop for the sheet. Convert inner groups to static. Isolate each control with `RepaintBoundary`. Make toggles and sliders local-state driven.
4. **Favorites and Community:** convert per-item glass to static. Keep at most the header/app bar as live glass. Add `RepaintBoundary` per item and use builder lists.
5. **Route transitions:** use a lightweight page transition. Defer building heavy content, or fade in the glass after the transition ends.
6. **Buttons:** check `BouncyPressable` and the haptics path for synchronous work on tap. Move the work to `microtask`/after the animation.
7. **Re-profile and compare.** Document the numbers here. Add a regression checklist to PRs.

## Learned guidance for future work
- Any new UI must pass the rules above before merging.
- If a design conflicts with performance, simplify the effect (static glass) and keep the layout and highlights.
