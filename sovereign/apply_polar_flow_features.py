#!/usr/bin/env python3
"""Install offline Polar Flow analytics (HRV trend, TRIMP Cardio Load, custom HR zones,
HR curve charts, Polar Flow .tcx/.csv import) and wire FitState + Command Center."""
from pathlib import Path
import shutil
import sys

root = Path(sys.argv[1]).resolve()
source = Path(__file__).resolve().parent


def edit(path, old, new):
    target = root / path
    text = target.read_text(encoding="utf-8")
    if text.count(old) != 1:
        raise SystemExit(f"Polar Flow features anchor mismatch in {path}: {old[:80]!r}")
    target.write_text(text.replace(old, new, 1), encoding="utf-8")


for src, dst in [
    ("flutter/polar_analytics.dart", "lib/services/polar_analytics.dart"),
    ("flutter/sovereign_polar_copy.dart", "lib/l10n/sovereign_polar_copy.dart"),
    ("flutter/sovereign_hr_chart.dart", "lib/widgets/sovereign_hr_chart.dart"),
    ("flutter/polar_analytics_test.dart", "test/polar_analytics_test.dart"),
]:
    assert not (root / dst).exists(), dst
    shutil.copyfile(source / src, root / dst)

# Persist customizable HR zone model in FitState (backwards-compatible optional key).
state = "lib/state/fit_state.dart"
edit(
    state,
    "import '../services/vo2_coach.dart' show AerobicLog;",
    "import '../services/vo2_coach.dart' show AerobicLog;\nimport '../services/polar_analytics.dart' show HeartZoneConfig, HeartZoneMode;",
)
edit(
    state,
    "  List<AerobicLog> _aerobicLogs = [];",
    """  HeartZoneConfig _heartZoneConfig = HeartZoneConfig.standard;
  HeartZoneConfig get heartZoneConfig => _heartZoneConfig;

  void setHeartZoneConfig(HeartZoneConfig config) {
    _heartZoneConfig = config;
    persistNow();
    notifyListeners();
  }

  List<AerobicLog> _aerobicLogs = [];""",
)
for key in ("data", "map"):
    anchor = f"    _aerobicLogs = AerobicLog.decode({key}['vo2Coach']);"
    edit(
        state,
        anchor,
        anchor + f"\n    _heartZoneConfig = HeartZoneConfig.fromJson({key}['sovereignHeartZones']);",
    )
edit(
    state,
    "    _aerobicLogs = [];",
    "    _aerobicLogs = [];\n    _heartZoneConfig = HeartZoneConfig.standard;",
)
edit(
    state,
    "        if (_aerobicLogs.isNotEmpty) 'vo2Coach': _aerobicLogs.map((e) => e.json()).toList(),",
    "        if (_aerobicLogs.isNotEmpty) 'vo2Coach': _aerobicLogs.map((e) => e.json()).toList(),\n"
    "        if (_heartZoneConfig.mode != HeartZoneMode.percentMax) 'sovereignHeartZones': _heartZoneConfig.toJson(),",
)

# Add VO2max Coach direct tile and Cardio Load + HRV overview to SovereignCommandCenter.
cc = "lib/screens/sovereign_command_center.dart"
edit(
    cc,
    "import 'sovereign_training_screen.dart';",
    "import '../l10n/sovereign_polar_copy.dart';\n"
    "import '../services/polar_analytics.dart';\n"
    "import '../widgets/sovereign_hr_chart.dart';\n"
    "import 'sovereign_training_screen.dart';\n"
    "import 'vo2_screen.dart';",
)
edit(
    cc,
    """                  SovereignNavTile(
                    icon: Icons.favorite_rounded,
                    title: CommandCenterCopy.polar,
                    accent: gc.danger,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const SovereignHeartScreen(),
                      ),
                    ),
                  ),""",
    """                  SovereignNavTile(
                    icon: Icons.favorite_rounded,
                    title: CommandCenterCopy.polar,
                    accent: gc.danger,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const SovereignHeartScreen(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SovereignNavTile(
                    icon: Icons.directions_bike_rounded,
                    title: vo2CoachTitle,
                    subtitle: SovereignPolarCopy.vo2TileSubtitle,
                    accent: gc.info,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const Vo2Screen(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Builder(
                    builder: (_) {
                      final load = CardioLoadSummary.compute(fit.aerobicLogs, now);
                      final hrv = HrvTrendSummary.compute(fit.dailyReadiness, now);
                      final loadColor = switch (load.status) {
                        CardioLoadStatus.productive => gc.sage,
                        CardioLoadStatus.overreaching => gc.danger,
                        CardioLoadStatus.detraining => gc.warn,
                        CardioLoadStatus.maintaining => gc.info,
                        CardioLoadStatus.insufficient => gc.textSecondary,
                      };
                      final hrvColor = switch (hrv.band) {
                        HrvBand.belowBaseline => gc.warn,
                        HrvBand.aboveBaseline || HrvBand.typical => gc.sage,
                        HrvBand.insufficient => gc.textSecondary,
                      };
                      return SovereignCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    SovereignPolarCopy.cardioLoadTitle,
                                    style: AppTheme.f(14.5, weight: FontWeight.w800, color: gc.text),
                                  ),
                                ),
                                SovereignBadge(
                                  text: SovereignPolarCopy.cardioLoadStatusLabel(load.status.name),
                                  color: loadColor,
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              SovereignPolarCopy.cardioLoadMetrics(
                                strain: load.strain7d,
                                tolerance: load.tolerance28d,
                                total7d: load.totalTrimp7d,
                                ratio: load.ratio,
                              ),
                              style: AppTheme.s(12.5, color: gc.textSecondary),
                            ),
                            if (load.sessions28d > 0) ...[
                              const SizedBox(height: 8),
                              SovereignMiniBarStrip(values: load.dailyLoads14d, color: loadColor),
                            ],
                            Divider(height: 20, color: gc.border),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    SovereignPolarCopy.hrvTitle,
                                    style: AppTheme.f(14, weight: FontWeight.w800, color: gc.text),
                                  ),
                                ),
                                SovereignBadge(
                                  text: SovereignPolarCopy.hrvBandLabel(hrv.band.name),
                                  color: hrvColor,
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              hrv.latestMs == null
                                  ? SovereignPolarCopy.hrvEmpty
                                  : SovereignPolarCopy.hrvMetricsLine(
                                      latestMs: hrv.latestMs!,
                                      avg7dMs: hrv.avg7dMs,
                                      baseline30dMs: hrv.baseline30dMs,
                                      deltaPct: hrv.deltaPct,
                                      count30d: hrv.count30d,
                                    ),
                              style: AppTheme.s(12.5, color: gc.textSecondary),
                            ),
                          ],
                        ),
                      );
                    },
                  ),""",
)

print("Polar Flow offline features installed: HRV trend, Cardio Load TRIMP, custom HR zones, HR curves, and .tcx/.csv import.")
