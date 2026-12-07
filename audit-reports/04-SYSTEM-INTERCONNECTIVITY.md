# 04 — System Interconnectivity & Personal Fitness Intelligence Architecture

## 1. Current Data Flow Map (Verified from Source)

```mermaid
flowchart LR
    subgraph Storage["Local Storage (Fragmented)"]
        SP["SharedPreferences<br/>gymmane_v1 (Monolithic JSON)"]
        HDB["SQLite<br/>sovereign-heart.db<br/>(sessions/samples/events/checkins)"]
        HC["Android Health Connect<br/>(HealthBridge.kt)"]
        FS["App Media Files<br/>(Photos/Videos/Alarms)"]
    end

    subgraph Inputs["Data Producers"]
        SESS["SessionScreen<br/>Sets/Reps/Kg/RPE/RIR"]
        POLAR["Polar H10 BLE<br/>1Hz BPM + Battery"]
        RCHK["ReadinessScreen<br/>1-5 Sleep/Energy/Stress"]
        PCHK["SovereignHeartScreen<br/>Sleep hrs / Resting HR"]
        NUTR["NutritionScreen<br/>FoodLog / Meals / Fasts"]
        BIO["LongevityScreen<br/>23 Biomarkers"]
        MEAS["MeasuresScreen<br/>Bodyweight / Circumf."]
    end

    subgraph Consumers["Intelligence Consumers"]
        TI["TrainingIntelligence<br/>(5.0)"]
        WP["SovereignWorkoutPanel<br/>& HeartCoach"]
        NI["NutritionReview<br/>(6.1)"]
        FI["FastingIntelligence<br/>(6.2)"]
        WI["WeeklyIntelligence &<br/>Command Center (7.0)"]
        RECAP["Recap / Progress"]
    end

    SESS --> SP
    RCHK --> SP
    NUTR --> SP
    BIO --> SP
    MEAS --> SP
    POLAR --> HDB
    PCHK --> HDB

    SP --> TI
    SP --> WP
    SP --> NI
    SP --> FI
    SP --> WI
    SP --> RECAP
    HDB -->|"Live BPM + 20s/60s window"| WP
    HDB -.->|"ONLY hrAvg/hrMax on finish"| SP
    HC -.->|"Sleep/Steps ONLY"| RECAP
```

---

## 2. Cross-Module Integration Matrix (11 Required Links)

| Link | Status | Source Evidence (Verified Reads) | What Is Missing / Broken |
|---|---|---|---|
| **Training ↔ Nutrition** | **Partial (Read-only in Weekly)** | `sovereign_command_center.dart:24-28` displays both side-by-side in `WeeklyIntelligence`. | Zero feedback loop: `NutritionReview` never sees training volume/frequency (e.g., training days vs rest days kcal/protein); `TrainingIntelligence` never flags prolonged energy deficit. |
| **Training ↔ Recovery** | **Partial** | `sovereign_training_screen.dart:101-104` reads `fit.readinessFor(now)` into `TrainingIntelligence.evaluate()`. | Bug W04: `_recovered` defaults to `false` every open. Upstream `RecoveryScreen` (mobility/breathing) is **completely disconnected** from `DailyReadiness` and `SessionScreen`. |
| **Polar ↔ Workout Sessions** | **Partial (Fragile)** | `sovereign_workout_link.dart:51-126` tags `events` in `sovereign-heart.db` and writes `hrAvg`/`hrMax` to `LoggedSession` on finish. | A04 async race; BLE disconnect aborts recording; `CircuitScreen` has no Polar link; raw HR samples aren't viewable inside `HistoryScreen` session detail. |
| **Heart Rate ↔ Rest Timers** | **MISSING** | `SovereignHeartBridge.kt:435-473` computes 60s HR drop; `workout_state.dart:1284` runs fixed countdown `s.restEndsAt`. | **Zero connection.** `ObservedRecovery` only prints a text sentence in `SovereignWorkoutPanel`; it never notifies or extends/shortens `RestAlarm`. |
| **RPE/RIR ↔ Progressive Overload** | **Partial (Inconsistent)** | `training_intelligence.dart:66-72` checks `rpe <= 8`; `sovereign_workout_panel.dart:183-189` checks `rpe <= 8` (buggy A08); `weekly_intelligence.dart:17-26` checks `prescription` reps/weight (not RPE). | **3 separate evaluators** (`Progression`, `SovereignWorkoutPanel`, `TrainingIntelligence`) with conflicting rules. RIR is stored on sets (`LoggedSet.rir`) but **never read** by `TrainingIntelligence` or `HeartCoach`! |
| **Readiness ↔ Training Recommendations** | **Partial** | `sovereign_training_screen.dart:103` passes `readiness?.cautious` & `symptoms` to `TrainingIntelligence`. | `SessionScreen` / `SovereignWorkoutPanel` **never reads** `DailyReadiness` — a user who logged `symptoms: true` or `sleep: 1/5` on `ReadinessScreen` gets zero caution banner when starting a workout! |
| **Sleep ↔ Recovery** | **FRAGMENTED (4 Stores)** | 1) `HealthMetric.sleep` (`health_state.dart` -> `recap_screen.dart:1325` only)<br>2) `LoggedSession.sleep` (`report_content.dart:293`)<br>3) `sovereign-heart.db` `checkins.sleep` (`sovereign_heart_screen.dart:174`, **read nowhere else**)<br>4) `DailyReadiness.sleep` (`daily_readiness.dart:3`, 1–5 scale) | **4 incompatible sleep stores** that never talk to each other. Polar screen sleep hours are completely orphaned from Readiness, Recovery, and Command Center. |
| **Nutrition ↔ Body Composition** | **Partial** | `nutrition_intelligence_screen.dart:22` feeds `fit.bodyweight` into `NutritionReview.compute()`. | Waist circumference and body-fat % from `MeasuresScreen` (`fit.measures`) are **unused**; cannot distinguish water/muscle gain from fat gain. |
| **Fasting ↔ Training Schedule** | **Partial (Descriptive)** | `fasting_intelligence.dart:55-80` (`compareStarts`) classifies past workouts as `during` / `afterMeal` / `unknown`. | `FastScheduleDay` weekly plan is never cross-checked against scheduled workout days (`fit.routines`); exact 12:00 meals are dropped as `unknown` (D03). |
| **Biomarkers ↔ Longevity** | **Implemented (Isolated)** | `longevity_screen.dart:26-38` displays `fit.biomarkerRecords` with `previousComparable()` same-unit delta. | Completely isolated silo: `restingHr` biomarker doesn't sync with `sovereign-heart.db` `checkins.resting` or `HealthMetric.restingHeartRate`; biomarkers are absent from `WeeklyIntelligence` / `CommandCenter` summary. |
| **Weekly Intelligence ↔ Command Center** | **Implemented** | `sovereign_command_center.dart:26-59` computes current vs prior 7 completed days and copies report to clipboard. | Omits Polar HR summary, sleep hours, bodyweight delta, and biomarker updates; recomputes synchronously inside `build()`. |

---

## 3. Data Collected but Underutilized, Redundancies & Inconsistencies

1. **Orphaned / Underutilized Data:**
   - `sovereign-heart.db` `checkins` (`sleep`, `energy`, `resting`) — stored in native SQLite, shown only in a small list on `SovereignHeartScreen`, never read by Readiness, Training, or Command Center.
   - `sovereign-heart.db` `samples` & `events` — rich per-second HR + set markers, never charted on `HistoryScreen` or `ProgressScreen`.
   - `LoggedSet.rir` — captured during workouts and displayed in `CommandCenter`, but ignored by `TrainingIntelligence` and `HeartCoach`.
   - `fit.measures` (waist, chest, arms, body fat %) — ignored by `NutritionIntelligence`.
   - `HealthMetric.sleep` & `HealthMetric.restingHeartRate` — fetched from Health Connect but never offered to pre-fill `DailyReadiness` or `Longevity`.
2. **Redundant Calculations:**
   - 3 progression evaluators (`Progression`, `TrainingIntelligence`, `SovereignWorkoutPanel.repeatedSuccess`).
   - Multiple session-sorting passes inside `build()` (`sovereign_command_center.dart:30`, `training_intelligence.dart:46`, `sovereign_training_screen.dart:94`).
3. **Inconsistent Definitions:**
   - Week boundaries: `WeeklyIntelligence` uses rolling 7 completed local days (`now-7..now-1`), while upstream `StatsState` / `HomeScreen` use calendar weeks (Mon–Sun or Sun–Sat per user setting).
   - Units: `SovereignWorkoutPanel` (L227) and `SovereignCommandCenter` (L83, L99-100) hardcode `'kg'` even if the user selected `'lb'` in Settings!

---

## 4. Proposed Coherent Offline Fitness Intelligence Architecture

**Design Principles:** 100% local SQLite + Dart compute, zero cloud/network, zero unvalidated medical scores or diagnoses, strictly descriptive & conservative advisory rules.

```mermaid
flowchart TB
    subgraph UnifiedStore["Unified Local Store (SQLite WAL + Versioned Snapshots)"]
        DB_W["Workouts, Routines, Sets (RPE/RIR/Tempo)"]
        DB_H["Polar HR Sessions, Batched Samples, Events"]
        DB_S["Daily Signals: Sleep (hrs+1-5), Readiness, Resting HR"]
        DB_N["Nutrition, Fasts, Bodyweight, Waist/Measures"]
        DB_B["Biomarkers & Functional Tests"]
    end

    subgraph Engine["Sovereign Local Intelligence Hub (Cached, Isolate-backed)"]
        P["Single Progression Engine<br/>(TrainingIntelligence + RIR/RPE + Readiness gate)"]
        R["Smart Rest Advisor<br/>(Wall-clock RestAlarm + Observed HR Drop)"]
        N["Adaptive Nutrition & Composition<br/>(28d Kcal + Weight + Waist + Training Days)"]
        W["Weekly & Command Center Digest<br/>(Memoized 7d vs 7d + Polar + Sleep + Plan Adherence)"]
    end

    UnifiedStore --> Engine
    Engine --> UI["Cohesive Dark-Glass UI (25 Locales, Unit-Aware kg/lb)"]
```

**Concrete High-Value Integrations (Zero Medical Overreach):**
1. **Unify Sleep & Resting HR**: Deprecate duplicate `sovereign-heart.db` `checkins` input in favor of one `DailyReadiness` + optional sleep hours & resting HR (optionally pre-filled from Health Connect when user-enabled).
2. **Single Progression Source of Truth**: Wire `TrainingIntelligence.evaluate()` into `SovereignWorkoutPanel` (fixing A08) and accept either RPE (`≤ 8`) or equivalent RIR (`≥ 2`).
3. **Readiness-Aware Session Start**: When `DailyReadiness.cautious == true` or `symptoms == true`, show a dismissible conservative caution pill on `SessionScreen` (suggesting deload/technique focus or a mobility session from `RecoveryScreen`).
4. **True Advisory Smart Rest**: When Polar is connected and rest timer is running, display live BPM + observed drop since `set_done` and highlight a gentle "HR settled" indicator (never overriding user-selected rest duration).
5. **Unit-Aware & Memoized Command Center**: Respect user `kg`/`lb` preference everywhere, and cache `WeeklyIntelligence` keyed by `(dayKey, stateVersion)`.
