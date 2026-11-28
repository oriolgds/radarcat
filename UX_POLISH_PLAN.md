# RadarCAT UX Polish Plan — Apple Liquid Crystal Perfection

Deep audit of every tappable surface in the app (~20k lines of UI code, 100+ interactive
elements across 15 files), synthesized into an execution plan. The goal: no surface that
pops, no silent control, no murky box, no Material leak — every touch answered with
crystal motion and haptic speech.

**Grades:** A = world-class Apple · B = good, missing details · C = flat/slop-feeling · D = jarring.
**Effort:** S < 1 h · M = 1–3 h · L = > 3 h.
All line numbers verified against the current tree.

---

## 1. Executive verdict

**What is already world-class (protect it, don't touch it):**

| Asset | Grade |
|---|---|
| `SpecularBorderPainter` — directional rim light | A |
| `LiquidPageRoute` — spring push, reduced-motion fallback | B+ (needs outgoing-page choreography) |
| `CupertinoSlidingPillControl` jelly pill + glint sweep | A (visuals) |
| Radar/satellite double-buffer cross-fade layers | A− |
| Chart scrub haptic gate (`_shouldTriggerChartHaptic`) | A |
| Radar-screen secondary-animation parallax on push | A |
| `CupertinoLiquidSpeedDial` choreography | A− |
| `_LiquidCrystalMapPin` pulse halo | A− visuals |
| `_CrystalRangePill` | A− |
| Favorites long-press CupertinoActionSheet | A− |

**The four systemic diseases (everything else is a symptom):**

1. **Pops.** ~25 surfaces appear/disappear/swap in a single frame with zero transition:
   legend toggle, legend mode swap, search suggestions dropdown, landscape search reveal,
   docked layer panel + scrim, comarque labels, XEMA badges, polygon layers, pin drop,
   user-location dot, timeline context labels, "Tornar a Ara", precip expand/collapse,
   layer-panel conditional rows, loading→content everywhere, favorite stars, copy states.
   Every one has a ≤10-line fix (`AnimatedSwitcher` / `AnimatedSize` / `TweenAnimationBuilder`).

2. **Haptic inconsistency.** ~12 double-haptic sites (two impacts in the same frame = mushy
   buzz), and the app's most important controls are silent: the play/pause gem, map taps
   in-bounds, slider drags, favorite-add confirmation, error toasts, sheet snap points.

3. **Material leaks.** `CircularProgressIndicator` ×11, Material `SnackBar` ×5 (two of them
   95%-opaque charcoal — the exact AGENTS §2.1 anti-pattern), `RefreshIndicator` ×2,
   `InkWell` ripples ×3, one stray `CupertinoPageRoute`, Material `Tooltip`s, Material
   `TextField` ×2, default `showDialog` transition.

4. **Murky boxes.** `radar_map_view` SnackBar `0xF218202A`, timeline favorite SnackBar,
   `AppTheme.cardDark = 0xEB1E242B` (92% opaque), speed-dial menu `0xE8141E2B`, City
   Manager sheet `0xF2101826`, chart tooltips `0xE8142232`.

**Missing signature moments:** app-load reveal (the first 5 seconds have no choreography),
favorite-star burst, map-tap ping, animated camera fly-to, chart draw-in, count-up numbers.

---

## 2. Phase 1 — Foundation upgrades (biggest multiplier, do first)

Fixing the primitives propagates to 36 + 29 + 27 + 17 call sites respectively.

### F1. `BouncyPressable` v2 — `cupertino_glass.dart:29–139` (36 refs, 8 files)

| Change | Spec |
|---|---|
| Press-in curve | keep `Curves.easeOutCubic`, `Duration(milliseconds: 90)` |
| Release curve | `AppGlassTheme.spring` (`Cubic(0.16, 1.0, 0.3, 1.0)`) with slight overshoot to ~1.01 — `reverseDuration: 280ms`, or a `SpringDescription(mass: 1, stiffness: 380, damping: 22)` |
| Built-in haptics | `HapticFeedback.lightImpact()` on tap-down by default; `mediumImpact` option via new `haptic` param; keep call-site opt-out |
| Quick-graze fix | `_onTapCancel` `reset()` branch → `reverse(duration: 80ms)` (no snap-pop) |
| Long-press feel | on long-press-down: extra compress to 0.92 + `mediumImpact` |
| Desktop | `MouseRegion(cursor: SystemMouseCursors.click)` |
| A11y | `Semantics(button: onTap != null)` |

One edit, lifts ~30 surfaces a full grade. **M**

### F2. Haptic vocabulary — `app_glass_theme.dart` (§ "Haptic language")

Current vocabulary has 2 words; the app needs 5. Funnel **all** haptics through here:

```dart
static void hapticTap()     => HapticFeedback.lightImpact();     // control press
static void hapticSelect()  => HapticFeedback.selectionClick();  // detents, segments, snaps
static void hapticImpact()  => HapticFeedback.mediumImpact();    // confirmations (favorite add, jump-to-now, refresh)
static void hapticError()   => HapticFeedback.heavyImpact();     // errors, severe-weather banner
// success = two selectionClicks 90ms apart (pattern helper)
static Future<void> hapticSuccess() async {
  HapticFeedback.selectionClick();
  await Future.delayed(const Duration(milliseconds: 90));
  HapticFeedback.selectionClick();
}
```

**Kill the 12 double-haptic sites** (pill/button wrapper already fires; the closure fires again):

- `timeline_slider.dart:2197` (favorite pill), `:1328` vs `_dismissSheet` (keep `_dismissSheet`'s)
- `station_detail_screen.dart:622` (favorite), `:666` (refresh), `:1264`, `:3162` (segmented), `:136` vs pill (Ampliar)
- `municipal_forecast_screen.dart:303`, `:335`, `:596`, `:667` (pill internals + callers)
- `precip_bottom_sheet.dart:300, 372, 395, 670, 708` — **moot if file is reconciled (see §4.5)**

**Guard re-taps** inside `CupertinoSlidingPillControl` (`cupertino_glass.dart:595`): fire haptic
+ callback only when `!isSelected`. **S–M**

### F3. Four shared components (new file `lib/presentation/widgets/glass_feedback.dart`)

1. **`GlassToast`** — replaces 5 Material SnackBars + the charcoal map snackbar.
   `CupertinoGlassContainer(radius: 16–20, blurSigma: 18–20)`, tint `0x30182438`,
   `specularRim()`, entrance scale 0.94→1.0 + translateY 10→0 + fade, **300 ms spring**,
   2–3 s hold, 220 ms fade-out. Variants: `info` (blue), `warning` (amber `0xFFB020`),
   `error` (red `0xFF453A`, fires `hapticError`), `success` (green `0xFF34C759`,
   `hapticSuccess`). Action pill support ("Desfés", "Ajustos"). **M**
2. **`LiquidProgressRing`** — replaces 11 `CircularProgressIndicator`s: 24 px custom-paint
   arc, sweep 270°, `0xFF60A5FA`, stroke 2.2, round caps, 900 ms/turn; determinate mode
   takes `progress` (timeline preload already tracks it). **S**
3. **`CameraFlyTo` helper** — flutter_map has no animated move. Ticker-driven
   `LatLngTween` + zoom tween, **520 ms, `Cubic(0.22, 1.0, 0.36, 1.0)`**, cancels on new
   user gesture. Used by: location button (2 sites), search select (bounds variant, 550 ms),
   favorites select, municipal recenter, XEMA/station focus. **M**
4. **Standard drag handle** — 3 variants exist (36×4@0.22, 40×5@0.32, 36×4.5@0.28).
   Standardize: 40×5, white 0.32, radius 4 (continuous capsule); brightens to 0.45 +
   widens to 48 px while grabbed (120 ms) + `hapticSelect()` on grab; tap-to-toggle.

### F4. `main.dart` — app-root fixes (propagate everywhere)

- `scrollBehavior:` custom `MaterialScrollBehavior` → `BouncingScrollPhysics` + no
  scrollbars. One line converts every scroll surface not already explicit. **S**
- `SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge)` +
  `systemNavigationBarColor: Colors.transparent` — glass must glow through system bars,
  not stop at an opaque `0xFF12161A` seam. Move overlay style into an `AnnotatedRegion`
  at the app root. **S**
- `builder:` → `MediaQuery.withClampedTextScaling(maxScaleFactor: 1.35)` — giant fonts
  currently shatter the 48 px pill controls. **S**
- Debug builds: `enablePerformanceMonitor: true` for glass jank visibility. **S**

### F5. `AppTheme` detox — `app_theme.dart`

- `cardDark = 0xEB1E242B` is the §2.1 anti-pattern as a *token*. Retint `cardTheme` to
  `0x30182438` + gradient-border semantics, or delete `cardTheme` and force
  `CupertinoGlassContainer`.
- Delete `sliderTheme` (a trap — any future raw `Slider` renders as Material slop);
  comment: "sliders must be CupertinoLiquidSlider".
- `snackBarTheme` → radius 22, tint `0xB3162232`, gradient rim (or delete once GlassToast
  lands app-wide).
- Add `pageTransitionsTheme` building `LiquidPageRoute` per platform (currently unguarded).
- Unify accent drift: `primaryBlue 0xFF0084FF` vs `accentBlue 0xFF007AFF`; two cyans
  (`0xFF00D4FF` / `0xFF00C7FF`). One blue, one cyan. `static final darkTheme` (no re-alloc). **S**

### F6. Activate the dormant premium tier (AGENTS §4.4 — currently 0 usages)

`supportsPremiumOptics` exists, nothing uses it. Add
`static GlassQuality get heroQuality => supportsPremiumOptics ? GlassQuality.premium : GlassQuality.standard;`
and apply to: timeline play gem, sheet backdrops, hero CTA buttons. **S**

### F7. Route polish — `cupertino_glass.dart:1315–1501`

- `LiquidPageRoute`: honor `secondaryAnimation` — outgoing page slides `Offset(-0.25, 0)`,
  scales to 0.96, dims to `black 0.20` (true iOS push; RadarScreen already compensates
  manually at `radar_screen.dart:593–613`, other screens don't).
- `LiquidMorphPageRoute`: content fade `(t * 3.5).clamp(0.25, 1.0)` pops in at t≈0.29 →
  `(t * 2.2)` through `Curves.easeOut`; add content `Transform.scale(0.6→1.0)` inside the
  OverflowBox so it reads as a genuine zoom-from-card. **S**

---

## 3. Phase 2 — Kill the violations (the "slop" list)

| # | Violation | Location | Fix | Effort |
|---|---|---|---|---|
| V1 | Opaque charcoal SnackBar `0xF218202A` after out-of-bounds map tap | `radar_map_view.dart:66–97` | GlassToast (F3) | S |
| V2 | Speed-dial menu box: `0xE8141E2B` ~91% opaque, solid border, no glass — on the app's flagship popover | `cupertino_more_menu.dart:181–214` | `AdaptiveGlass(crystalInteractive)` + `LiquidRoundedSuperellipse(20)` + `platformViewBackdrop: true` + `SpecularBorderPainter` rim | S |
| V3 | City Manager sheet: opaque `0xF2101826` slab; drag-down on the list can't dismiss (bounce absorbs it) | `apple_weather_components.dart:1253–1327` + host `municipal_forecast_screen.dart:182` | Crystal backdrop (`blurSigma: 24`) + `DraggableScrollableSheet(0.45/0.82/0.92, snap)` + snap haptic + `animationStyle` spring | M |
| V4 | Material `RefreshIndicator` ×2 with opaque slab bg | `municipal_forecast_screen.dart:397, 532` | `CupertinoSliverRefreshControl` in CustomScrollView, or glass-chip spinner + `hapticSelect()` on trigger | M |
| V5 | `InkWell` ripples ×3 | switch row `cupertino_glass.dart:842`; community tile `layer_control_panel.dart:670`; favorites rows | `BouncyPressable` + pressed tint `white 0.04→0.10` (iOS highlight, not Material ripple) | S |
| V6 | Stray `CupertinoPageRoute` (the last default route) | `apple_weather_components.dart:1050` | `LiquidPageRoute(direction: AxisDirection.left)` | S |
| V7 | Raw `CircularProgressIndicator` ×11 | search bar, timeline gem + loading card, station loading ×3, favorites ×4, precip (dead) | LiquidProgressRing (F3) | S |
| V8 | Material `Tooltip` default grey box on all map chrome | `cupertino_glass.dart` buttons, markers | Glass capsule tooltip (blur 16, radius 10, rim) or delay-only | S |
| V9 | Raw error text `Text('Error: $e')` — worst state in the app | `favorites_screen.dart:710–718` | Glass error card + "Reintentar" pill + `hapticImpact` (copy municipal's, gassed up) | S |
| V10 | `deniedForever` location dead-end: tells user to open Settings, offers no action | `radar_screen.dart:153–158` | "Ajustos" action pill → `Geolocator.openAppSettings()` | S |
| V11 | Chart tooltips murky `0xE8142232` | station charts | tint `0xD0142232` + rim | S |
| V12 | Landscape tab selection: flat solid `0xFF007AFF`, radius 8 — the only Material-feeling selection in station | `station_detail_screen.dart:3247–3292` | `_CrystalRangePill` treatment: gradient + `AnimatedContainer(260ms spring)` + rim | S |

---

## 4. Phase 3 — Screen-by-screen

### 4.1 Home radar screen (`radar_screen.dart`)

| Element | Now | Fix | Effort |
|---|---|---|---|
| App-load reveal | everything pops in at first frame (**D** — first impression) | One 900 ms controller, staged cascade, all `Cubic(0.16, 1.0, 0.3, 1.0)`: map opacity 0→1 (0–450 ms), top chrome translateY −16→0 (120–500), legend scale 0.94 (260–560), timeline translateY +28 (380–900). Skip under `disableAnimations` | M |
| Location button lifecycle | async GPS flow with identical idle face during 8 s timeLimit; re-tap re-requests permission (**C**) | `_isLocating` guard + state: sheen pulses (alpha 0.18→0.30, 900 ms) or 12 px arc spinner; `hapticSelect()` on arrival at fix | M |
| Camera moves | instant teleports ×2 (`:227–243`) | CameraFlyTo (F3) | S (with F3) |
| Notice toasts | glass body on stock SnackBar slide; no haptic (**B−**) | GlassToast error/warning variants (F3); `hapticError` on failures | S |
| Portrait sheet presentation | default `Easing.legacyDecelerate` curve; barrier 0.54 vs landscape scrim 0.45 (**C**) | `sheetAnimationStyle: AnimationStyle(duration: 380ms, curve: spring)`; standardize barrier `black 0.45`; snap haptic via `DraggableScrollableNotification` | S |
| Landscape panel + scrim | hard mount/unmount pop (**C**) | `AnimatedSlide(Offset(1.05,0)→0, 350 ms spring)` + `AnimatedOpacity(250 ms)`, kept mounted, `IgnorePointer` when hidden | S |
| Landscape search reveal | pop + legend padding jump (**B−**) | 260 ms entrance `Offset(−12,0)`, fade + scale 0.96; `AnimatedPadding` on legend; `hapticSelect()` on open | S |
| Icon glyph brightness flip | white↔`0xFF1B1B1D` strobes on content-aware vote (**B−**) | `TweenAnimationBuilder<Color?>` 220 ms cross-fade | S |
| Rotation reflow | chrome teleports on rotate/resize (**C**) | `AnimatedSwitcher(280 ms, scale 0.97 + fade)` per chrome cluster keyed on `useLateralLayout` | M |
| Keyboard | key auto-repeat spams `setIndex`; no Escape (**B−**) | `if (event.repeat) return;`; Escape closes panel/search | S |
| Legend (see 4.2) | suspends-backdrop comment unimplemented | see L6 below + perf flag | S |

### 4.2 Map canvas & markers (`radar_map_view.dart`, `legend_widget.dart`)

| Element | Now | Fix | Effort |
|---|---|---|---|
| **Map tap in-bounds (the primary gesture)** | no haptic, no visual acknowledgment — "tapping a photograph" (**C**) | `hapticSelect()` + ping overlay: ring scale 0.4→1.8, `0x80007AFF`→0.0, 600 ms, `easeOutCubic`, + 6 px white core dot; `RepaintBoundary` | M |
| Map long-press | absent (iOS Maps' fundamental gesture) | `onLongPress` → `hapticImpact()` + drop search pin (existing machinery) | S |
| Legend show/hide | entire slab snaps (**C** — most visible pop) | `AnimatedSwitcher` at call site: scale 0.92 + fade + translateY −8, 280 ms spring; `hapticSelect()` on toggle | S |
| Legend mode swap | title/swatches/labels hard-cut (**C**) | `AnimatedSwitcher` keyed on mode, 260 ms, slide-up 6 px; tween swatch colors 300 ms (liquid morph) | S |
| Legend affordance | 320 px slab, zero gestures, no portrait control | tap → collapse to 36 px crystal chip (`AnimatedSize`); long-press → `hapticImpact()` + hide | S |
| Legend sampling under sheet | comment promises suspension, nothing implements (GPU double-sampling) | pass `enabled: !_isLayerPanelOpen` → static translucency fallback (§3.4 pattern) | S |
| Legend provider watch | whole-object watch rebuilds glass on any layer change | `.select((s) => (s.showLegend, s.radarMode))` | S |
| XEMA station badges | no press animation, solid border, no long-press to station detail, pop-in (**B−**) | `BouncyPressable(0.88, 90ms)`; `onLongPress` → `hapticImpact()` + `LiquidMorphPageRoute(sourceRect: badgeRect)` to StationDetail; staggered entrance (12 ms, cap 300 ms) | M |
| Favorite dots | no haptic, no press animation, 8 px visual in 32 px target (**C**) | `BouncyPressable(0.85)` + `hapticTap()`; 10 px dot + halo ring; long-press → open precip | S |
| Search pins | no press scale (**B**) | `BouncyPressable(0.90)` | S |
| Pin drop + discipline | pin pops; the only forever-animation lacks `RepaintBoundary`; pulse never stops (**B−**) | drop-in translateY −18→0 + scale 1.12→0.98→1.0, 420 ms overshoot curve; `RepaintBoundary`; pulse retires after 3 cycles → static 0.25 halo | M |
| Heading arrow | raw compass stream = jitter (**C**) | low-pass filter (factor 0.15) + `AnimatedRotation(120 ms)`; fade in/out on validity | S |
| User dot + accuracy | pops on first fix; radius snaps (**B−**) | 300 ms scale 0.4→1.0 entrance; tween radius on >15% accuracy change | S |
| Comarque labels | strobe at zoom threshold (**B−**) | `TweenAnimationBuilder` opacity + scale 0.94, 220 ms | S |
| Basemap switch | instant tile detonation (**B−**) | 2-slot cross-fade (pattern already exists in `_RadarAnimationLayer`), 250 ms | M |
| Polygon layers | full-opacity pop on GeoJSON arrival (**B**) | 350 ms fade on loading→data | S |
| Favorites select / search select | instant teleports | CameraFlyTo (F3) + arrival `hapticSelect()` | S |

### 4.3 Timeline player (`timeline_slider.dart`, 2,378 lines)

| Element | Now | Fix | Effort |
|---|---|---|---|
| **Play/pause gem (primary control)** | **silent**; gradient pops; Material spinner; three states un-unified (**B−**) | `hapticImpact()` on play / `hapticTap()` on pause; `AnimatedContainer(220 ms spring)` on gradient + breathing `0x732997FF` glow at the 1,400 ms live rhythm; one `AnimatedSwitcher` for idle/playing/waiting; LiquidProgressRing showing `preloadProgress` | M |
| **Playhead lens** | teleports tick-to-tick — "least liquid element in the file" (**C+**) | lerped `animatedIndex` double, 140 ms spring, fed to painter = liquid sweep; grab-grow lens 24→30 px + glow 7→11 + `hapticTap()`; rubber-band past ends (offset × 24 px, alpha 0.5) | M |
| Scrub feel | no grab state; haptic buzz-storm on fast flings; no fine-scrub; zero Semantics (**B−**) | fling decimation (≥40 ms between ticks); long-press fine-scrub (`hapticImpact()` + 2× detent resolution); double-tap → now; `Semantics slider` + ±1 frame actions | M |
| Sheet drag | threshold-triggered canned animation, not 1:1 (**C+** — biggest feel gap) | continuous `_expandController.value = (start + dy / travel)`, `hapticSelect()` crossing t=0.5, velocity-fling settle (>500 px/s wins) | M |
| Context row (CARREGANT / EN DIRECTE / Previsió / Observació) | four hard swaps; scrubbing across ARA flickers (**C+**) | one `AnimatedSwitcher(200 ms, fade + 0.2 slide)`; `tabularFigures` everywhere | S |
| `_PulsingLiveDot` | linear triangle pulse; repaints header row at 60 fps; `runtimeType.contains('Test')` hack (**B−**) | `math.sin(v·π)` breathe; `RepaintBoundary`; gate on `disableAnimations`; injectable `animate` flag | S |
| Timestamp | hard digit swap; same layer as pulse (**B−**) | `AnimatedSwitcher(180 ms)` clock-roll (old exits −0.25 y); own `RepaintBoundary`; `Semantics(liveRegion: true)` | S |
| "Tornar a Ara" | solid border (§2.2 violation); mount/unmount shifts timestamp; no haptic (**C+**) | specular gradient border; fixed-width slot + `AnimatedSwitcher(180/120 ms)`; `hapticImpact()` on jump | S |
| Chevrons | icon swaps pop at t>0.5 (**B−**) | `AnimatedRotation(260 ms spring)` on single chevron | S |
| Favorite pill (in-sheet) | double haptic; star pops; opaque SnackBar; async double-fire (**C+**) | dedupe haptic; star `AnimatedSwitcher` scale 0.5→1.0 or 1.0→1.3→1.0 burst + `hapticImpact()` on add (+ `hapticSuccess()`); optimistic toggle with in-flight guard; GlassToast | M |
| mm value | hard-swaps on reload (**B−**) | `AnimatedSwitcher(220 ms)` fade+rise (or count-up) keyed on totalMm; `RepaintBoundary` | S |
| Loading / error cards | Material spinner; static copy; no retry; no error haptic (**C/C+**) | LiquidProgressRing / 3-dot liquid pulse; error: shake ±8 px 2×, 320 ms + `hapticError()` + "Reintenta" pill | S |
| Morph envelope | `blurSigma` lerped every frame = per-frame shader rebuild over live map (§4.2 violation) (**B+**) | quantize: σ12 (t<0.4) → σ6 (t<0.8) → 0 | S |
| Dock fade dead zones | pointer ignored from t=0.05 but visible until t=0.36 (**B+**) | tighten to t>0.12 | S |
| Scrub labels | landscape clip risk (y=34 vs height 40) | anchor to `size.height − 12` | S |
| A11y | zero `Semantics` in 2,378 lines | slider, liveRegion, pill labels, scrim label | M |

### 4.4 Layer control panel (`layer_control_panel.dart`)

| Element | Now | Fix | Effort |
|---|---|---|---|
| Conditional rows (Predicció / Màscara / Satèl·lit) | pop with layout jump (**C** — biggest liquid gap in the sheet) | `AnimatedSize(320 ms spring)` + fade+slide 8 px on children | S |
| Six opacity/size sliders | **100% silent drags** (package haptics require `divisions`, all division-less) (**A− visuals / mute**) | `divisions: 20` (5% detents → package ticks) or `hapticSelect()` in `onChangeEnd`; animated thumb sync on global reset (TweenAnimationBuilder 320 ms) | S |
| Per-slider reset gem | silent; ~20 px hit target; pops in/out (**B−**) | `hapticImpact()` on reset; `AnimatedSwitcher` + `AnimatedSize`, 28 px target | S |
| Basemap cards | label weight pops; glow vanishes instantly (**B+**) | `AnimatedDefaultTextStyle(320 ms spring)`; animate `boxShadow` blur in the `AnimatedContainer`; checkmark pop `AnimatedScale` | S |
| `_LayerActionTile` | scale 0.97 imperceptible; checkmark flips; weight flip (**B**) | 0.94–0.95; `AnimatedScale`+`AnimatedOpacity` checkmark; `AnimatedDefaultTextStyle` | S |
| Close button | silent (**B+**) | `hapticTap()` | S |
| Restablir chip | silent (**B−**) | `hapticTap()` | S |
| Community tile | InkWell ripple, no scale; static NOU badge (**B−**) | BouncyPressable + pressed tint; chevron nudge 2 px; NOU badge breathes (2 s, alpha 0.6→1.0) | S |
| Segmented pill haptic | `lightImpact` where the app's own token says `hapticSelect` | swap to `AppGlassTheme.hapticSelect()` | S |

### 4.5 Precip sheet (`precip_bottom_sheet.dart`) — **reconcile first**

**Verified: `PrecipBottomSheet` / `PrecipExtension` are dead code** — zero references outside
their own file; `timeline_slider.dart` imports only `PrecipLineChart` + `formatPrecipIntensity`.
The file contains an A− finger-tracked morph gesture (engage `selectionClick`, commit
`lightImpact`, velocity physics) **no user can reach**, plus 5 double-haptics and a dead
overscroll listener wrapping a non-scrollable Column.

Decision needed: **either** port its morph physics into the timeline's sheet flow (it's the
superior gesture), **or** delete the file after salvaging `PrecipLineChart` (which needs:
`duration: 600 ms` draw-in, `RepaintBoundary`, touch-inspectable tooltip with glass styling —
Apple Weather's precip graph is touchable; this one has `LineTouchData(enabled: false)`).
Don't polish dead code. **M**

### 4.6 Speed-dial menu (`cupertino_more_menu.dart`)

| Element | Now | Fix | Effort |
|---|---|---|---|
| Menu box | murky slab (V2 above) | glass rebuild | S |
| Tiles ×4 | scale-only press; 2 of 4 items stagger — reads as a bug (**B**) | pressed tint 0.04→0.10; chevron nudge; uniform stagger `Interval(i·0.07)` | S |
| FAB mid-close re-tap | `forward(from: 0)` restarts from zero instead of reversing (**A−/C material**) | `forward()` without `from:`; `hapticImpact()` on full-open settle | S |
| Outside dismiss | silent | `hapticSelect()` on catcher tap | S |

### 4.7 Station detail (`station_detail_screen.dart`, 4,818 lines)

| Element | Now | Fix | Effort |
|---|---|---|---|
| **Six metric tiles** | **fake affordances — verified**: `BouncyPressable` with no `onTap`/`onLongPress` never animates (grade **D**) | tap → open fullscreen chart pre-filtered to that metric (`hapticTap()` + `LiquidPageRoute`); long-press → copy value + `hapticImpact()` + GlassToast | S |
| Loading→content | instant swap on FutureBuilder — the biggest "cheap tell" (**C−**) | 260 ms fade + scale 0.98→1.0 on loaded slivers | S |
| Hero mm readout + tile values | static (**C+**) | `TweenAnimationBuilder(600 ms spring)` count-up, tabular figs — instruments tick like instruments | S |
| Intensity badge / gem avatar | colors/border/glow/icon pop (**C**) | `AnimatedContainer(320 ms spring)` + `AnimatedSwitcher(200 ms)` on icon | S |
| Favorite button | double haptic; star pops; Material SnackBar (**C+**) | dedupe; elastic burst 1.0→1.28→1.0 (240 ms) + 6–8 gold sparks (320 ms) + `hapticImpact()` on add; GlassToast | M |
| Refresh | double haptic; nukes `_detailsFuture` → full-screen spinner jolt (**C**) | keep stale content, dim 0.65 + 2 px top shimmer; `AnimatedRotation` spin on icon; dedupe haptic; `hapticSuccess()` on complete | M |
| Charts (embedded) | no entry animation (fl_chart `duration` only animates between data changes) (**B−**) | one-shot `TweenAnimationBuilder(0→1, 550 ms spring)` scaling `toY`/revealing spots, keyed on dataset, inside existing `RepaintBoundary`; unify embedded area-fills with fullscreen gradient versions | M |
| Range/tab swaps | card height 224↔270 frame-jump; data pops (**C**) | `AnimatedSize(260 ms spring)` + `AnimatedSwitcher(240 ms, fade + scale 0.97)` | S |
| Drag-to-close | no response while dragging; 8 px threshold is accident-prone (**C−**) | threshold 28 px OR velocity >700; grabber translates + brightens; one `hapticSelect()` at commit | S |
| Pinned header | `blurSigma: 18` below spec band; ignores `shrinkOffset` (**B+**) | σ22; rim 0.32→0.45 + tint 0x38→0x45 as content scrolls under (quantized 0.03 steps) | S |
| Rain intensity meter | thumb teleports on refresh; no zone feedback (**B−**) | `AnimatedPositioned(380 ms spring)`; `hapticSelect()` on feble→moderada→forta crossing | S |
| Observations table | dead data wall: no tap, no copy, unbounded 48 rows (**C+**) | tap → row flash `0x14007AFF` + `hapticSelect()`; long-press → copy + `hapticImpact()`; 16 px `ShaderMask` edge fade; max-height + inner bounce | M |
| Fullscreen charts | **zero haptics** (callback not passed — verified) (**C**) | pass `shouldTriggerChartHaptic` — one line | S |
| Fullscreen error/loading | text-only error, no retry; bare spinner (**C−**) | retry pill → invalidate provider; LiquidProgressRing | S |
| Zoom ± / pinch / double-tap | instant jumps, hard clamps, steppy pinch (**C+**) | spring-lerped zoom 260 ms; 6% rubber-band at limits + `hapticTap()` at limit contact; pinch via `ValueNotifier` with commit-settle | M |
| Zoom badge | pops in/out (**C**) | `AnimatedSize` + fade 220 ms | S |
| Fullscreen scrubber | no drag ticks; instant tap-jump (**B−**) | `hapticSelect()` on day-boundary crossing; `AnimatedPositioned(140 ms)` for tap-jumps (not while dragging) | S |
| Stat pills | plain r8 solid-border boxes; values pop; inert (**C**) | mini crystal pills; `AnimatedSwitcher(200 ms)` values; tap "Màxim diari" → jump chart | S |
| Status dot "Operativa" | static glow on a *live* status (**B−**) | 1,400 ms breathe (blur 4↔9) in `RepaintBoundary`; static when offline | S |
| Backdrop | static (**B**) | scroll-linked parallax (−0.5 px/px) + optional 8 s glow breathe | S |
| Meteo.cat link | silent dead tap when `canLaunchUrl == false` | toast + `hapticImpact()` | S |
| Stale state | `_lastTouchedSpotIndex` shared across 3 charts | reset in `onValueChanged` | S |
| Pull-to-refresh | absent (Bouncing overscroll responds to nothing) | glass refresh sliver | M |
| Dup code smell | `if (widget.showHeader) if (widget.showHeader)` L207–208 | collapse | S |

### 4.8 Favorites (`favorites_screen.dart`)

| Element | Now | Fix | Effort |
|---|---|---|---|
| Loading state | bare Material spinner center-screen (**D**) | glass skeleton: 3 shimmering card placeholders, 1,200 ms breathing tint | S |
| Error state | raw red `Text('Error: $e')` (**D** — worst in the app) | glass error card + retry pill + `hapticImpact()` (V9) | S |
| Add-GPS button | icon↔spinner instant swap; no disabled dimming; no success feedback (**C+**) | `AnimatedSwitcher(180 ms)`; `Opacity 0.55` + no glow while locating; `hapticImpact()` on success + 600 ms green ring pulse | S |
| Favorite cards | scale 0.98 imperceptible; no haptic on primary action; solid border (**C+**) | 0.96 + `hapticTap()`; `SpecularBorderPainter` rim; chevron slides 2 px on press | S |
| List entrance | zero entrance animation on first frame and every update (**B−**) | staggered fade + slide (40 ms/card, cap 240 ms) | S |
| Swipe actions | panels fully revealed from drag-start; no threshold haptic during drag; no red flash on delete (**B**) | `selectionClick()` crossing 0.28; icon scales with drag fraction; 120 ms red tint flash before removal; undo restore fades in | M |
| Precip status pill | Material spinner; every state pops (**C+**) | `AnimatedSwitcher(240 ms)` + `AnimatedContainer(280 ms)` on tint/border/glow; one-shot `hapticTap()` when rain starts | S |
| Edit dialog | default `showDialog` transition; field doesn't react to focus; Save pops in-flight (**C+**) | `showGeneralDialog` scale 0.92→1.0 spring 320 ms; focus glow border `0x80007AFF`; saving spinner state in Save; `hapticImpact()` on save | M |
| Empty state | static star card (**B−**) | staggered entrance (60 ms steps); star breathes 1.0→1.06 in `RepaintBoundary`; `hapticTap()` on CTA | S |
| Undo SnackBar | opaque slab, no haptic on undo (**B−**) | GlassToast with "Desfés" pill | S |
| Reorder | absent | optional `ReorderableListView` + glass drag handle, `hapticImpact()` on lift | M (optional) |

### 4.9 Municipal / general forecast (`municipal_forecast_screen.dart`)

| Element | Now | Fix | Effort |
|---|---|---|---|
| Segmented + day + period pills | 3 double-haptic sites; re-tap of selected segment re-fires (**B−**) | remove caller haptics (F2); guard in widget | S |
| Tab switch | fade-only, different timeline than the pill; scroll resets (**B−**) | directional slide synced to pill travel (320 ms, spring); keep-alive tabs | S |
| Favorite star | instant swap; double haptic; silent failure (**C+**) | burst 1.0→1.28→1.0 spring 360 ms + color tween + `hapticImpact()` on add + toast | S |
| Municipality switch | hero text pops; content jumps to spinner (**C+**) | `AnimatedSwitcher(300 ms, fade + slide up 6 px)` keyed on code; temp count-up 450 ms | M |
| Symbols map card | blur inside scrolling list (perf watch-item); inconsistent with siblings (**B−**) | `enableBlur: false` + tint (match siblings) | S |
| Recenter + markers | camera jump; markers pop (**B−**) | CameraFlyTo; staggered marker scale 0.4→1.0 (300 ms, easeOutBack); `RepaintBoundary` around map subtree | S |
| Loading | plain spinner, pops (**B−**) | fade-in + skeleton hero shimmer (1,100 ms) | S |
| Error card | retry is silent and dead-looking while refetching (**C+**) | `hapticImpact()` on tap; icon shake ±6 px ×3 (300 ms); label↔spinner swap | S |
| General-tab empty state | raw text (**D**) | glass empty card (map icon gem + copy), staggered | S |
| Key-city chips | no pressed glow; full-screen pop on switch (**B−**) | chip glow pulse on tap; crossfade into loading (300 ms) instead of hard swap | S |

### 4.10 Social media (`social_media_screen.dart`)

| Element | Now | Fix | Effort |
|---|---|---|---|
| Copy buttons ×3 families | icon/tint/border/text swap instantly — 4 pops per interaction (**C+**) | `AnimatedContainer(220 ms)` + `AnimatedSwitcher(180 ms, scale 0.6→1.0)` + `AnimatedSize` width morph; checkmark 1.0→1.12→1.0 pop | S |
| Collaboration toggle | no haptic at all; chevron swaps (**B−**) | `hapticSelect()`; `AnimatedRotation(240 ms)`; label `AnimatedSwitcher` | S |
| Telegram CTA | no glow boost on press; arrow inert; no opening state (**B**) | glow 0.45→0.7 + arrow +4 px on press; optional "obrint…" spinner if awaited | S |
| Screen entrance | entire column pops (**B−**) | stagger hero → header → rows → collaboration (60 ms steps) | S |
| Ambient glows | static (**B**) | 8 s drift ±12 px or alpha breathe (each in own `RepaintBoundary`) | S |
| 24/7 badge | exemplary isolation (**A−**) | pulse border alpha in same phase | S |

---

## 5. Haptic master table (the app's voice)

One vocabulary, enforced through `AppGlassTheme`. Every interaction answers; nothing
double-fires; nothing buzzes mushy.

| Interaction | Haptic | Why |
|---|---|---|
| Any glass button/pill press-down | `lightImpact` (in BouncyPressable) | touch-confirmed |
| Map tap in-bounds / favorite dot / XEMA badge | `selectionClick` | selection of a point |
| Out-of-bounds map tap | `selectionClick` (existing) | keep |
| Segment/pill/tab snap, slider detent, sheet dock, legend toggle | `selectionClick` | discrete state tick |
| Play | `mediumImpact` | starting motion deserves weight |
| Pause | `lightImpact` | softer stop |
| Jump to now / refresh trigger | `mediumImpact` | attention |
| **Favorite add** | `mediumImpact` + `hapticSuccess()` | the emotional peak |
| Favorite remove | `lightImpact` | quiet undo |
| GPS fix arrival / copy success | `hapticSuccess()` | completion |
| Errors, denied permissions, severe-weather banner | `heavyImpact` | gravity |
| Long-press engage (map, tiles, rows) | `mediumImpact` | mode shift |
| Sheet drag crossing 50% expand | `selectionClick` | detent |
| Drag-to-dismiss commit | `selectionClick` at threshold crossing | outcome speak |
| Drag cancel | `selectionClick` (currently silent) | both outcomes speak |
| Chart spot scrub | `selectionClick` via existing `_shouldTriggerChartHaptic` | existing, grade A |

Rules: haptics fire on **tap-down** for presses (iOS pattern), on **threshold crossing** for
drags, on **completion** for async successes. Never two in one frame. Haptic density on
flings: ≥40 ms between ticks.

---

## 6. Performance guardrails while implementing

1. **No new nested backdrop sampling.** Controls inside sheets use `crystalControlInline()`
   (blur 0). Glass-toasts and tooltips over the map use `platformViewBackdrop: true`.
2. **`RepaintBoundary` every animated element**: live dot, playhead (has it), pins, badges
   entrance, breathing glows, spark bursts. The pulse-dot header repaint is the cautionary tale.
3. **Quantize animated blur**: never lerp `LiquidGlassSettings.blur` per frame (D2 finding);
   step it 12→6→0.
4. **`.select()` watches** on providers under glass chrome (legend L5 finding).
5. **`useOwnLayer: true` explicitly** on AdaptiveGlass (don't rely on package defaults).
6. **Respect `disableAnimations`** in every new loop (pulses, shimmers, drifts) and entrance.
7. **Entrance staggers cap total ≤300–420 ms**; 40–60 ms steps.
8. Verify on fallback (Skia/Web) path: the play gem's glass-in-glass is safe on the
   platform-view path only.

---

## 7. Execution order

| Phase | Content | Est. sessions |
|---|---|---|
| **1. Foundation** | F1 BouncyPressable v2 · F2 haptic vocabulary + dedupe · F3 shared components · F4 main.dart · F5 AppTheme detox · F6 premium tier · F7 routes | 2–3 |
| **2. Violations** | V1–V12 (murky boxes, Material leaks, dead ends) | 1–2 |
| **3. The pops** | All `AnimatedSwitcher`/`AnimatedSize`/`TweenAnimationBuilder` work, screen by screen (§4) | 4–6 |
| **4. Signature moments** | App-load reveal · map-tap ping + long-press · playhead glide · 1:1 sheet drag · favorite bursts · chart draw-ins · count-ups · camera fly-to | 3–4 |
| **5. A11y & reduced motion** | Semantics pass (scrubber slider, liveRegion, pill labels) · disableAnimations gates · textScaler verification | 1–2 |

**If you only do ten things:**
1. BouncyPressable v2 (36 surfaces, one edit)
2. Haptic vocabulary + kill 12 doubles (the app's voice)
3. GlassToast + LiquidProgressRing (kills V1, V7, and 5 SnackBars)
4. Play/pause gem: haptics + gradient morph (primary control)
5. Map-tap ping + `selectionClick` (primary gesture)
6. Legend + suggestions dropdown animations (most-popped surfaces)
7. 1:1 finger-tracking on the timeline sheet (C-feel → A-feel)
8. Station metric tiles: wire them or delete the wrapper (dead D)
9. App-load staged reveal (first impression)
10. Favorite-star burst everywhere (`mediumImpact` + `hapticSuccess`)

---

## 8. Verified discrepancies & dead code (decide, then act)

| Item | Evidence | Recommendation |
|---|---|---|
| `PrecipBottomSheet`/`PrecipExtension` dead — A− morph gesture unreachable | 0 refs outside own file; timeline renders its own precip body | Port morph physics to timeline flow or delete after salvaging `PrecipLineChart` |
| `ApplePredictionBottomModeSwitcher` dead | 0 refs | Delete |
| `radar_screen.dart:90–94` comment claims legend suspends backdrop sampling under sheet — unimplemented | No flag exists | Implement `enabled: !_isLayerPanelOpen` or amend comment |
| `runtimeType.toString().contains('Test')` hacks | `timeline_slider.dart:1143` (+ social badge) | Injectable `animate` flag |
| Dead ternary `isActive ? Colors.white : Colors.white` | `cupertino_glass.dart:1230` | Delete |
| `is1D ? 'Temp' : 'Temp'` | `station_detail_screen.dart` ~L2916 | Delete |
| Accent drift: `0xFF0084FF` vs `0xFF007AFF`, two cyans | `app_theme.dart` vs `app_glass_theme.dart` | Unify on Apple blue |
| `_shouldTriggerChartHaptic` not passed in fullscreen | verified L3294–3320 | One-line fix |
| Six metric tiles fake-pressable | verified L1125 | Wire actions |
