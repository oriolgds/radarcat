# Rain Alert Plan — "Alerta de Pluja" (MeteoCat Nowcast, No Push)

> **Goal**: Notify the user at least 15 minutes before rain starts at their
> location, with a 99 % confidence threshold, using only MeteoCat data and
> on-device processing. No push notifications — everything is scheduled and
> fired locally. The system sleeps when the forecast says rain is impossible
> for the whole day, and ramps up only when risk appears.

---

## 1. Taking Advantage of Android 17 (API 37)

Android 17 changes how background work and notifications behave. We design
*with* those changes instead of around them:

| Android 17 change | How RadarCAT uses it |
|---|---|
| **Promoted Live Update notifications** (prominent in drawer, lock screen, status bar) + richer templates / Semantic Coloring API | While the alert engine is actively watching a risk window, we post an ongoing **Live Update** ("Vigilant pluja a Girona — próxima comprovació 14:30") that the system keeps visible. Color semantics: cyan = watching, blue = imminent. |
| **Tightened foreground-service (FGS) type / consent requirements** | We **use no foreground service at all**. Polling is done with `WorkManager` expedited jobs (short, few minutes) and the precise 15-minute alert with an exact alarm. This sidesteps the new FGS consent flows entirely. |
| **Background work rate-limiting guidance (defer/batch)** | Our scheduling is inherently adaptive: 1–2 lightweight requests on a dry day, ~10–20 small tile requests on a wet day. We batch tile fetches and respect backoff policies. |
| **App memory limits based on device RAM** | The nowcast engine runs in a short-lived background isolate (via WorkManager) that decodes at most 3–4 small tiles and exits. Peak memory stays small and deterministic. |
| **BAL (Background Activity Launch) hardening** | We never launch activities from the background. Tapping the notification is the only path into the app (user intent). |
| **Adaptive release roadmap (canary SDK)** | Compile against `compileSdk 37` in a `feature/rain-alert` branch; gate all Android 17-specific polish (Live Update semantic colors) behind `Build.VERSION` checks so the app still ships to API 23+. |

Target SDK decision: ship targeting **36** initially (so we are not forced into
the API-37-only behavior changes like certificate transparency and large-screen
opt-out removal) but compile and test against SDK 37. Flip `targetSdk 37` in a
follow-up pass after QA.

---

## 2. Data Acquisition — How We Get the Data

Three data layers, ordered cheapest → most expensive. The engine descends only
as far as the risk requires.

### 2.1. Layer A — Day-level forecast gate (the "sleep switch")

**Source**: the existing `MeteoCatForecastRemoteDataSource`
(`lib/data/datasources/meteocat_forecast_remote_datasource.dart`), which
already parses `https://meteo.cat/prediccio/general` and
`https://meteo.cat/prediccio/municipal/{codi}` including hourly/3-hourly
`precipitacio` blocks.

**Use**: this is the *gate*. Once per day (default ~06:30 local) plus on app
open, we fetch the precipitation probability curve for the user's municipality
(or the nearest one to their GPS fix / active favorite). From it we compute:

- `dayMaxProb` — maximum precipitation probability of the day, and
- `riskWindows` — the list of 3-hour blocks where probability ≥ 10 %.

If `dayMaxProb < dayGateThreshold` (default **5 %**, configurable on the
experimental page), the engine records *"no rain possible today"* and schedules
**zero** radar checks until the next daily gate. This is the requirement
"don't check every 15 minutes if it's not going to rain all day".

> Fallback / future upgrade: MeteoCat's official open-data API
> (`api.meteo.cat`, `X-API-KEY` header — the app already loads secrets via
> `flutter_dotenv`) can replace HTML scraping if/when a stable point-forecast
> precipitation endpoint is used. The data source interface is designed so
> either backend plugs in.

### 2.2. Layer B — Radar observations + MeteoCat's own nowcast tiles

**Source**: the tile endpoints already wired in `AppConstants`
(`lib/core/constants/app_constants.dart`):

- Observed radar: `static-m.meteo.cat/tiles/radar/{any}/{mes}/{dia}/{hora}/{minut}/{z}/000/000/{x}/000/000/{y}.png`
- **Advection nowcast**: `static-m.meteo.cat/tiles/adveccio/...` — MeteoCat's
  own short-range prediction frames (observed-time → predicted-time pairs in
  the URL). This is a MeteoCat-produced nowcast we get for free.
- Optional cross-checks: `plujaneu` (rain/snow) and `combinada` (lightning).

**Use**: when inside (or near) a risk window, each check downloads only the
**1–2 tiles that contain the user's point** at zoom 9 (≈ 1–2 km/px at
Catalonia latitudes), not the full map layer. Tiles are decoded in-memory with
the already-present `image` package and reduced to a small intensity vector
(one sample per radar frame at the point, plus a 5×5 neighborhood average).
The existing timestamp-probing pattern in
`MeteocatRemoteDataSource.findLatestAvailableTimestamp` is reused to find the
current frame without a discovery API.

### 2.3. Layer C — XEMA ground truth (calibration only)

**Source**: existing `MeteoCatXemaRemoteDataSource`. The nearest 1–2 stations
with precipitation sensors confirm whether the radar field at the user's
location is honest (radar under/over-estimates near mountains and the coast).
Used to nudge the confidence score, never to fire alerts on its own (stations
report every 30 min — too slow for a 15-minute lead time).

---

## 3. Processing — The Nowcast Engine

A pure-Dart engine (`lib/domain/usecases/rain_nowcast_engine.dart`), fully
unit-testable with fixture tiles. Each radar check runs four stages:

```
forecast gate → surveillance → nowcast → decision
```

### 3.1. Stage 0 — Daily gate
Fetch Layer A. Output: `riskWindows` for the day, or *"sleep until tomorrow"*.
Cheap: 1 HTTP request/day.

### 3.2. Stage 1 — Surveillance cadence (adaptive, not fixed)
When the current time is within `lookahead` (default 3 h) of a risk window,
WorkManager checks run at a cadence that scales with proximity:

| Distance to risk window / nearest echo | Cadence |
|---|---|
| > 3 h | none (gate only) |
| 1–3 h | every 60 min |
| 30–60 min | every 20 min |
| < 30 min or echoes within 60 km drifting toward the point | every 10 min |

### 3.3. Stage 2 — Nowcast computation (per check)
Inputs: last 3–4 observed radar frames + the adveccio prediction frames for
the next 30–60 min, sampled at the point.

1. **Current intensity** at the point and 5×5 neighborhood (dBZ-class from
   the radar palette).
2. **Echo motion vector**: cross-correlate consecutive frames on the
   neighborhood patch to estimate the drift of the approaching echo.
3. **Advection agreement**: sample the MeteoCat adveccio prediction frame at
   the arrival time implied by the motion vector.
4. **Probability fusion**:
   `P(rain ≤ lead+60min) = w1·adveccio + w2·radarTrend + w3·forecastProb`
   (weights default 0.5 / 0.3 / 0.2, tunable in the experimental page).

### 3.4. Stage 3 — Decision (what "99 % certainty" means honestly)
No nowcast is *objectively* 99 % accurate. We treat 99 % as a **decision
threshold on the fused confidence score**, tuned for near-zero false alarms:

- Alert fires only if **all** of the following hold:
  - fused probability ≥ certainty threshold (default 0.99),
  - adveccio frames independently show rain reaching the point within the
    window (system consensus, not a single source),
  - data is fresh (all frames ≤ 15 min old; a missing/failed fetch **never**
    triggers an alert — it defers the decision to the next check).
- On fire: schedule the exact alarm at `arrivalTime − leadTime` (default
  15 min), persist the episode (start time + intensity class) in drift, and
  **suppress re-alerts for the same episode** (one alert per rain event; a new
  episode only after 2 h of confirmed dry radar at the point).

---

## 4. Notifying the User (No Push)

Everything is local: `flutter_local_notifications` + `workmanager`
(background polling) + exact alarms (the precise 15-minute countdown).

### 4.1. Channels

| Channel | Importance | Content |
|---|---|---|
| `alerta-pluja` | Max (heads-up) | The alert itself: "Pluja a [ubicació] en ~15 min. Intensitat [feble/moderada/forta]." Tap → opens the radar screen centered on the location. |
| `alerta-pluja-live` | Low (silent, ongoing) | **Android 17 Live Update** while a risk window is being watched. Semantic Coloring API: cyan while watching, blue when imminent. Updated only when the cadence level changes (not every check) to avoid notification churn. |

### 4.2. Exact timing

- The 15-minute-precise alert uses `AndroidScheduleMode.exactAllowWhileIdle`
  via `zonedSchedule`. Before scheduling we check
  `canScheduleExactAlarms()`; if the user hasn't granted exact-alarm
  permission, we fall back to `inexactAllowWhileIdle` (may drift a few
  minutes) and surface a one-time hint on the experimental page.
- We deliberately do **not** declare `USE_EXACT_ALARM` (Play restricts it to
  alarm/calendar apps); we request `SCHEDULE_EXACT_ALARM` and let the user
  grant it in system settings (deep link from the experimental page).
- `RECEIVE_BOOT_COMPLETED` receiver re-runs the daily gate after reboot so
  schedules survive restarts. `WAKE_LOCK` comes with WorkManager.

---

## 5. Experimental Features Page

New screen: `lib/presentation/screens/experimental_screen.dart`, reachable
from `cupertino_more_menu.dart` ("Experimental"). Built strictly per the
Liquid Crystal standards in AGENTS.md — glass switches, sliders, segmented
controls, inset grouped cards, **no nested backdrop filters**, dynamic values
in their own `RepaintBoundary`.

### 5.1. Sections

1. **Alerta de Pluja** (master `GlassSwitch`, off by default)
   - *Antelació* — `GlassSlider`, lead time 5–60 min (default 15).
   - *Sensibilitat* — `GlassSegmentedControl`: Conservative (99 % certainty,
     ~zero false alarms) / Balanced (95 %) / Sensitive (85 %).
   - *Ubicació* — segmented: "Sempre GPS" vs "Només preferits" (works without
     background-location permission).
   - *Hores de silenci* — start/end time pickers; alerts deferred (never
     dropped) to the end of the quiet window.
   - *Rang de dies* — `GlassSlider` 1–3 days for the forecast gate horizon.
   - *Cadència màxima de comprovacions* — caps the surveillance frequency
     (battery vs. lead-time tradeoff).
   - *Exemptar d'estalvi de bateria* — button →
     `ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` intent (opt-in diagnostic
     for OEM aggressive killers).
2. **Estat del sistema** (read-only transparency card): last check time, next
   scheduled check, last fused probability, current cadence level, last
   decision ("dormint — 0 % avui" / "vigilant finestra 14–17 h" / "alerta
   programada 13:45"). This is also our calibration instrument: users (and
   Crashlytics breadcrumbs) tell us if thresholds are wrong.
3. **Altres experiments** — placeholder group for future flags; each feature
   is gated behind its own `GlassSwitch` so nothing experimental ships
   enabled.

### 5.2. Persistence & flags

- Config: `shared_preferences` (already a dependency) behind a typed
  `RainAlertConfig` model with defaults — the engine reads only this model.
- Gate flags in code: `ExperimentalFeatures.rainAlertEnabled`. The page itself
  is always visible (it is the opt-in surface), but every experiment is
  individually off until the user enables it.

---

## 6. Permissions & Background Execution

Progressive, context-explained permission flow — never a wall of prompts:

| Permission | Strategy |
|---|---|
| `POST_NOTIFICATIONS` (33+) | Requested when the user first enables the alert on the experimental page (user-initiated context, highest grant rate). |
| `ACCESS_FINE_LOCATION` | Already implemented in `radar_screen.dart` via Geolocator; reused as-is. |
| `ACCESS_BACKGROUND_LOCATION` ("Allow all the time") | Requested **only** after the user picks "Sempre GPS" AND has granted foreground location. A pre-prompt glass dialog explains why ("per avisar-te de pluja encara que no tinguis l'app oberta"). If denied or downgraded by the system, the engine silently degrades to favorites-only mode (no dead end, mirroring the existing `deniedForever` pattern). |
| `SCHEDULE_EXACT_ALARM` | Checked before each exact schedule; deep link to system settings from the experimental page status card when missing. |
| `RECEIVE_BOOT_COMPLETED` | Declared; used only to re-run the daily gate. |
| Battery optimization exemption | Opt-in button only, with explanation; never prompted automatically (Play-sensitive). |

Background location fix inside a WorkManager job: `Geolocator.getLastKnownPosition()`
first, one `getCurrentPosition` (low power, 5 s timeout) if stale — a single
fix needs no foreground service and survives the Android 17 FGS tightening.

### AndroidManifest additions

```xml
<uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
<uses-permission android:name="android.permission.ACCESS_BACKGROUND_LOCATION" />
<uses-permission android:name="android.permission.SCHEDULE_EXACT_ALARM" />
<uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED" />

<!-- workmanager: boot reschedule + the plugin's own service entries -->
<receiver android:exported="false"
    android:name="...FlutterWorkManagerBootReceiver">
  <intent-filter>
    <action android:name="android.intent.action.BOOT_COMPLETED" />
  </intent-filter>
</receiver>
```

New dependencies: `workmanager`, `flutter_local_notifications`,
`flutter_timezone` (for `zonedSchedule`). Nothing else.

---

## 7. Adaptive Schedule — Concrete Behavior

```
06:30  dailyGate (WorkManager, network constraint)
         ├─ dayMaxProb < 5 %  → sleep. Next wake: tomorrow 06:30.  [~2 req/day]
         └─ riskWindows exist → schedule surveillance checks around them
14:20  radarCheck (cadence level 3): adveccio says rain at 14:58, fused P=0.993
         → persist episode, zonedSchedule exact alarm at 14:43
14:43  ALERT heads-up: "Pluja a Girona en ~15 min"
         → 10-min re-check confirms arrival; alert not repeated (same episode)
14:58+ radar confirms rain on point; episode closes after 2 h dry → gate resumes
```

Battery envelope: dry day ≈ 2 requests; showery day ≈ 15–25 requests of
1–4 KB tiles, all batched inside WorkManager jobs.

---

## 8. Milestones

1. **M1 — Experimental page + config model**: `experimental_screen.dart`,
   `RainAlertConfig`, flags, more-menu entry. No behavior yet.
2. **M2 — Data layer**: day-gate over the existing forecast datasource; radar
   tile point-sampling service (`radar_point_sampler.dart`); unit tests with
   fixture tiles (the `image` package is already available).
3. **M3 — Nowcast engine**: motion vector, adveccio fusion, decision logic —
   pure Dart, golden tests for the 99 %/consensus/freshness rules.
4. **M4 — Scheduling**: WorkManager dispatcher in `main.dart`, adaptive
   cadence, exact alarms, boot receiver, episode suppression.
5. **M5 — Notifications & permissions**: channels, Live Update, POST_NOTIFICATIONS
   and background-location flows, quiet hours.
6. **M6 — Android 17 pass**: compile SDK 37, verify WorkManager/expedited jobs
   under the new limits, Live Update semantic colors behind version checks,
   QA matrix (API 26 / 33 / 35 / 17-emulator, OEM battery savers).

### Testing & observability

- Engine unit tests (fixture frames: echo approaching / stationary / diverging /
  missing tiles).
- Crashlytics breadcrumbs (already integrated) for every gate decision and
  alert in debug builds; optional anonymous counter of alerts-fired vs.
  rain-observed to calibrate thresholds over time.

---

## 9. Open Assumptions

- The `adveccio` tile endpoint keeps its current URL shape and publishes
  prediction frames ≥ 30 min ahead; if MeteoCat changes it, Layer B degrades to
  radar-trend-only and the certainty threshold becomes harder to reach (the
  engine reports "degraded" in the status card rather than firing weak alerts).
- meteo.cat HTML structure stays parseable (existing datasource risk, already
  accepted by the app).
- One alert per rain episode is the desired UX; configurable later if users
  want stage updates (start / intensity change / end).
