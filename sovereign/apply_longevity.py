#!/usr/bin/env python3
from pathlib import Path
import shutil
import sys
root = Path(sys.argv[1]).resolve()
source = Path(__file__).resolve().parent
def replace(path, old, new):
    p = root / path
    s = p.read_text(encoding="utf-8")
    assert s.count(old) == 1, (path, old)
    p.write_text(s.replace(old, new, 1), encoding="utf-8")
for src, dst in [
    ("flutter/biomarker_record.dart", "lib/models/biomarker_record.dart"),
    ("flutter/sovereign_longevity_copy.dart", "lib/l10n/sovereign_longevity_copy.dart"),
    ("flutter/longevity_screen.dart", "lib/screens/longevity_screen.dart"),
    ("flutter/biomarker_record_test.dart", "test/biomarker_record_test.dart"),
]:
    assert not (root / dst).exists()
    shutil.copyfile(source / src, root / dst)
state = "lib/state/fit_state.dart"
replace(state, "import '../models/daily_readiness.dart';", "import '../models/daily_readiness.dart';\nimport '../models/biomarker_record.dart';")
replace(state, "  final List<DailyReadiness> _dailyReadiness = [];", """  final List<BiomarkerRecord> _biomarkerRecords = [];
  List<BiomarkerRecord> get biomarkerRecords => List.unmodifiable(_biomarkerRecords);
  void _loadBiomarkers(Object? raw) {
    _biomarkerRecords..clear()..addAll(BiomarkerRecord.decode(raw));
  }
  bool saveBiomarker(BiomarkerRecord entry) {
    if (!entry.valid || entry.day.compareTo(DailyReadiness.dayKey(DateTime.now())) > 0) return false;
    _loadBiomarkers([for (final e in _biomarkerRecords) e.toJson(), entry.toJson()]);
    persistNow();
    notifyListeners();
    return true;
  }
  void deleteBiomarker(String id) {
    _biomarkerRecords.removeWhere((e) => e.id == id);
    persistNow();
    notifyListeners();
  }

  final List<DailyReadiness> _dailyReadiness = [];""")
replace(state, "    _loadReadiness(data['sovereignReadiness']);", "    _loadReadiness(data['sovereignReadiness']);\n    _loadBiomarkers(data['sovereignBiomarkers']);")
replace(state, "        if (_dailyReadiness.isNotEmpty) 'sovereignReadiness': _dailyReadiness.map((e) => e.toJson()).toList(),",
  "        if (_dailyReadiness.isNotEmpty) 'sovereignReadiness': _dailyReadiness.map((e) => e.toJson()).toList(),\n        if (_biomarkerRecords.isNotEmpty) 'sovereignBiomarkers': _biomarkerRecords.map((e) => e.toJson()).toList(),")
replace(state, "    _loadReadiness(null);", "    _loadReadiness(null);\n    _loadBiomarkers(null);")
replace(state, "    _loadReadiness(map['sovereignReadiness']);", "    _loadReadiness(map['sovereignReadiness']);\n    _loadBiomarkers(map['sovereignBiomarkers']);")
screen = "lib/screens/sovereign_training_screen.dart"
replace(screen, "import 'readiness_screen.dart';", "import 'readiness_screen.dart';\nimport 'longevity_screen.dart';\nimport '../l10n/sovereign_longevity_copy.dart';")
replace(screen, "          if (routine == null)", """          ListTile(title: const Text(LongevityCopy.title),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LongevityScreen()))),
          if (routine == null)""")
