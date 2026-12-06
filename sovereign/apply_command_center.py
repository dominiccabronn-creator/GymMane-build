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
    ("flutter/weekly_intelligence.dart", "lib/services/weekly_intelligence.dart"),
    ("flutter/sovereign_command_copy.dart", "lib/l10n/sovereign_command_copy.dart"),
    ("flutter/sovereign_command_center.dart", "lib/screens/sovereign_command_center.dart"),
    ("flutter/weekly_intelligence_test.dart", "test/weekly_intelligence_test.dart"),
]:
    assert not (root / dst).exists()
    shutil.copyfile(source / src, root / dst)
home = "lib/screens/home_screen.dart"
replace(home, "import 'sovereign_training_screen.dart';", "import 'sovereign_command_center.dart';\nimport '../l10n/sovereign_command_copy.dart';")
replace(home, "title: const Text('Training Intelligence'),", "title: const Text(CommandCenterCopy.title),")
replace(home, "subtitle: const Text('Local adaptive progression review'),", "subtitle: const Text(CommandCenterCopy.subtitle),")
replace(home, "builder: (_) => const SovereignTrainingScreen(),", "builder: (_) => const SovereignCommandCenter(),")
