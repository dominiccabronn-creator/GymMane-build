#!/usr/bin/env python3
"""Integrate approved offline motion clips, preserving personal media and original art."""
from pathlib import Path
import json
import re
import shutil
import subprocess
import sys
from fractions import Fraction

root = Path(sys.argv[1]).resolve()
source = Path(__file__).resolve().parent / "motion"
def replace(path, old, new):
    p = root / path
    s = p.read_text(encoding="utf-8")
    if s.count(old) != 1:
        raise SystemExit(f"Motion anchor mismatch: {path}: {old[:100]!r}")
    p.write_text(s.replace(old, new, 1), encoding="utf-8")

dest = root / "assets/sovereign_motion"
dest.mkdir()
index = json.loads((source / "index.json").read_text())
assert index["schema"] == 1 and isinstance(index["exercises"], dict)
known = set(re.findall(r"\bid:\s*'([^']+)'", (root / "lib/catalog/exercise_catalog.dart").read_text()))
for exercise_id, entry in index["exercises"].items():
    assert exercise_id in known, f"Unknown exercise: {exercise_id}"
    assert entry["reviewed"] is True and entry["fps"] == 30
    assert entry.get("reviewer") and entry.get("rights"), "Review and rights metadata required"
    assert entry["clips"], "Empty approved exercise"
    angles = set()
    for clip in entry["clips"]:
        assert clip["angle"] in {"front", "side", "rear", "threeQuarter"} and clip["angle"] not in angles
        angles.add(clip["angle"])
        for key, suffix in [("video", "mp4"), ("poster", "webp")]:
            path = clip[key]
            assert re.fullmatch(r"assets/sovereign_motion/[A-Za-z0-9_-]+\." + suffix, path)
            file = source / Path(path).name
            assert file.is_file() and file.stat().st_size > 0
            if key == "video":
                data = json.loads(subprocess.check_output([
                    "ffprobe", "-v", "error", "-show_streams", "-show_format", "-of", "json", str(file)
                ], text=True))
                streams = data["streams"]
                assert len(streams) == 1 and streams[0]["codec_type"] == "video", "Only silent video allowed"
                v = streams[0]
                assert v["codec_name"] == "h264" and v["pix_fmt"] == "yuv420p"
                assert Fraction(v["avg_frame_rate"]) == 30 and Fraction(v["r_frame_rate"]) == 30
                assert 0 < float(data["format"]["duration"]) <= 15
                assert min(v["width"], v["height"]) >= 480 and max(v["width"], v["height"]) <= 1920
            shutil.copyfile(file, root / path)
shutil.copyfile(source / "index.json", dest / "index.json")
for file, target in [
    ("motion_catalog.dart", "lib/services/motion_catalog.dart"),
    ("sovereign_motion.dart", "lib/widgets/sovereign_motion.dart"),
    ("motion_catalog_test.dart", "test/motion_catalog_test.dart")
]:
    p = root / target
    assert not p.exists()
    shutil.copyfile(source / file, p)
replace("pubspec.yaml", "    - assets/art/\n", "    - assets/art/\n    - assets/sovereign_motion/\n")
replace("lib/widgets/exercise_media.dart", "import 'exercise_art.dart';", "import 'exercise_art.dart';\nimport 'sovereign_motion.dart';")
replace("lib/widgets/exercise_media.dart", """      return ExerciseArt(
          slug: ex.art,
          icon: sportIcon(ex.id),
          height: height,
          radius: radius,
          live: live,
          bordered: bordered,
          loops: loops);""", """      return SovereignMotion(
        exerciseId: ex.id, height: height, radius: radius, live: live, loops: loops,
        fallback: ExerciseArt(
          slug: ex.art,
          icon: sportIcon(ex.id),
          height: height,
          radius: radius,
          live: live,
          bordered: bordered,
          loops: loops),
      );""")
print(f"Motion integration: {len(index['exercises'])} reviewed exercises bundled. Empty index intentionally retains original art.")
