# NOOP vs. Official WHOOP App: Gap Analysis & Parity Implementation Plan

> **Purpose:** This document maps every functional difference between **NOOP** (this fork of [`ryanbr/noop`](https://github.com/ryanbr/noop)) and the official **WHOOP app** (4.0, 5.0, and MG / One, Peak, and Life tiers), and lays out a concrete, phased engineering plan to close every gap as far as technically and legally possible across macOS, iOS, and Android.

---

## 1. Executive Summary

NOOP already covers a remarkably large share of the official WHOOP experience—entirely offline and on-device—including Recovery (*Charge*), Strain (*Effort*), Sleep staging & hypnograms, HRV, Stress Monitor, Journal & behavior correlations, Menstrual Cycle tracking, Lift Log, GPS workout tracking + GPX/FIT import/export, BLE HR broadcasting, Fitness Age / Vitality, Lab Book, Breathe HRV biofeedback, and an optional BYOK/local AI Coach.

Where NOOP falls short of the official WHOOP app falls into **three distinct buckets**:

1. **Closeable Engineering & Protocol Gaps (High Leverage):** Features that can reach near-parity using existing or reverse-engineered strap streams and on-device math (e.g., WHOOP 5.0/MG deep-data decoding, SpO₂ & respiratory rate pipelines, IMU-based muscular load in Lift Log, dynamic sleep-goal haptic alarms, Pace of Aging, curated exercise library, optional third-party integrations like Strava, and encrypted multi-device sync).
2. **Scope-Gated Features (Closeable in a Fork, Optional/Opt-in):** Features upstream NOOP deliberately excludes in [`docs/SCOPE.md`](SCOPE.md) to remain strictly server-free and anonymous—such as turnkey cloud sync, third-party OAuth integrations, and optional community/sharing primitives.
3. **Hard Hardware, Cryptographic & Regulatory Ceilings:** Features that cannot (or legally should not) reach 1:1 parity without WHOOP's private signing keys, proprietary clinical datasets, or FDA/CE medical-device clearance (e.g., OTA strap firmware flashing, cuffless Blood Pressure Insights on MG, clinical AFib/IHRN diagnostic alerts, and clinical lab ordering).

---

## 2. Feature-by-Feature Parity Matrix

**Legend:** `✅ Parity / Comparable` · `🟡 Partial / Experimental` · `❌ Missing` · `🚫 Hard Ceiling (HW/Legal)`

| Domain | Feature | Official WHOOP App | NOOP Today | Target Parity | Feasibility |
|---|---|---|---|---|---|
| **Core Biometrics** | Live Heart Rate | 4.0 & 5.0/MG | ✅ Full (`LiveView`, `HealthView`) | ✅ Parity | Done |
| | HRV (RMSSD) | 4.0 & 5.0/MG | ✅ Full on 4.0; 🟡 sparse on some 5.0/MG layouts | ✅ Full on 4.0 & 5.0/MG | High |
| | Recovery & Strain Scores | Proprietary ML (1–99% / 0–21) | ✅ On-device open math (`Charge` / `Effort` + `CoupledView` 0–21) | ✅ Calibrated parity | High |
| | Sleep Stages & Hypnogram | Proprietary ML | ✅ Full on 4.0; 🟡 experimental on 5.0/MG | ✅ Full on 4.0 & 5.0/MG | High |
| | Respiratory Rate | Native nightly rate | 🟡 On-device RSA estimate from R-R only | ✅ Calibrated R-R + raw ADC decode | Medium |
| | Skin Temperature | 4.0 & 5.0/MG nightly delta | 🟡 Partial on 4.0; ✅/🟡 firmware-dependent on 5.0/MG | ✅ Consistent 4.0 & 5.0/MG | High |
| | Steps | 4.0 & 5.0/MG native | 🟡 Import/estimate on 4.0; ✅ native counter on 5.0/MG | ✅ Native 4.0 accel + 5.0/MG | High |
| | Blood Oxygen (SpO₂ %) | Nightly SpO₂ off strap | ❌ Import-only (`none` on 4.0 & 5.0/MG) | 🟡 Experimental optical R-ratio | Medium |
| | ECG (MG / Life) | On-demand lead-I ECG + AFib | 🟡 Protocol documented (`Whoop5Ecg`), uncalibrated | 🟡 Uncalibrated waveform viewer | Medium (waveform) / 🚫 (AFib dx) |
| | Blood Pressure Insights (MG) | Cuffless BP range estimate | ❌ None | 🚫 Hard ceiling (no clinical model) | Very Low / Regulatory |
| **Training & Workouts** | Auto Workout Detection | 4.0 & 5.0/MG | ✅ `AutoWorkoutDetector` + `WorkoutTypeClassifier` | ✅ Parity | Done |
| | GPS Route Tracking | Phone GPS + map | ✅ `GpsWorkoutRecorder` + GPX/FIT export | ✅ Parity | Done |
| | HR Broadcast (BLE) | Standard BLE HR profile | ✅ `HrBroadcaster` | ✅ Parity | Done |
| | Strength Trainer (Muscular Load) | IMU velocity + muscular strain blended into Day Strain | 🟡 Manual `LiftLog` (sets/reps/weight/RPE + HR only) | ✅ IMU rep/load + blended strain | High |
| | Exercise Library & Demos | 200+ exercises, muscle maps | ❌ No built-in catalog | ✅ Local exercise DB + muscle maps | High |
| **Sleep & Alarms** | Sleep Planner | Dynamic bedtime/wake for Peak / Perform / Get By | 🟡 Fixed `WindDownNudge` + Sleep Debt | ✅ Full Sleep Planner | High |
| | Haptic Smart Alarm | Wake on sleep goal met / "In the Green" / exact time | 🟡 Fixed-time strap firmware alarm; Android-only light-sleep wake | ✅ Dynamic strap alarm re-arming | High |
| **Healthspan & Stress** | Stress Monitor | Continuous 0–3 real-time + daytime curve | ✅ `StressIndex` + `StressDayCurve` | ✅ Parity | Done |
| | Guided Breathwork | Built-in breathwork library | ✅ `BreathingView` (surpasses WHOOP w/ haptic HRV biofeedback) | ✅ Parity+ | Done |
| | WHOOP Age / Healthspan | Biological age + **Pace of Aging** (0.x–3.x) | 🟡 `VitalityEngine` (Body Age) + `FitnessAge` — **no Pace of Aging** | ✅ Add Pace of Aging + 9-factor breakdown | High |
| **Health & Clinical** | AFib / IHRN Alerts | FDA-cleared diagnostic alerts | ❌ Intentionally excluded (`RhythmView` is non-diagnostic) | 🚫 Hard ceiling (medical device) | Regulatory |
| | Advanced Labs (Bloodwork) | Lab ordering + clinical ranges + AI synthesis | 🟡 Manual/CSV `LabBookView`, no clinical judgements | 🟡 Reference templates + AI context (non-clinical) | Medium / 🚫 (lab ordering) |
| | Women's Hormonal Insights | Cycle phase + recovery/temp context | ✅ `CycleTrackingStore` + `CyclePhaseEngine` | ✅ Expand symptom/BBT insights | High |
| **Coach & Ecosystem** | AI Coach | Turnkey GenAI coach + custom plans | 🟡 Opt-in BYOK / local LLM (`CoachView`) | ✅ Richer structured plan generation + tool context | High |
| | Third-Party Integrations | Auto-sync Strava, Peloton, TrainingPeaks, etc. | ❌ Manual GPX/FIT + Apple Health / Health Connect | ✅ Optional direct OAuth push (Strava, Intervals.icu) | High |
| | Multi-Device Cloud Sync & Web | Automatic cloud sync + `app.whoop.com` | 🟡 Manual/folder `.noopbak` + experimental one-way push | ✅ E2EE two-way sync (CloudKit / self-hosted) | High |
| | Social (Teams / Humans / Moments) | Communities, leaderboards, photo Moments | ❌ Intentionally out of scope | 🟡 Optional local Moments (photo+stat cards); 🚫 hosted social | Low priority |
| **Device & Platform** | Strap OTA Firmware Updates | Official signed firmware updates | ❌ None (`PROTOCOL_UPDATES.md`) | 🚫 Hard ceiling (signed firmware) | Cryptographic |
| | App Distribution (iOS/Android) | App Store / Play Store | ❌ Sideloaded `.ipa` (7-day re-sign) / unsigned `.apk` | 🟡 TestFlight / signed developer build (fork) | Distribution |

---

## 3. Detailed Gap Analysis

### 3.1 Strap Sensor & Hardware Decoding
- **SpO₂ (`whoop4: .none`, `whoop5: .none`):** While `WhoopStore` already creates `spo2Sample(deviceId, ts, red, ir)` for WHOOP 4.0 raw optical channels, NOOP does not yet compute a calibrated SpO₂ percentage from red/IR PPG ratios. On WHOOP 5.0/MG, optical payloads (`R20` / `R26` in `Whoop5RawOptical.swift`) are time-multiplexed and wavelength labels + calibration coefficients are not yet validated ([`docs/WHOOP5_DEEP_DATA.md`](WHOOP5_DEEP_DATA.md)).
- **WHOOP 5.0 / MG Deep Overnight Data:** Live HR works reliably, and `Whoop5RR` / `Whoop5RawImu` / `Whoop5RawOptical` / `Whoop5Config` exist, but sleep staging, overnight HRV, and skin temperature remain uneven across 5.0/MG firmware revisions (e.g., `50.41.1.0` / `50.42.1.0`). Additionally, Android's console record decoder still lags behind Swift's wrapping `u8` `console_sequence` fix.
- **WHOOP 4.0 Native Steps & Respiratory Rate:** `StepsCounter.swift` only reads native cumulative `step_motion_counter@57` on WHOOP 5.0/MG; on WHOOP 4.0, NOOP cannot yet read steps over BLE and falls back to Apple Health / Health Connect or motion estimates. Respiratory rate is computed strictly via on-device RSA from R-R intervals (`SleepStager.respRateFromRR`), leaving 4.0 `resp_rate_raw` ADC values unconverted.
- **MG ECG (`Whoop5Ecg.swift`):** Commands `123`–`127` and `139` and record layouts `R16` (18-bit raw + lead-off I/Q) and `R17` (100-slot `i16` filtered) are documented in [`docs/PROTOCOL_ECG.md`](PROTOCOL_ECG.md), but physical voltage scaling, exact sample rate, and end-to-end hardware session orchestration are not yet validated or exposed in a user-facing waveform screen.

### 3.2 Strength Trainer & Muscular Load
- WHOOP's Strength Trainer is one of its highest-value differentiators: it captures high-rate IMU (accelerometer/gyroscope) data during sets, computes rep count / velocity / **muscular load**, and merges muscular strain with cardiovascular strain so heavy lifting with low average HR still yields an accurate Strain score.
- NOOP's `LiftLog` (`LiftSessionEngine.swift`, `LiftLogStore.swift`, `LiftLogView.swift`) is an excellent gym-floor sheet for sets, reps, weight, RPE, rest timers, and Excel/CSV program import, **but**:
  1. It does not capture strap IMU bursts during working sets (`Whoop5RawImu` / 4.0 accelerometer).
  2. It does not compute muscular strain or feed muscular load into `StrainScorer.swift`.
  3. It ships no built-in exercise catalog (users must type every movement name manually) and no volume/1RM/PR progression dashboards matching WHOOP's 1- and 6-month Strength Progression views.

### 3.3 Sleep Planner & Smart Haptic Alarm
- WHOOP's Sleep Planner lets users choose a daily goal (**Peak 100%**, **Perform 85%**, **Get By 70%**) and dynamically computes bedtime and wake time from sleep need + sleep debt + daily strain, then arms the strap's haptic alarm to wake you **once you reach your sleep goal** or **when Recovery hits Green** (within a wake window).
- NOOP's `SmartAlarmView.swift` arms the strap's firmware alarm for a fixed wall-clock time only, paired with a static `WindDownNudge` evening reminder. Light-sleep smart wake only exists on Android (phone-side), not via dynamic strap firmware re-arming on iOS/macOS.

### 3.4 Healthspan & Pace of Aging
- NOOP's `VitalityEngine.swift` already implements the Gompertz all-cause-mortality log-hazard model for **Body Age** (comparable to WHOOP Age), and `FitnessAge` implements the Nes 2011 non-exercise VO₂max model.
- Missing compared to WHOOP Healthspan:
  - **Pace of Aging** (a rolling multiplier like `0.7x` or `1.4x` showing how fast your biological/vitality age is changing over the last 30–90 days).
  - Full 9-factor parity inputs (e.g., lean body mass / strength training minutes per week + HR zones 1–3 vs. 4–5 weekly minutes) and interactive "What-If" levers showing which single habit moves Body Age the most.

### 3.5 AI Coach, Integrations & Multi-Device Sync
- **AI Coach:** `CoachView.swift` works well as a chat interface with BYOK / local LLMs, but lacks structured multi-week **Action Plans** (sleep, race prep, travel jet-lag, longevity plans) persisted as trackable checklists/goals in SQLite.
- **Third-Party Integrations:** No direct OAuth sync to Strava, Intervals.icu, or TrainingPeaks (only manual GPX/FIT export and Apple Health / Health Connect).
- **Multi-Device Sync:** Users running NOOP on both iPhone and Mac (or Android + Mac) must manually pass `.noopbak` ZIP snapshots through a synced folder (which are currently unencrypted ZIPs, noted in `BackupSyncView.swift`). There is no automatic, conflict-free, encrypted sync.

### 3.6 Platform & Distribution
- **iOS Sideloading:** Free-Apple-ID AltStore/SideStore builds expire every 7 days unless refreshed, cannot use Critical Alerts for loud backup alarms, and require careful extension provisioning for HealthKit + WidgetKit + Live Activities.
- **Single-Bond BLE Constraint:** Because WHOOP hardware only holds one encrypted BLE bond, switching between the official app and NOOP requires unbonding/re-pairing—a hardware constraint that cannot be bypassed in software.

---

## 4. Phased Implementation Plan

Every phase below follows NOOP's cross-platform architecture ([`docs/CROSS_PLATFORM.md`](CROSS_PLATFORM.md)): pure protocol/storage/analytics logic lands first in Swift packages (`Packages/WhoopProtocol`, `Packages/WhoopStore`, `Packages/StrandAnalytics`) with golden-vector unit tests, then mirrors value-for-value in Kotlin (`android/app/src/main/java/com/noop/...`), and finally wires into SwiftUI (`Strand/`, `StrandiOS/`) and Jetpack Compose (`android/.../ui/`).

---

### Phase 1 — Core Sensor & Protocol Parity (WHOOP 4.0 & 5.0/MG)
**Goal:** Close the direct-from-strap data gaps so NOOP's underlying biometric inputs match the strap's hardware capabilities.

#### 1.1 Complete WHOOP 5.0 / MG Deep-Data & Cross-Platform Protocol Parity
- **Touchpoints:**
  - `Packages/WhoopProtocol/Sources/WhoopProtocol/` (`Whoop5Config.swift`, `Whoop5RR.swift`, `Whoop5RawOptical.swift`, `Whoop5RawImu.swift`, `HistoricalStreams.swift`, `Interpreter.swift`)
  - `android/app/src/main/java/com/noop/protocol/` (port wrapping `u8` `console_sequence` + latest 5.0/MG historical layout decoders)
  - `Tools/linux-capture/correlate_ground_truth.py` & `validate_spo2_candidate.py`
- **Implementation:**
  1. Finalize the 65-byte semantic configuration request encoder in `Whoop5Config.swift` (replacing the legacy 40-byte block) behind explicit capability/firmware checks.
  2. Use `correlate_ground_truth.py` across multi-firmware community HCI captures (`50.41.1.0`, `50.42.1.0`, etc.) to lock down skin-temperature, R-R interval, and motion offsets across `R18`/`R21`/`R22` records.
  3. Port the Swift console sequencing fix and all validated 5.0/MG decoders to Android Kotlin with shared JSON golden-vector tests.
  4. Promote `SleepStagerV2.swift` validation on 5.0/MG captures so overnight sleep stages and HRV reach `.full` parity with 4.0.

#### 1.2 Native WHOOP 4.0 Step Counting & Improved Respiratory Rate
- **Touchpoints:**
  - `Packages/StrandAnalytics/Sources/StrandAnalytics/StepsEstimateEngine.swift`, `StepsCounter.swift`, `SleepStager.swift`
  - `Packages/WhoopProtocol/Sources/WhoopProtocol/HistoricalStreams.swift`
  - `android/.../analytics/StepsCounter.kt`
- **Implementation:**
  1. Implement an on-device bandpass-filtered accelerometer peak/cadence step counter from WHOOP 4.0 historical gravity/accel samples (with walk/run cadence gating and per-user `stepTicksPerStep` calibration), upgrading WHOOP 4.0 steps from `.partial` (import-only) to on-device.
  2. Improve respiratory rate estimation by combining R-R interval RSA (respiratory sinus arrhythmia) with PPG baseline/amplitude modulation where optical samples exist, and investigate 4.0 `resp_rate_raw` ADC scaling against WHOOP CSV exports.

#### 1.3 Experimental On-Device SpO₂ Calibration Pipeline
- **Touchpoints:**
  - `Packages/WhoopProtocol/Sources/WhoopProtocol/OpticalExperimentAnalysis.swift`, `Whoop5RawOptical.swift`
  - `Packages/StrandAnalytics/Sources/StrandAnalytics/` (new `Spo2Estimator.swift`)
  - `Packages/WhoopStore/Sources/WhoopStore/StreamStore.swift`
- **Implementation:**
  1. For WHOOP 4.0 (`spo2Sample` table already stores `red` and `ir`), implement an AC/DC Beer-Lambert ratio-of-ratios (`R = (AC_red / DC_red) / (AC_ir / DC_ir)`) estimator during low-motion sleep windows with empirical quadratic calibration (`SpO2 = a - b·R - c·R²`) validated against user WHOOP exports.
  2. For WHOOP 5.0/MG, once `R20`/`R26` optical channel wavelengths are confirmed via ground-truth correlation, feed the same `Spo2Estimator` pipeline.
  3. Ship initially behind a clearly labeled "Experimental On-Device SpO₂" toggle until MAE vs. official exports is ≤ 1.5%.

#### 1.4 MG ECG Waveform Capture & Viewer (Non-Diagnostic)
- **Touchpoints:**
  - `Packages/WhoopProtocol/Sources/WhoopProtocol/Whoop5Ecg.swift`, `Whoop5EcgProbe.swift`
  - `Strand/BLE/BLEManager.swift`, `FrameRouter.swift`
  - `Packages/WhoopStore/Sources/WhoopStore/` (new `EcgSessionStore.swift` + SQLite migration)
  - `Strand/Screens/` (new `EcgCaptureView.swift`) + Android twin
- **Implementation:**
  1. Implement the serialized ECG session state machine specified in [`docs/PROTOCOL_ECG.md`](PROTOCOL_ECG.md): select wrist (`cmd 123`), enable live filtered `R17` (`cmd 139`) and/or raw `R16` (`cmd 126`), start generation (`cmd 124`), monitor packed status bytes `21–33` for contact/settling, record 30 s of samples, and cleanly stop + restore companion optical/IMU state.
  2. Render a 30-second lead-I style waveform with sample-index / uncalibrated amplitude axes, PDF export (for sharing with a physician), and strict non-diagnostic framing (no AFib verdict).

---

### Phase 2 — Strength Trainer Parity (Muscular Load & Exercise Catalog)
**Goal:** Upgrade NOOP's `LiftLog` from a manual workout sheet into a full Strength Trainer equivalent that measures muscular load and blends it into Day Strain.

#### 2.1 IMU-Assisted Muscular Load & Rep/Velocity Engine
- **Touchpoints:**
  - `Strand/BLE/BLEManager.swift` (enable high-rate IMU `cmd 81` + `cmd 106 [1,1]` during `LiftSessionEngine.Stage.working`, stop on rest/finish)
  - `Packages/StrandAnalytics/Sources/StrandAnalytics/` (new `MuscularLoadScorer.swift`, update `StrainScorer.swift`)
  - `Strand/Data/LiftSessionEngine.swift`, `Packages/WhoopStore/Sources/WhoopStore/LiftLogStore.swift`
  - `android/.../analytics/MuscularLoadScorer.kt`
- **Implementation:**
  1. When a user taps "Start Set" in `LiftSessionView`, start high-rate 6-axis IMU streaming (`R21` on 5.0/MG; accel stream on 4.0) and tag the IMU window with the `LiftRecordedSet` timestamps.
  2. Build `MuscularLoadScorer` to compute:
     - **Mechanical tonnage & relative intensity** (`sets × reps × weightKg`, normalized by user bodyweight and RPE / %1RM).
     - **IMU kinematic load** (root-mean-square acceleration, concentric impulse, estimated rep count, and velocity-loss / fatigue proxy across the set).
     - **Muscular Strain (0–100 / 0–21)** using a logarithmic curve matching `StrainScorer`.
  3. Blend cardiovascular strain + muscular strain in `StrainScorer.swift` using a non-linear combination (so heavy low-HR lifting meaningfully raises Workout & Day Strain without double-counting high-HR cardio).

#### 2.2 Built-In Exercise Library & Strength Progression Analytics
- **Touchpoints:**
  - `Packages/WhoopStore/Sources/WhoopStore/` (bundled `exercises_catalog.json` with 200+ exercises, movement patterns, equipment, primary/secondary `LiftMuscle` mappings)
  - `Strand/Screens/LiftLogView.swift`, `LiftExercisePicking.swift` (new `LiftProgressionView.swift`)
  - Android Compose equivalents in `android/.../ui/`
- **Implementation:**
  1. Ship a curated, searchable, offline exercise catalog (preserving custom free-text exercise names for backward compatibility with spreadsheet import).
  2. Add 1-month, 6-month, and All-Time **Strength Progression** views: estimated 1RM (Epley/Brzycki), per-exercise personal bests (PRs), weekly volume per muscle group (with front/back anatomical heat map), and cardiovascular vs. muscular strain split per workout.

---

### Phase 3 — Sleep Planner, Dynamic Smart Alarm & Healthspan ("Pace of Aging")
**Goal:** Close the daily coaching loop for sleep and long-term longevity tracking.

#### 3.1 Full Sleep Planner (Peak / Perform / Get By)
- **Touchpoints:**
  - `Packages/StrandAnalytics/Sources/StrandAnalytics/` (new `SleepPlannerEngine.swift`, integrating `SleepDebt.swift`, `CircadianEngine.swift`, and `StrainScorer.swift`)
  - `Strand/Screens/SmartAlarmView.swift`, `SleepView.swift`
  - `android/.../analytics/SleepPlannerEngine.kt`
- **Implementation:**
  1. Calculate nightly **Sleep Need** = `personalBaselineNeed + strainAdjustment(dayEffort) + repayableSleepDebt - napCredit`.
  2. Add goal modes: **Peak (100% of need)**, **Perform (85%)**, and **Get By (70%)**.
  3. Output exact recommended bedtime, wake time, and sleep-consistency target window, feeding both `BodyClockDialCard` and `WindDownNudge`.

#### 3.2 Dynamic Haptic Smart Alarm (Wake on Sleep Goal / Light Sleep)
- **Touchpoints:**
  - `Strand/BLE/BLEManager.swift`, `Packages/WhoopProtocol/Sources/WhoopProtocol/HapticClock.swift`
  - `Strand/Screens/SmartAlarmView.swift`
  - `android/.../alarm/`
- **Implementation:**
  1. Keep the strap's firmware alarm armed at the user's **latest wake time** (hard fail-safe even if the phone disconnects).
  2. Add optional **Smart Wake Modes** when the phone/Mac maintains a background BLE connection overnight:
     - **Sleep Goal Met:** Periodically check accumulated sleep duration against the Sleep Planner target; once met (within the user's earliest–latest window), trigger an immediate haptic buzz (`HapticPayloads`) and disarm the later firmware alarm.
     - **Light-Sleep Window:** Detect transition out of Deep/REM into Light/Wake within the last 20–30 minutes before the latest wake time and buzz the strap.
     - **In the Green:** Compute provisional morning Recovery from overnight HRV/RHR; buzz once Recovery crosses the Green threshold (≥ 67%) inside the wake window.

#### 3.3 Healthspan: Pace of Aging & Interactive Levers
- **Touchpoints:**
  - `Packages/StrandAnalytics/Sources/StrandAnalytics/VitalityEngine.swift`
  - `Strand/Screens/` (new `HealthspanView.swift`) + Android twin
- **Implementation:**
  1. Expand `VitalityEngine.Inputs` to include weekly HR Zone 1–3 minutes, weekly HR Zone 4–5 minutes, weekly strength training minutes (from `LiftLogStore`), and lean body mass (from Apple Health / Lab Book).
  2. Compute **Pace of Aging** (e.g., `0.5x` – `3.0x`) from the rolling 30-day vs. 180-day slope of the composite Gompertz log-hazard score.
  3. Add an interactive **"What-If" Simulator** showing how +15 min sleep consistency, +2,000 steps, or +2 strength sessions/week shifts Body Age and Pace of Aging.

---

### Phase 4 — Structured AI Coach Plans, Lab Book Enhancements & Integrations
**Goal:** Match WHOOP's actionable coaching and ecosystem convenience while keeping every cloud feature strictly opt-in.

#### 4.1 Structured AI Coach Action Plans
- **Touchpoints:**
  - `Strand/AI/`, `Strand/Screens/CoachView.swift`
  - `Packages/WhoopStore/Sources/WhoopStore/CoachMessageStore.swift` (new `coachPlan` table)
  - `android/.../ai/`
- **Implementation:**
  1. Expand the Coach context payload (opt-in summary only) to include 30-day trends, Fitness Age / Pace of Aging, recent Lift Log volume, active cycle phase, and Lab Book markers.
  2. Add structured JSON tool-output support so the Coach can generate and save trackable **Action Plans** (e.g., 4-week sleep consistency plan, marathon taper, jet-lag shift) that surface daily targets on `TodayView`.

#### 4.2 Lab Book Reference Templates & Trend Context
- **Touchpoints:**
  - `Strand/Screens/LabBookView.swift`, `Packages/WhoopStore/Sources/WhoopStore/LabMarkerStore.swift`
- **Implementation:**
  1. Ship optional, user-editable standard reference-range presets for common blood biomarkers (ApoB, HbA1c, hs-CRP, Vitamin D, Ferritin, Lipid Panel, Thyroid) clearly labeled as general population ranges—never clinical diagnoses.
  2. Add PDF lab-report OCR / structured extraction (on-device Vision / ML Kit) so users can import Quest/LabCorp/clinic PDFs without manual CSV formatting.

#### 4.3 Optional Direct Third-Party Integrations & Encrypted Multi-Device Sync
- **Touchpoints:**
  - `Packages/StrandImport/` & new `Packages/StrandSync/`
  - `Strand/Screens/BackupSyncView.swift`, `DataSourcesView.swift`
  - `android/.../push/`
- **Implementation:**
  1. **Encrypted Backups & Sync:** Encrypt `.noopbak` snapshots with AES-256-GCM (user passphrase / Keychain key) and add incremental CRDT or timestamped-row merge sync over iCloud Drive / CloudKit (Apple) and Syncthing / WebDAV / self-hosted endpoint (cross-platform), turning the current one-way push ([`docs/PUSH_PROTOCOL.md`](PUSH_PROTOCOL.md)) into optional two-way multi-device sync.
  2. **Direct Workout Connectors (Opt-In):** Add optional user-authorized OAuth2 uploaders for **Strava** and **Intervals.icu** (auto-pushing FIT/GPX + HR + Lift Log workouts on completion), plus automatic HealthKit / Health Connect background write-back.
  3. **Local Moments (Optional):** Allow attaching a photo + Recovery/Strain/Workout stat card overlay (`ShareLink` / PNG export) stored locally in SQLite for users who miss WHOOP Moments.

---

### Phase 5 — Platform Polish, Distribution & Background Reliability
**Goal:** Eliminate day-to-day friction on iOS and Android so NOOP feels as dependable as a first-party companion app.

1. **iOS Signed Distribution (Fork-Specific):** If this fork is distributed under a paid Apple Developer account (TestFlight / App Store), enable:
   - No 7-day AltStore/SideStore re-signing expiry.
   - Reliable `bluetooth-central` CoreBluetooth state restoration (`CBCentralManagerOptionRestoreIdentifierKey`) for overnight background offload and Smart Wake.
   - Seamless HealthKit + WidgetKit + Live Activity entitlements out of the box.
2. **Android Signed Release & Foreground BLE Stability:** Publish signed release APKs with reproducible builds and battery-optimization guidance for uninterrupted overnight smart-alarm and offload reliability.
3. **Validation Harness:** Maintain a continuous benchmark suite using `Tools/linux-capture/correlate_ground_truth.py` and anonymized paired exports so every scoring change (Recovery, Strain, Sleep, SpO₂, Muscular Load) is quantitatively measured against real WHOOP exports without ever copying proprietary code.

---

## 5. Hard Ceilings — What Cannot Reach 1:1 Parity

Even with full execution of Phases 1–5, four boundaries remain fundamentally out of reach for any independent companion app:

1. **Signed Strap Firmware Updates (OTA) & Certificate Auth:** Both WHOOP 4.0 and 5.0/MG verify cryptographic signatures on firmware images and authorization certificates ([`docs/PROTOCOL_UPDATES.md`](PROTOCOL_UPDATES.md)). NOOP cannot and should not attempt to flash unsigned firmware or brick straps.
2. **Cuffless Blood Pressure Insights (WHOOP MG):** Requires proprietary PPG-to-BP clinical calibration models trained on cuff-validated cohorts and regulatory clearance.
3. **Clinical Medical Claims (AFib / IHRN Alerts & Lab Ordering):** Providing diagnostic arrhythmia alerts or ordering clinical blood panels crosses into regulated medical-device (FDA/CE) and healthcare-provider territory. NOOP should strictly preserve non-diagnostic framing for `RhythmView`, `EcgCaptureView`, and `LabBookView`.
4. **Simultaneous Dual-App Bonding & Official WHOOP Cloud:** WHOOP straps hold only one encrypted BLE bond at a time, so the official app and NOOP cannot stay bonded simultaneously, and NOOP cannot read/write WHOOP's proprietary servers or social network (`Teams`, `WHOOP Humans`).
