# Sovereign Android — development priorities and release gates

Scope: Android only. No iOS port. Cumulative functionality; offline operation, no subscriptions or tracking. Preserve working releases and do not replace the original exercise library with unreviewed generated media.

| Priority | Work and acceptance |
|---|---|
| P0 Stability | Preserve full and focused regression tests; confirm APK build, permission and signature gates; bounded text import; review lifecycle and storage errors; real-device smoke checks. |
| P0 Data sovereignty | Permanent signing via owner-controlled keystore secrets; never generate or expose a persistent password in logs; encrypted, authenticated backup with explicit recovery and tamper tests; keep existing backup restoration compatible until migration is verified. |
| P1 Motion Lite | Existing vector assets unchanged, 2.4 s demo cycle, subtle shading, shorter crossfade and reduced motion support; verify on device. No 3D production requirement. |
| P1 Polar | Standard BLE heart rate, local recording and reconnect state machine; simulate missing/stale/disconnected samples; hardware tests are mandatory once the owner has Verity Sense. No physiological conclusions from missing signal. |
| P2 Custom Workout | Exact routine plans, target vs actual, per-set tempo and RPE/RIR, explicit zero weights, robust editing and persistence. Preserve prior routine schemas. |
| P2 Training Intelligence | Compare comparable sessions, volume, progression and fatigue trends. Suggestions only; no automatic unsafe load increases based on heart rate alone. |
| P3 Longevity | Local dated biomarker entries, units, reference ranges, mobility and recovery records; no diagnosis or automatic medical decisions. |
| P3 Nutrition and Fasting | Improve existing nutrition and fasting workflows; preserve history and data validation, avoid prescriptive extreme targets. |

Current change: bounded Android text-import reader rejects oversized input after at most 2,000,001 bytes rather than allocating the complete stream. Standalone Kotlin tests cover boundaries, UTF-8 bytes, infinite stream, zero-length bulk reads and IO failures; local JVM test passed. Android compile and on-device acceptance remain pending.

Workflow branch feature/stability-foundation is based on Motion Lite; no changes to main. Motion Lite release build must pass independently. Never claim that device BLE, encryption, or new features are validated from CI alone.
