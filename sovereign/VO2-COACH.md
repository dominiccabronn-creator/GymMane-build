# VO₂max Coach

Open the Sovereign heart screen, connect a Polar sensor and save your personal HRmax. Optionally enter a pulse alert ceiling and complete today's check-in. Select **VO₂max Coach**. The coach reads the existing BLE heart channel. It does not start a separate raw recording. Keep the coach in the foreground. Start and resume require a connected sensor and live pulse.

## Outdoor running and cycling with phone GPS

1. Select **Running → Outdoors · GPS** or select **Cycling**, which enables GPS on selection. For Romanian, use **Alergare → Exterior · GPS** or **Bicicletă**. Check the switch before each outing. Leave it off on a treadmill. **Indoor bike**, **AirBike**, **Jump rope** and **Rowing machine** do not use location.
2. Tap **Allow location** and grant precise location while using the app. If Android only grants approximate location, use **Open settings** to change it. If phone location is off, enable it in settings. Carry the phone with you and wait under open sky.
3. **GPS ready** (**GPS pregătit**) requires two consecutive fresh satellite fixes with estimated horizontal accuracy of 15 m or better. The number of satellites used is shown when available. Start and Resume also respect the existing Polar, HRmax and safety checks. Guided workouts can still use the separate timer-only button without a sensor.
4. Distance includes active warm-up, work, recoveries and cool-down. The first point after Start or Resume sets a new origin. Pauses never add a connecting line. If GPS is weak or missing for five seconds, distance freezes until usable fixes return. The heart-rate coach continues unless its own safety checks pause it. Gaps are marked as partial distance. Backgrounding pauses the workout and releases GPS. Keep the screen open.
5. Free monitoring can be saved with **Pause → Finish and save**. Completed Polar reports keep only aggregate `distanceMeters` and `distancePartial` in history, backup and JSON export. Timer-only sessions show distance during exercise and on completion without creating a heart-rate report. No route, coordinates or satellite identifiers are stored. No map service, network permission or background location is needed.

The phone supplies GPS. Verity Sense supplies heart rate. Distances are estimates. Weak reception, corners and very slow movement can reduce accuracy. Implausible jumps and small displacements near the accuracy floor are filtered.

### Outdoor device checks

- With phone location disabled or approximate, check the instructions and blocked Start, then enable precise location and confirm that the first fix alone does not unlock Start.
- Compare a measured open-air route on foot and by bike. Check stationary drift, distance after a pause with movement, loss and reacquisition of GPS, and a Polar disconnect. Confirm that returning from the background requires a fresh fix and manual resume.
- Finish and rate a free session. Verify distance in history and exported JSON with no position fields. Verify that dismissing Coach and switching to an indoor activity release location access.

## Jump rope, rowing machine and AirBike

1. In **VO₂max Coach**, choose **Jump rope**, **Rowing machine** or **AirBike**. In Romanian, open **Antrenor VO₂max** and select **Sărit coarda**, **Aparat de vâslit** or **AirBike**.
2. Leave **Free monitoring** selected and tap **Start** when ready. The timer begins immediately. Warm up and cool down at your own pace. For guided work, select **Zone 2** or an interval programme before starting.
3. Keep the screen open. The live view shows pulse, percentage of configured HRmax, current zone, active time, average and peak HR, time in Z2 and time in each zone. Optional offline voice announces zone changes with at least 12 seconds between routine cues. The personal ceiling and signal checks still pause the timer.
4. Tap **Pause → Finish and save** (**Pauză → Încheie și salvează**) after at least one measured second. You can save the recorded portion even after losing contact with Polar. To continue a set after a break, tap **Resume**. Paused time is excluded. The app saves the session automatically at two hours of active monitoring.

The Bluetooth heart-rate channel supplies pulse. It cannot count jumps, strokes or pedal revolutions, measure machine distance or watts, or control resistance. Each activity has its own weekly Z2 total, including separate totals for AirBike and Indoor bike. Free sessions have no prescribed pace, recovery test or progression suggestion. Their JSON fields `targetSec` and `aboveSec` represent time in Z2 and in Z3–Z5 respectively.

## Guided programmes

Guided programmes include ten minutes of warm-up and five minutes of cool-down. Targets are percentages of configured HRmax, capped below the personal alert threshold. They are training references rather than medical limits.

| Session | Work | Active recovery | Work target |
| --- | --- | --- | --- |
| Norwegian 4 × 4 | Four 4-minute efforts | 3 minutes between efforts | 85–95% |
| 30 / 30 | 30 seconds | 30 seconds | 75–85% |
| 60 / 60 | 60 seconds | 60 seconds | 75–85% |
| Zone 2 | 10–60 minutes | None | 60% to below 70% |
| Progressive | 90 seconds | 90 seconds | 75–85% |

The [NTNU CERG reference](https://www.ntnu.edu/cerg/advice) describes the 4 × 4 schedule. The other presets, recovery rules and round suggestions are software heuristics. All six activities support guided programmes. Opt into a five-minute extension for steady sessions or one additional round for adjustable intervals. The suggestion compares the two latest sessions in the same sport and protocol within 42 days, at least 12 hours apart, with matching dose and HR limits. It checks perceived effort, interruptions, time above target, extended recovery and the pulse drop at 60 seconds. Steady efforts also require at least 70% of work time in target. These are conservative software heuristics. The 4 × 4 structure stays fixed. The current daily readiness check can restrict hard sessions. Short intervals do not prompt an increase based on low pulse.

Recovery uses the upper end of zone 2, lowered to the midpoint between resting pulse and HRmax when that is lower. The app adds up to three 30-second extensions, then waits for recovery and manual resume. Loss of signal, a personal ceiling alert or a background transition pauses the session. The Android voice option requires an installed offline voice in the current Sovereign language. The screen remains the primary guide.

## Running and indoor cycling in Zone 2

On Android 12 or later, go to **Settings → General → Sovereign · Cardio & Longevity**. Put the sensor in heart-rate mode, allow Nearby Devices, scan and select your sensor. Save HRmax, then open **VO₂max Coach → Running or Indoor bike → Zone 2**. In Romanian the choices are **Antrenor VO₂max → Alergare / Bicicletă fitness → Zona 2**. Enable the offline voice before starting if you want to hear changes without watching the screen.

The beginner preset lasts 30 minutes. Warm up easily for 10 minutes, do 15 minutes of steady work and cool down for 5 minutes. Only the work phase shows a target band. For example, an HRmax of 180 gives 108–125 bpm. An alert at 120 reduces this to 108–119 bpm. The large zone label still describes the current pulse as a fraction of HRmax. **Time on target** counts work seconds within the effective limits. **Phase time left** counts down the current phase.

| Polar reading during work | Running | Indoor bike |
| --- | --- | --- |
| Below target | Let the reading settle. If talking feels easy, gently increase pace when prompted. | Keep resistance steady and try slightly faster pedalling when prompted. |
| On target | Hold a conversational pace. | Keep pedalling steadily. |
| Above target | Slow down or walk. | Reduce resistance and pedal more easily. |

An increase cue requires 20 consecutive seconds in Zone 1. A pause resets that counter. The cue is withheld during a cautious check-in and the last 30 seconds of work. These are coaching heuristics. The coach uses heart rate for guidance. It cannot measure cadence, control the bike or determine how much fat you burn.

Adjust the optional resistance level to match the bike dial. The report stores the planned level, and the coach compares sessions with matching settings. The weekly zone time is separate from outdoor cycling and includes all phases.

The coach checks the sensor once per second. It pauses on a missing pulse, a sample older than 2.5 seconds, a disconnect or a personal alert. Check sensor contact if the pulse disappears. For a disconnected sensor, tap **Reconnect Polar** to retry the last device without abandoning the session. A separate raw recording has its own automatic retry. Wait for a live reading below your alert, then tap **Resume** when ready. To discard the session, choose **Pause → Stop without saving**.

## Data

Saved sessions contribute zone seconds. Guided sessions also record active cool-down heart rate drops at 60 and 120 seconds relative to the final work pulse. Interrupting cool-down suppresses remaining recovery measurements. Z0 covers readings below 50%. The 7-day and 30-day totals compare consecutive rolling periods. **Stop without saving** discards the Coach report. Reports use the existing app persistence and backup path under vo2Coach, capped at 365 entries including walk tests. Delete individual records in the history. Existing Polar recordings are separate.

The optional [Rockport field test](https://pubmed.ncbi.nlm.nih.gov/3600239/) uses the [relative equation](https://my.usiouxfalls.edu/ICS/icsfs/Rockport_Test.pdf). Confirm the profile and manually enter a measured, level, one-mile brisk walk time and finishing heart rate. The calculator limits use to ages 30–69. It stores the estimate and date, not the input form. A change in the estimate can reflect test conditions. Ordinary training sessions never generate a VO₂max value.

The last seven days show time in zone 2 for the selected activity. The JSON export contains labelled reports for all six activities, including configured HR limits, resting pulse when available and optional RPE. Older unlabelled entries remain in overall totals. For weight management the coach highlights consistent aerobic activity at a conversational pace. See [CDC guidance](https://www.cdc.gov/healthy-weight-growth/physical-activity/index.html).

## Android review

- Exercise both languages with and without a local TTS voice. Check that alerts override phase cues.
- Record a short free set for each new activity. Pause, save and verify the activity, elapsed time, mean, peak and zone breakdown in local history.
- Confirm that disconnect, screen lock and exceeding the ceiling pause the timer. Verify explicit resume.
- On a stationary device, test loss of contact and a power cycle with and without raw recording. Confirm the coach drops stale readings, preserves work time, and only offers a manual retry when the connection is idle.
- Check the running and indoor bike prompts on either side of the displayed limits, including a ceiling that cuts into Zone 2. Use synthetic values for threshold checks.
- Complete an interval session, check recovery and zone totals, restart the app and verify restore using a disposable test profile.
- Run flutter test test/vo2_coach_test.dart in the assembled app.
