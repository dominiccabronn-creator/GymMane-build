#!/usr/bin/env python3
"""Apply the Sovereign Romanian catalog after all cumulative module patches."""
from pathlib import Path
import shutil
import sys
root = Path(sys.argv[1]).resolve()
source = Path(__file__).resolve().parent
target = root / "lib/l10n/sovereign_intelligence_copy.dart"
assert not target.exists()
shutil.copyfile(source / "flutter/sovereign_intelligence_copy.dart", target)
mapping = {
  "lib/services/training_intelligence.dart": {
    "'Symptoms reported. Do not intensify.'": "SovereignIntelligenceCopy.msg1",
    "'Recovery or technique not confirmed.'": "SovereignIntelligenceCopy.msg2",
    "'Repeated or unknown exercise slot cannot be matched safely.'": "SovereignIntelligenceCopy.msg3",
    "'Set an explicit working-set plan first.'": "SovereignIntelligenceCopy.msg4",
    "'Requires a uniform, positive-load repetition range; other plans retain existing progression.'": "SovereignIntelligenceCopy.msg5",
    "'Need two recent, distinct sessions of this routine.'": "SovereignIntelligenceCopy.msg6",
    "'Recent deload: retain the existing plan.'": "SovereignIntelligenceCopy.msg7",
    "'Exercise missing or repeated in recent history.'": "SovereignIntelligenceCopy.msg8",
    "'Incline differs between sessions.'": "SovereignIntelligenceCopy.msg9",
    "'Recent sets do not match the current plan.'": "SovereignIntelligenceCopy.msg10",
    "'Record RPE on every working set.'": "SovereignIntelligenceCopy.msg11",
    "'Keep the load and work toward the upper repetition target with controlled effort.'": "SovereignIntelligenceCopy.msg12",
    "'Both recent sessions reached every upper target at RPE 8 or less. Review the smallest available load increment (at most 5%).'": "SovereignIntelligenceCopy.msg13"
  },
  "lib/screens/home_screen.dart": {
    "'Training Intelligence'": "SovereignIntelligenceCopy.msg14",
    "'Local adaptive progression review'": "SovereignIntelligenceCopy.msg15"
  },
  "lib/screens/sovereign_training_screen.dart": {
    "'Training Intelligence'": "SovereignIntelligenceCopy.msg14",
    "'Local advisory analysis. Existing routines and progression rules are never modified.'": "SovereignIntelligenceCopy.msg16",
    "'Create a routine and record working sets with RPE first.'": "SovereignIntelligenceCopy.msg17",
    "'Recovery and technique confirmed today'": "SovereignIntelligenceCopy.msg18",
    "'New pain or unusual symptoms'": "SovereignIntelligenceCopy.msg19",
    "'These confirmations apply only to this screen visit. No sensor is required.'": "SovereignIntelligenceCopy.msg20",
    "'Insufficient comparable data'": "SovereignIntelligenceCopy.msg21",
    "'Hold'": "SovereignIntelligenceCopy.msg22",
    "'Review / do not intensify'": "SovereignIntelligenceCopy.msg23",
    "'Review progression'": "SovereignIntelligenceCopy.msg24",
    "'Daily Readiness'": "SovereignIntelligenceCopy.msg25",
    "'No check-in today'": "SovereignIntelligenceCopy.msg26",
    "'Caution reported today'": "SovereignIntelligenceCopy.msg27",
    "'Check-in recorded today'": "SovereignIntelligenceCopy.msg28"
  },
  "lib/screens/readiness_screen.dart": {
    "'Daily Readiness'": "SovereignIntelligenceCopy.msg25",
    "'1 = low, 5 = high. Stress is rated separately. This is self-report, not a medical assessment.'": "SovereignIntelligenceCopy.msg29",
    "'Sleep quality'": "SovereignIntelligenceCopy.msg30",
    "'Energy'": "SovereignIntelligenceCopy.msg31",
    "'Muscular recovery'": "SovereignIntelligenceCopy.msg32",
    "'Stress'": "SovereignIntelligenceCopy.msg33",
    "'New pain or unusual symptoms'": "SovereignIntelligenceCopy.msg19",
    "'Save check-in'": "SovereignIntelligenceCopy.msg34",
    "'Recent check-ins'": "SovereignIntelligenceCopy.msg35",
    "'Delete check-in'": "SovereignIntelligenceCopy.msg36"
  },
  "lib/widgets/set_prescription_editor.dart": {
    "'Working-set targets'": "SovereignIntelligenceCopy.msg37",
    "'Optional targets for exact routines. Blank = no target. Tempo is prescribed, not automatically measured.'": "SovereignIntelligenceCopy.msg38",
    "'Tempo (e.g. 3-1-1-0)'": "SovereignIntelligenceCopy.msg39",
    "'Use four digits separated by hyphens, total > 0.'": "SovereignIntelligenceCopy.msg40",
    "'Target RIR (0–5)'": "SovereignIntelligenceCopy.msg41",
    "'Enter an integer from 0 to 5.'": "SovereignIntelligenceCopy.msg42",
    "'Rest seconds (0–3600)'": "SovereignIntelligenceCopy.msg43",
    "'Enter 0–3600.'": "SovereignIntelligenceCopy.msg44",
    "'Cancel'": "SovereignIntelligenceCopy.msg45",
    "'Save'": "SovereignIntelligenceCopy.msg46"
  },
  "lib/screens/routine_edit_screen.dart": {
    "'Set tempo / RIR / rest'": "SovereignIntelligenceCopy.msg47"
  },
  "lib/screens/sovereign_workout_panel.dart": {
    "'Optional measured work interval'": "SovereignIntelligenceCopy.msg48",
    "'Start set timer'": "SovereignIntelligenceCopy.msg49",
    "'Cancel timer'": "SovereignIntelligenceCopy.msg50",
    "'Stop before marking the set complete. Timing is manual; interrupted timers are discarded.'": "SovereignIntelligenceCopy.msg51",
    "'Smart Rest: pulse is at or above your configured ceiling. Consider additional rest; this is not a clearance to train.'": "SovereignIntelligenceCopy.msg52",
    "'Interpret only if you rested throughout the interval. This is not a clinical recovery test and cannot determine muscular readiness.'": "SovereignIntelligenceCopy.msg53"
  }
}
dynamic = {
  "lib/screens/readiness_screen.dart": [
    [
      "Daily check-in: ",
      "Evaluare zilnică: "
    ],
    [
      "Sleep ${e.sleep} · Energy ${e.energy} · Recovery ${e.recovery} · Stress ${e.stress}",
      "Somn ${e.sleep} · Energie ${e.energy} · Recuperare ${e.recovery} · Stres ${e.stress}"
    ],
    [
      " · Symptoms",
      " · Simptome"
    ]
  ],
  "lib/widgets/set_prescription_editor.dart": [
    [
      "Rest ${p.restTargetSec}s",
      "Pauză ${p.restTargetSec}s"
    ]
  ],
  "lib/screens/sovereign_workout_panel.dart": [
    [
      "Recorded work: ",
      "Efort cronometrat: "
    ],
    [
      "Stop set timer (",
      "Oprește cronometrul ("
    ],
    [
      "Observed pulse: ",
      "Puls observat: "
    ],
    [
      " BPM (about 60s after the explicit set timer).",
      " BPM (aproximativ 60 s după cronometrul explicit al seriei)."
    ]
  ]
}
for path, entries in mapping.items():
    p = root / path
    if not p.exists():
        continue
    s = p.read_text(encoding="utf-8")
    original = s
    for old, new in entries.items():
        s = s.replace(old, new)
    for old, new in dynamic.get(path, []):
        s = s.replace(old, new)
    if s != original:
        s = "import '../l10n/sovereign_intelligence_copy.dart';\n" + s
        p.write_text(s, encoding="utf-8")
print("Sovereign Intelligence Romanian copy applied; upstream localization test unchanged.")
