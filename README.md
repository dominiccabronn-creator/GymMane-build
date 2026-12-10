# GymMane-build (Sovereign)

**Based on GymMane by InlitX** — https://github.com/InlitX/GymMane

This repository builds *Sovereign*, a modified version of GymMane for Android.
It is not a full app checkout: the CI workflows fetch the original GymMane source at a
pinned commit (`InlitX/GymMane@363ff5e5a56169bdf5335bb75b16c151aa69258f`) and apply the
patch scripts in `sovereign/` and `scripts/`. Together, that upstream commit and this
repository are the complete corresponding source of the APKs built here.

## Modifications (GPL-3.0 §5(a) notice)

Modified by Dominic (dominiccabronn-creator), from December 2026. Main changes:

- Bluetooth heart-rate support for Polar Verity Sense (standard BLE Heart Rate Service),
  local recording, workout linkage and heart-rate–aware rest advice.
- Offline hardening: network permissions removed, Android cloud backup disabled.
- Additional local modules: training analysis, readiness journal, biomarker journal,
  nutrition review, fasting tools and a weekly dashboard.
- Separate application ID (`com.gymmane.sovereign`) and label, so it installs alongside
  the original app.

These features are advisory software, not medical devices or medical advice.

## License

GPL-3.0-only, with the additional attribution term from upstream's
[ADDITIONAL_TERMS.md](https://github.com/InlitX/GymMane/blob/main/ADDITIONAL_TERMS.md):
works based on GymMane must keep "Based on GymMane by InlitX" in their legal notices.
The app shows it on the About screen. See [LICENSE](LICENSE).

Exercise artwork and fonts come from upstream under their own licenses
(CC BY-SA 4.0 and SIL OFL); see upstream
[CREDITS.md](https://github.com/InlitX/GymMane/blob/main/CREDITS.md).
