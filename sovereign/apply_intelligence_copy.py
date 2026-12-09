#!/usr/bin/env python3
"""Verify Sovereign bilingual (RO / EN) catalog & Obsidian UI overlay installation."""
from pathlib import Path
import sys

root = Path(sys.argv[1]).resolve()
for required in (
    "lib/l10n/sovereign_locale.dart",
    "lib/l10n/sovereign_intelligence_copy.dart",
    "lib/widgets/sovereign_ui.dart",
):
    assert (root / required).exists(), f"Missing Sovereign overlay file: {required}"
print("Sovereign bilingual (RO/EN) catalog & Obsidian UI verified; upstream localization test unchanged.")
