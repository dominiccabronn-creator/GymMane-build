#!/usr/bin/env python3
from pathlib import Path
import shutil
import sys
root = Path(sys.argv[1]).resolve()
source = Path(__file__).resolve().parent
for src, dst in [
    ("flutter/training_intelligence.dart", "lib/services/training_intelligence.dart"),
    ("flutter/sovereign_training_screen.dart", "lib/screens/sovereign_training_screen.dart"),
    ("flutter/training_intelligence_test.dart", "test/training_intelligence_test.dart"),
]:
    target = root / dst
    assert not target.exists(), dst
    shutil.copyfile(source / src, target)
p = root / "lib/screens/home_screen.dart"
s = p.read_text(encoding="utf-8")
old = "import 'history_screen.dart';"
assert s.count(old) == 1
s = s.replace(old, old + "\nimport 'sovereign_training_screen.dart';", 1)
old = "            _topBar(gc),\n            const SizedBox(height: 20),"
assert s.count(old) == 1
s = s.replace(old, old + """
            Card(
              child: ListTile(
                leading: const Icon(Icons.insights),
                title: const Text('Training Intelligence'),
                subtitle: const Text('Local adaptive progression review'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => const SovereignTrainingScreen(),
                )),
              ),
            ),
            const SizedBox(height: 12),""", 1)
p.write_text(s, encoding="utf-8")
