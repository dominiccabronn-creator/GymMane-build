# VO₂max Coach

Open the Sovereign heart screen, connect a Polar sensor and save your personal HRmax. Optionally enter a pulse alert ceiling and complete today's check-in. Select **VO₂max Coach**. The coach reads the existing BLE heart channel. It does not start a separate raw recording. Keep the coach in the foreground. Start and resume require a connected sensor and live pulse.

## Programmes

All sessions include ten minutes of warm-up and five minutes of cool-down. Targets are percentages of configured HRmax, capped below the personal alert threshold. They are training references, not medical limits.

| Session | Work | Active recovery | Work target |
| --- | --- | --- | --- |
| Norwegian 4 × 4 | Four 4-minute efforts | 3 minutes between efforts | 85–95% |
| 30 / 30 | 30 seconds | 30 seconds | 75–85% |
| 60 / 60 | 60 seconds | 60 seconds | 75–85% |
| Zone 2 | 10–60 minutes | None | 60% to below 70% |
| Progressive | 90 seconds | 90 seconds | 75–85% |

The [NTNU CERG reference](https://www.ntnu.edu/cerg/advice) describes the 4 × 4 schedule. The other presets, recovery rules and round suggestions are software heuristics. Choose running, cycling or indoor magnetic cycling in Coach. Opt into a five-minute extension for steady sessions or one additional round for adjustable intervals. The suggestion compares the two latest sessions in the same sport and protocol within 42 days, at least 12 hours apart, with matching dose and HR limits. It checks perceived effort, interruptions, time above target, extended recovery and the pulse drop at 60 seconds. Steady efforts also require at least 70% of work time in target. These are conservative software heuristics. The 4 × 4 structure stays fixed. The current daily readiness check can restrict hard sessions. Short intervals do not prompt an increase based on low pulse.

Recovery uses the upper end of zone 2, lowered to the midpoint between resting pulse and HRmax when that is lower. The app adds up to three 30-second extensions, then waits for recovery and manual resume. Loss of signal, a personal ceiling alert or a background transition pauses the session. The Android voice option requires an installed offline voice in the current Sovereign language. The screen remains the primary guide.

## Indoor magnetic bike

Selecting the indoor bike opens a 30-minute steady session with 10 minutes of easy warm-up, 15 minutes of work and 5 minutes of easy cool-down. Adjust duration to suit your fitness. Set the optional resistance number to match the bike dial. The rider adjusts the dial manually. The report stores the planned level, and the coach compares sessions with matching settings. The weekly zone time is separate from outdoor cycling.

## Data

Completed sessions contribute zone seconds and active cool-down heart rate drops at 60 and 120 seconds relative to the final work pulse. Interrupting cool-down suppresses remaining recovery measurements. Z0 covers readings below 50%. The 7-day and 30-day totals compare consecutive rolling periods. Stopping early discards the Coach report. Reports use the existing app persistence and backup path under vo2Coach, capped at 365 entries including walk tests. Delete individual records in the history. Existing Polar recordings are separate.

The optional [Rockport field test](https://pubmed.ncbi.nlm.nih.gov/3600239/) uses the [relative equation](https://my.usiouxfalls.edu/ICS/icsfs/Rockport_Test.pdf). Confirm the profile and manually enter a measured, level, one-mile brisk walk time and finishing heart rate. The calculator limits use to ages 30–69. It stores the estimate and date, not the input form. A change in the estimate can reflect test conditions. Ordinary training sessions never generate a VO₂max value.

The last seven days show minutes in zone 2 for the selected activity. The JSON export contains all labelled running and cycling reports, including configured HR limits, resting pulse when available and optional RPE. Older unlabelled entries remain in overall totals. For weight management the coach highlights consistent aerobic activity at a conversational pace. See [CDC guidance](https://www.cdc.gov/healthy-weight-growth/physical-activity/index.html).

## Android review

- Exercise both languages with and without a local TTS voice. Check that alerts override phase cues.
- Confirm that disconnect, screen lock and exceeding the ceiling pause the timer. Verify explicit resume.
- Complete an interval session, check recovery and zone totals, restart the app and verify restore using a disposable test profile.
- Run flutter test test/vo2_coach_test.dart in the assembled app.
