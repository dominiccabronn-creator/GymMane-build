#!/usr/bin/env bash
# Single source of truth for the Sovereign overlay: hardening + patch order.
# Used by both the audit (tests-only) and the signed preview/release workflows,
# so the APK is always built from exactly the code the audit tested.
# Usage: run from the pinned upstream checkout:  bash ../builder/sovereign/apply_all.sh
set -euo pipefail

builder="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
target="${1:-.}"

python3 "$builder/scripts/harden_gymmane.py" "$target" sovereign

for patch in \
  apply.py \
  apply_fasting.py \
  apply_custom_workout.py \
  apply_motion_lite.py \
  apply_stability.py \
  apply_training_intelligence.py \
  apply_readiness.py \
  apply_custom_advanced.py \
  apply_polar_recovery.py \
  apply_longevity.py \
  apply_adaptive_nutrition.py \
  apply_fasting_intelligence.py \
  apply_command_center.py \
  apply_intelligence_copy.py \
  apply_attribution.py \
  apply_data_sovereignty.py \
  apply_vo2.py \
  apply_polar_flow_features.py
do
  echo "::group::$patch"
  python3 "$builder/sovereign/$patch" "$target"
  echo "::endgroup::"
done
