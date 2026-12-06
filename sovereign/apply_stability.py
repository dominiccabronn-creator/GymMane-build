#!/usr/bin/env python3
"""Preserve original import behavior but enforce the existing cap before allocation."""
from pathlib import Path
import shutil
import sys

root = Path(sys.argv[1]).resolve()
source = Path(__file__).resolve().parent
native = root / "android/app/src/main/kotlin/com/gymmane/app"
main = native / "MainActivity.kt"
s = main.read_text(encoding="utf-8")
old = """            val bytes = stream.readBytes()
            if (bytes.size > 2_000_000) null else String(bytes, Charsets.UTF_8)"""
new = """            readBoundedText(stream)"""
assert s.count(old) == 1, "Incoming import anchor mismatch"
target = native / "BoundedTextImport.kt"
assert not target.exists()
shutil.copyfile(source / "android/BoundedTextImport.kt", target)
main.write_text(s.replace(old, new, 1), encoding="utf-8")
print("Stability: incoming file reads capped at 2,000,001 bytes; original 2 MB acceptance limit retained.")
