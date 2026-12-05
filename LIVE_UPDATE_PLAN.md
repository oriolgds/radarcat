# Live Update Plan — Dynamic "Alerta de Pluja" Presentation

> **Problem.** The Live Update (the promoted ongoing notification) currently
> renders as a standard push: app icon + a line of text. It does not feel
> alive. Separately, the *test* Live Update posts on a high-importance channel,
> so while the app is open it pops as a heads-up push — different from the
> production behaviour it is supposed to preview.
>
> **Goal.** The live update must feel dynamic: appear → animated rain/progress
> surface → countdown text ("Pluja en ~30 min") → disappear. The test must run
> through the exact same presentation path as production.
>
> **Decision update (post-implementation).** The user chose the **Android 17
> Live Update notification as the single surface** — no in-app overlay. An
> overlay implementation was built and then removed; the dispatcher now always
> posts the system notification, foreground or background, test or production.

---

## 1. One surface, one state

The **Android promoted ongoing notification** is the Live Update. Everything —
the WorkManager background engine, the foreground engine and the Proves-card
demo — renders the same promoted ongoing notification from one state object.

### 1.1. Shared state: `RainLiveUpdateState`

`lib/core/services/rain_alert/rain_live_update_state.dart`:

```dart
enum RainLivePhase { watching, imminent, ongoing, closed }

class RainLiveUpdateState {
  final RainLivePhase phase;
  final String locationName;
  final DateTime? arrivalAtUtc;   // null while only watching
  final String? intensityLabel;   // feble / moderada / forta
}
```

Plus one formatter used everywhere (`rainLiveUpdateText`):

- `watching` → "Vigilant pluja a Girona"
- `imminent` → "Pluja a Girona en ~30 min · intensitat moderada"
- `ongoing`  → "Pluja en curs a Girona"

Below two minutes the ETA switches to seconds ("en ~45 s") so a late-breaking
countdown never sits frozen at "en ~1 min". This replaces the ad-hoc strings
the service used to build (including a raw ISO timestamp substring — the source
of the "standard push text" look).

### 1.2. Single entry point

`RainLiveUpdateDispatcher` (same file) deduplicates by phase + text — cadence
re-checks never churn the notification — and hands the state to the poster.
Production poster = `RainAlertNotificationService.showLiveUpdate`; tests inject
a fake poster through the `RainLivePoster` seam. The WorkManager background
isolate uses the same singleton, so it posts natively by construction.

---

## 2. Native surface: Android Live Update with the progress template

`showLiveUpdate` uses the Android 16/17 rich template (confirmed mapped natively
in `flutter_local_notifications` 23.0.4 — `Notification.ProgressStyle`; no
project Kotlin code needed):

- **Track**: one 60-minute segment ending at `arrivalAtUtc`, `progress`
  advancing as the window closes; semantic colors cyan while `watching`, blue
  when `imminent` (RAIN_ALERT_PLAN.md §4.1 semantics kept).
- **Text**: title "Pluja a {location}" ("Vigilància de pluja" while watching),
  body from the shared formatter.
- **Choreography**:
  - Posted once per phase/text change (dispatcher dedupe), never per radar
    check.
  - `ongoing: true`, `onlyAlertOnce: true`, silent low-importance channel —
    the Live Update is a passive status. Per-notification `priority: high` on
    the `imminent` transition asks for a one-time heads-up expansion on API
    < 26; on newer APIs the channel keeps it silent and the only heads-up the
    user gets remains the real alert on `alerta-pluja` at lead time.
  - **Disappear**: `timeoutAfter: arrivalAtUtc + 15 min` grace — Android
    withdraws the notification on its own — plus the dispatcher `close()` on
    episode end (2 h dry, plan §3.4), gate sleep or experiment disable.
- **Fallbacks**: API < 36 renders standard progress + text; keep
  `requestPromotedOngoing` for the Android 17 promoted slot.

Manifest already declares `POST_PROMOTED_NOTIFICATIONS` (not a runtime
permission).

---

## 3. Test parity: one path, no special channel

- The separate high-importance test channel was **removed** — that channel is
  what made the test pop as a heads-up push while the app was open.
- The "Obre Live Update" button in the Proves card runs a **compressed demo
  episode** through the production dispatcher: watching (2.5 s) → imminent with
  a ~6 s countdown → ongoing (4 s) → auto-withdraw. It exercises exactly the
  surface and code path a real episode uses, gated on the notifications
  permission.
- "Tanca Live Update" stops a mid-flight demo (`_cancelDemoTimers`) and
  withdraws the notification; disabling the experiment cancels the demo too.
- The live channel stays `Importance.low`: it is a status, not an interruption.

---

## 4. Milestones (all landed)

| # | Deliverable | Status |
|---|---|---|
| L1 | `RainLiveUpdateState` + formatter + dispatcher; service off raw strings | Done |
| L2 | Native progress-template Live Update + `timeoutAfter` + phase-based posting | Done |
| L3 | ~~In-app overlay~~ → removed by user decision; single native surface | Superseded |
| L4 | Test parity: test channel removed, Proves card runs the demo through production | Done |
| L5 | Unit tests (formatter + dispatcher against a fake poster) + `flutter analyze` clean | Done |

Remaining manual QA: promoted-slot rendering, heads-up-once behaviour and
`timeoutAfter` withdrawal need an API 36/37 device or emulator; the plugin
mapping was verified statically (setProgressStyle in the plugin's Android
source), not on hardware.

---

## 5. Open assumptions

- **No "0s" flash, final expansion, animated glyph.** The chronometer runs
  only during the imminent count-down — a fresh count-up always starts by
  flashing "0s", so watching/ongoing/startingNow show the icon alone. When
  the countdown is finishing, a `startingNow` phase re-posts with
  "Començarà a ploure ara", the heavy-rain glyph and the full track (the
  re-post is what makes the system animate/expand the chip), and the episode
  then closes. In production that re-post is scheduled at the arrival time
  (exact alarm, plugin fallback path) so it happens even with no radar check
  running then. The rain glyph animates by cycling three frames (long
  streaks → landed dots → fresh drops under the cloud — silhouettes chosen
  to be distinct at chip size) via ~600 ms re-posts while the demo runs —
  re-posts keep `when` fixed, so the countdown is unaffected; a system
  notification cannot loop an animation on its own, so production relies on
  the phase-based icon changes (base → heavy rain).
- **Status-bar chip (implemented).** The promoted pill renders only the small
  icon plus the system timer text — never the title/body, so custom copy like
  "Començarà a ploure ara" is visible only when the notification is expanded
  in the shade/lock screen. Without a chronometer the timer defaults to
  elapsed-since-post (the meaningless "0s"), which every non-imminent phase
  now hides with `setShowWhen(false)` natively and `showWhen: false` on the
  plugin paths. The native builder sets no `contentIntent`, so the pill is
  not clickable (the plugin fallback always attaches a launch intent —
  accepted limitation for the background-isolate path). The §5 fallback
  builder landed natively (`RainLiveUpdateNotification.kt` on the
  `radarcat/rain_alert` channel): full progress template + rain-glyph small
  icon (`res/drawable/ic_rain_live*.xml`) + a chronometer tuned per phase —
  count-down to arrival while imminent ("~29 min"), nothing while
  watching/startingNow/ongoing — so the chip ticks without any re-post
  or click. Dart calls the native path first and falls back to the plugin's
  `ProgressStyleInformation` with the same
  `when`/`usesChronometer`/`chronometerCountDown` fields when the channel is
  unreachable (WorkManager background isolate).
- **Permissions are never requested at enable time.** Toggling the experiment
  on just flips the config. The notification permission is requested (runtime
  dialog) when the test button is clicked; the checklist card surfaces each
  permission with a direct jump — background location goes straight to the
  app's Location permission page (hidden `MANAGE_APP_PERMISSIONS` action with
  the single-permission extra, app-details fallback) — and the checklist
  re-checks on every app resume so returning from Settings reflects reality.
- If a future iteration wants a *live-ticking* countdown in the shade body
  text between radar checks, that needs cadence-aligned re-posts; the current
  design intentionally updates only on phase/text change to avoid notification
  churn.
- `rainLiveEtaLabel`'s seconds granularity below two minutes is shared with the
  demo; if production ETAs never get that close in practice, it is harmless.
