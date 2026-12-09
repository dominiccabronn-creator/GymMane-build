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
    ("flutter/sovereign_gym_ux_test.dart", "test/sovereign_gym_ux_test.dart"),
]:
    assert not (root / dst).exists()
    shutil.copyfile(source / src, root / dst)

home = "lib/screens/home_screen.dart"
replace(home, "import 'sovereign_training_screen.dart';",
        "import 'sovereign_command_center.dart';\nimport '../l10n/sovereign_command_copy.dart';\nimport '../widgets/sovereign_ui.dart';")
replace(home, """            Card(
              child: ListTile(
                leading: const Icon(Icons.insights),
                title: const Text('Training Intelligence'),
                subtitle: const Text('Local adaptive progression review'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => const SovereignTrainingScreen(),
                )),
              ),
            ),""", """            SovereignLocaleBuilder(
              builder: (context) => SovereignNavTile(
                icon: Icons.insights_rounded,
                title: CommandCenterCopy.title,
                subtitle: CommandCenterCopy.subtitle,
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => const SovereignCommandCenter(),
                )),
              ),
            ),""")
replace(home, "    if (hero) add(_hero(context, gc), (c) => FlowSlot(column: fixed ? 0 : null, child: c));", """    add(SovereignLocaleBuilder(
      builder: (context) => SovereignNavTile(
        icon: Icons.insights_rounded,
        title: CommandCenterCopy.title,
        subtitle: CommandCenterCopy.subtitle,
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => const SovereignCommandCenter(),
        )),
      ),
    ), (c) => FlowSlot(column: fixed ? 0 : null, child: c));
    if (hero) add(_hero(context, gc), (c) => FlowSlot(column: fixed ? 0 : null, child: c));""")

core = "lib/state/fit_core.dart"
replace(core, "  int _dataRev = 0;", "  int _dataRev = 0;\n  int get dataRev => _dataRev;")
