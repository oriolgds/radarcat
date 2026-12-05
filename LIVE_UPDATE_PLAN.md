# Live Update Plan — Dynamic "Alerta de Pluja" Presentation

> **Problem.** The Live Update (the promoted ongoing notification) currently
> renders as a standard push: app icon + a line of text. It does not feel
> alive. Separately, the *test* Live Update posts on a high-importance channel,
> so while the app is open it pops as a heads-up push — different from the
> production behaviour it is supposed to preview.
>
> **Goal.** The live update must feel dynamic on both surfaces:
> appear → expand → animated rain icon → countdown text ("Pluja en ~30 min")
> → disappear. The test must run through the exact same presentation path as
> production.

---

## 1. Two surfaces, one state

The live update is presented differently depending on where the user is, but
both surfaces render from the **same state object**, so they always agree:

| Surface | When | Implementation |
|---|---|---|
| **In-app overlay** | App foregrounded | Liquid Crystal banner (full animation: spring expand, Lottie rain, ticking countdown, auto-dismiss) |
| **System Live Update** | App backgrounded / WorkManager isolate | Android 16/17 promoted ongoing notification with the **progress template** (`ProgressStyleInformation`, already available in `flutter_local_notifications` 23.0.4 — no native code needed) |

### 1.1. Shared state: `RainLiveUpdateState`

New model in `lib/core/services/rain_alert/` (or `lib/domain/`):

```dart
enum RainLivePhase { watching, imminent, ongoing, closed }

class RainLiveUpdateState {
  final RainLivePhase phase;
  final String locationName;
  final DateTime? arrivalAt;      // null while only watching
  final String? intensityLabel;   // feble / moderada / forta
}
```

Plus one formatter used by both surfaces:

- `watching` → "Vigilant pluja a Girona"
- `imminent` → "Pluja a Girona en ~30 min · intensitat moderada"
- `ongoing`  → "Pluja en curs a Girona"

This replaces the ad-hoc strings built today in
`rain_alert_service.dart::_handleDecision` (which currently embeds a raw ISO
timestamp substring `arrival.toIso8601String().substring(11, 16)` — the source
of the "standard push text" look).

### 1.2. Single entry point

`RainAlertNotificationService.showLiveUpdate` stays, but is called through a
dispatcher that checks `WidgetsBinding.instance.lifecycleState`:

- `resumed` → overlay controller (Dart, in-app).
- anything else / background isolate → native notification service.

The WorkManager isolate has no UI, so it always lands on the native surface —
correct by construction, no special casing.

---

## 2. Native surface: Android Live Update with the progress template

`showLiveUpdate` gains the Android 16/17 rich template instead of plain text
(no Kotlin changes required — `ProgressStyleInformation` is already in the
plugin's 23.x API):

- **Track**: one segment spanning the countdown window
  (`now → arrivalAt`), `progress` advancing as time passes; semantic colors
  cyan while `watching`, blue when `imminent` (plan §4.1 semantics kept).
- **Tracker icon**: rain glyph; start icon = cloud, end icon = rain.
- **Text**: title "Pluja a {location}", body from the shared formatter.
- **Choreography**:
  - Posted once per phase change (watching → imminent → ongoing), never per
    radar check — avoids notification churn.
  - `ongoing: true`, `onlyAlertOnce: true` stays; on the imminent transition
    briefly raise priority so the system **expands it once**, then drop back to
    low for the silent countdown. (Channel importance is locked at creation, so
    this is done via the per-notification `priority` field, not the channel.)
  - **Disappear**: `timeoutAfter: arrivalAt + 15 min` grace, plus the existing
    `cancelLiveUpdate()` on episode close / gate sleep.
- **Fallbacks**: API < 36 renders `ProgressStyleInformation` as standard
  progress + text; keep `requestPromotedOngoing` for the Android 17 promoted
  slot. No behaviour change below API 26 (channel floor).

The "animated rain icon" inside a system notification is bounded by what
RemoteViews allows; the progress tracker advancing across a rain-colored track
plus the phase-coloured accent is the dynamic native equivalent. True looping
animation is reserved for the in-app surface, where it costs nothing.

---

## 3. In-app surface: Liquid Crystal live overlay

New widget `lib/presentation/widgets/rain_live_overlay.dart` + Riverpod
controller `rain_live_update_providers.dart`. Follows AGENTS.md Liquid Crystal
rules end to end.

**Choreography** (matches the requested "appear, expand, rain, disappear"):

1. **Appear**: slides/scales in from the top edge with the project spring
   (`Cubic(0.16, 1.0, 0.3, 1.0)`), floating below the status bar over the map.
2. **Expand**: settles into a squircle glass pill
   (`CupertinoGlassContainer`, blur 20–28, no nested backdrops) that expands to
   reveal the detail row.
3. **Content**: Lottie rain animation (dependency already present) tinted per
   phase + location line + **countdown text** ("Pluja en ~30 min") ticking each
   minute. The ticking text and the Lottie layer each live in their own
   `RepaintBoundary` so the countdown never re-blurs the glass (AGENTS.md §4.2).
4. **Disappear**: auto-dismisses after ~8 s of the countdown being visible
   (collapse → fade), or immediately on tap — tap routes to the radar screen
   centered on the location. Phase change to `imminent` re-summons it once.
5. **Haptics**: light impact on appear, none during the countdown.

The overlay never blocks interaction: it is a pass-through-top layer, drag-to-
dismiss optional.

---

## 4. Test parity: delete the special test path

- Remove `testLiveChannelId` / `showTestLiveUpdate`'s separate
  high-importance channel and its `timeoutAfter` — that channel is what makes
  the test pop as a heads-up push while the app is open.
- The "Obre Live Update" test button posts a **sample `RainLiveUpdateState`**
  through the *same* dispatcher as production. Since the app is necessarily
  foreground when the button is tapped, the test shows the **in-app overlay** —
  exactly what a production live update would look like in the same situation.
- Add a secondary button, "Previsualitza la notificació", that posts the native
  notification directly (bypassing the lifecycle check) so the system Live
  Update surface remains QA-able from the same Proves card.
- Production behaviour for the silent live channel is unchanged: it stays
  `Importance.low` (it is a passive status, not an interruption). The only
  heads-up the user ever gets remains the real alert on `alerta-pluja` at
  lead time — that one is intentionally a push.

---

## 5. Milestones

| # | Deliverable | Files |
|---|---|---|
| L1 | `RainLiveUpdateState` + formatter + service refactor off raw strings | `rain_alert_service.dart`, new `rain_live_update_state.dart` |
| L2 | Native progress-template Live Update + timeoutAfter + phase-based re-post | `rain_alert_notification_service.dart` |
| L3 | In-app overlay + controller + dispatcher | new `rain_live_overlay.dart`, `rain_live_update_providers.dart`, `rain_alert_service.dart` wiring |
| L4 | Test parity: remove test channel, rewire Proves card | `rain_alert_notification_service.dart`, `rain_alert_experiment_screen.dart`, `rain_alert_service.dart` |
| L5 | Tests + QA | engine-side state→text unit tests, overlay widget test (appear/dismiss/RepaintBoundary), manual matrix API 33 / 35 / 36 / 37 (heads-up-once, promoted slot, timeout removal), jank check per AGENTS.md |

L1–L2 are independent of L3–L4; L4 must land after L3 (the test button depends
on the dispatcher).

---

## 6. Open assumptions

- `ProgressStyleInformation` in plugin 23.0.4 maps cleanly to the Android 16
  `ProgressStyle` notification style; if the mapping proves incomplete (e.g. no
  per-notification priority override alongside a style), the fallback is a
  ~40-line native platform-channel notification builder in `MainActivity.kt` —
  the plan's state model and choreography do not change.
- Lottie rain asset needs to be added to `assets/` (or a lightweight
  CustomPainter rain-drip used instead — decision at L3, no plan impact).
- The minute-tick countdown only runs while the overlay is visible; the native
  notification's text updates at radar-check cadence, and the progress bar
  interpolates between checks — consistent with the battery envelope in
  RAIN_ALERT_PLAN.md §7.
