#!/usr/bin/env python3
"""Show the GPL-3.0 section 7(b) attribution required by upstream ADDITIONAL_TERMS.md.

Upstream's About screen credits InlitX as the author of GymMane itself. A modified
build must additionally display "Based on GymMane by InlitX" in its Appropriate
Legal Notices, and should point to the corresponding source of the modified build.
The strings live in lib/l10n so the upstream i18n regression test stays green.
"""
from pathlib import Path
import shutil
import sys

root = Path(sys.argv[1]).resolve()
source = Path(__file__).resolve().parent

target = root / "lib/l10n/sovereign_attribution.dart"
if target.exists():
    raise SystemExit(f"Refusing overwrite: {target}")
shutil.copyfile(source / "flutter/sovereign_attribution.dart", target)

about = root / "lib/screens/about_screen.dart"
s = about.read_text(encoding="utf-8")

imp_old = "import '../l10n/l10n.dart';"
imp_new = imp_old + "\nimport '../l10n/sovereign_attribution.dart';"

body_old = """            Text(t.aboutBlurb,
                textAlign: TextAlign.center,
                style: AppTheme.f(12.5, weight: FontWeight.w500, color: gc.textTertiary, height: 1.6)),
            const SizedBox(height: 20),
            _credits(gc),"""
body_new = """            Text(t.aboutBlurb,
                textAlign: TextAlign.center,
                style: AppTheme.f(12.5, weight: FontWeight.w500, color: gc.textTertiary, height: 1.6)),
            const SizedBox(height: 10),
            Text(SovereignAttribution.basedOn,
                textAlign: TextAlign.center,
                style: AppTheme.f(12.5, weight: FontWeight.w600, color: gc.textSecondary, height: 1.6)),
            Text(SovereignAttribution.modified,
                textAlign: TextAlign.center,
                style: AppTheme.f(11.5, weight: FontWeight.w500, color: gc.textTertiary, height: 1.6)),
            Text(SovereignAttribution.source,
                textAlign: TextAlign.center,
                style: AppTheme.f(11.5, weight: FontWeight.w500, color: gc.textTertiary, height: 1.6)),
            const SizedBox(height: 20),
            _credits(gc),"""

for old in (imp_old, body_old):
    if s.count(old) != 1:
        raise SystemExit(f"Anchor mismatch: lib/screens/about_screen.dart: {old[:80]!r}")
s = s.replace(imp_old, imp_new, 1).replace(body_old, body_new, 1)
about.write_text(s, encoding="utf-8")
print("Attribution: 'Based on GymMane by InlitX' and modified-source notice added to About.")
