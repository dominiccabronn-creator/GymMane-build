# Sovereign 7.0 cumulative implementation — preview, not a validated release

Eight stacked PRs cover the first usable implementation of each roadmap phase, based on the verified Stability Foundation.
- 5.0 local advisory progression with matching plan, two comparable sessions and RPE.
- 5.1 persisted manual readiness, no validated score.
- 5.2 exact-mode targets for tempo/RIR/rest, immutable plan snapshot and optional manual work timer.
- 5.3 observed pulse difference near 60 seconds with matched markers and signal coverage; no automatic recovery clearance.
- 6.0 manual biomarker and functional journal, source/reference and same-unit comparison.
- 6.1 28-day confirmed nutrition review and approximate maintenance, meal protein distribution and saved recipe review.
- 6.2 flexible weekly fasting planning, explicit meal-based synchronization and descriptive timing classification.
- 7.0 local dashboard, two weekly periods, snapshot comparison and clipboard report.

Not complete: automatic BLE reconnect, actual hardware acceptance, clinically validated HRV/VO2max, smart recipe optimization, comprehensive micronutrient completeness model, automatic adaptive training periodization, encrypted backup, permanent APK signing, end-to-end testing on a phone. No medical diagnosis, cloud, subscription, new runtime package or networking permission intended. All CI must pass before merge and installation. The existing i18n regression gate is retained. The final cumulative PR targets main; the stacked PRs are review views and need not be merged individually. Use a single cumulative merge after CI is green. Export data before changing ephemeral signing identities.
