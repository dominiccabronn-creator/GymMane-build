#!/usr/bin/env python3
"""Enhance the existing fasting card without introducing a second data store."""
from pathlib import Path
import shutil
import sys

root = Path(sys.argv[1]).resolve()
source = Path(__file__).resolve().parent

def replace(path, old, new):
    p = root / path
    s = p.read_text(encoding="utf-8")
    if s.count(old) != 1:
        raise SystemExit(f"Fasting anchor mismatch: {path}: {old[:100]!r}")
    p.write_text(s.replace(old, new, 1), encoding="utf-8")

for path, target in [
    ("flutter/sovereign_fast_clock.dart", "lib/services/sovereign_fast_clock.dart"),
    ("flutter/sovereign_fast_clock_test.dart", "test/sovereign_fast_clock_test.dart"),
]:
    dest = root / target
    if dest.exists():
        raise SystemExit(f"Refusing overwrite: {dest}")
    shutil.copyfile(source / path, dest)

nutrition = "lib/screens/nutrition_screen.dart"
fasting = "lib/screens/nutrition/fasting.dart"
state = "lib/state/nutrition_state.dart"
replace(nutrition, "import '../services/food_library.dart';",
        "import '../services/food_library.dart';\nimport '../services/sovereign_fast_clock.dart';")
# Keep the original opt-in preference; make it discoverable directly on Nutrition.
replace(nutrition, "      if (on(Tracker.fasting) && fit.nutritionOnToday) _FastingCard(),",
        """      if (fit.nutritionOnToday)
        if (on(Tracker.fasting))
          const _FastingCard()
        else
          GhostButton(
            label: t.fastTracker,
            icon: PhosphorIconsRegular.hourglassMedium,
            onTap: () => fit.setTracker(Tracker.fasting, true),
          ),""")
# Explicit day and time; never implicitly assume yesterday from an hour alone.
p = root / fasting
s = p.read_text(encoding="utf-8")
start = s.index("Future<DateTime?> _pickFastStart(")
end = s.index("\nclass _FastingCard", start)
s = s[:start] + """Future<DateTime?> _pickFastStart(BuildContext context, DateTime initial) async {
  final now = DateTime.now();
  final floor = now.subtract(const Duration(hours: 48));
  final local = initial.toLocal();
  final day = await showDatePicker(
    context: context,
    initialDate: local.isBefore(floor) ? floor : (local.isAfter(now) ? now : local),
    firstDate: DateTime(floor.year, floor.month, floor.day),
    lastDate: DateTime(now.year, now.month, now.day),
    helpText: t.fastStartedAt,
  );
  if (day == null || !context.mounted) return null;
  final picked = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(local),
    initialEntryMode: TimePickerEntryMode.inputOnly,
    helpText: t.fastStartedAt,
  );
  if (picked == null || !context.mounted) return null;
  final at = DateTime(day.year, day.month, day.day, picked.hour, picked.minute);
  if (!SovereignFastClock.validStart(at, DateTime.now())) {
    showNotchToast(context, t.fastStartedAt, subtitle: SovereignFastClock.startRangeHint);
    return null;
  }
  if (fit.fasts.any((r) => at.isBefore(r.end))) {
    showNotchToast(context, t.fastErrOverlap);
    return null;
  }
  return at;
}
""" + s[end:]
p.write_text(s, encoding="utf-8")
replace(fasting, "Timer.periodic(const Duration(seconds: 20)", "Timer.periodic(const Duration(seconds: 1)")
replace(fasting, "    if (at != null) fit.moveFastStart(at);",
        "    if (at != null && mounted && fit.fasting) fit.moveFastStart(at);")
replace(fasting, "    final elapsed = start == null ? Duration.zero : now.difference(start);",
        """    final clock = start == null ? null : SovereignFastClock.at(start, now, fit.fastGoalHours);
    final elapsed = clock?.elapsed ?? Duration.zero;""")
replace(fasting, "      big = _span(elapsed);\n      line = t.fastReached(_span(elapsed - goal));",
        "      big = SovereignFastClock.format(elapsed);\n      line = t.fastReached(_span(clock!.overGoal));")
replace(fasting, "      big = _span(goal - elapsed);",
        "      big = SovereignFastClock.format(clock!.remaining);")
replace(fasting, "        const SizedBox(height: 14),\n        if (start == null)",
        """        if (clock != null) ...[
          const SizedBox(height: 12),
          Text(t.fastLasted(SovereignFastClock.format(clock.elapsed)),
              style: AppTheme.f(12.5, weight: FontWeight.w600, color: gc.textSecondary)),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(child: _fastStat(gc, t.fastLeft, SovereignFastClock.format(clock.remaining))),
            const SizedBox(width: 8),
            Expanded(child: _fastStat(gc, '> ' + t.fastHours(16), SovereignFastClock.format(clock.over16))),
          ]),
        ],
        const SizedBox(height: 14),
        if (start == null)""")
replace(fasting, """          ])
        else
          Row(children: [
            Expanded(
              child: GestureDetector(""",
        """          ])
        else
          Row(children: [
            Expanded(
              child: GestureDetector(""") # Guard original active controls.
replace(fasting, """          ]),
      ]),
    );
  }
}

extension on _FastingCardState""",
        """          ]),
        if (start == null) ...[
          const SizedBox(height: 8),
          GhostButton(
            label: t.fastStartedAt,
            icon: PhosphorIconsRegular.clock,
            onTap: () async {
              final at = await _pickFastStart(context, DateTime.now());
              if (at != null && mounted && !fit.fasting) {
                HapticFeedback.mediumImpact();
                fit.startFast(at: at);
              }
            },
          ),
        ],
      ]),
    );
  }
}

extension on _FastingCardState""")
replace(fasting, "if (meal != null && now.difference(meal).inMinutes >= 15) ...[",
        "if (meal != null && now.difference(meal).inMinutes >= 15 && !fit.fasts.any((r) => meal.isBefore(r.end))) ...[")
replace(fasting, "                  if (saved == null) return;",
        "                  if (saved == null) {\n                    showNotchToast(context, t.fastErrShort);\n                    return;\n                  }")
replace(fasting, "t.fastSince(t.clockTime(start)),", "t.fastSince(t.shortDate(start.toLocal()) + ' · ' + t.clockTime(start.toLocal())),")
# Persist start/end/cancel immediately through existing storage and backup schema.
p = root / state
s = p.read_text(encoding="utf-8")
for method, following in [("void startFast(", "void moveFastStart("), ("FastRecord? endFast(", "void _keepFast("), ("void cancelFast(", "void removeFast(")]:
    lo, hi = s.index(method), s.index(following, s.index(method))
    section = s[lo:hi]
    if section.count("_persist();") != 1:
        raise SystemExit(f"Fasting state anchor mismatch: {method}")
    s = s[:lo] + section.replace("_persist();", "persistNow();") + s[hi:]
p.write_text(s, encoding="utf-8")
print("Installed fasting clock enhancement, existing nutrition data schema preserved.")
