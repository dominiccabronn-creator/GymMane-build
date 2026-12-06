import json
import tempfile
import unittest
from pathlib import Path
from code_index import allowed, build_index, prefix

class CodeIndexTests(unittest.TestCase):
    def test_denials(self):
        for name in ("graphify-out/cache.py", "health-data/profile.py", "tools/.env.py", "tools/credentials.py", "tools/data/person.py", "tools/private/report.py", "tools/sample.pdf", "tools/runtime/model.py", "tools/lib/bundle.js", "tools/db.sqlite", "tools/a/../../secret.py", "/tools/main.py"):
            self.assertFalse(allowed(name), name)
        self.assertTrue(allowed("tools/graphify/code_index.py"))
        self.assertTrue(allowed(".github/workflows/graphify.yml"))
        for path in ("sovereign/flutter/heart_zones.dart", "sovereign/android/SovereignHeartBridge.kt", "sovereign/apply.py", "scripts/harden_gymmane.py"):
            self.assertTrue(allowed(path), path)
        for path in ("sovereign/private/profile.dart", "sovereign/data/health.dart", "sovereign/signing/keys.py", "sovereign/key.properties", "sovereign/release.jks", "sovereign/.dart_tool/cache.dart", "sovereign/keystore_reader.py", "upstream/lib/main.dart"):
            self.assertFalse(allowed(path), path)
    def test_index(self):
        files=["sovereign/flutter/a.dart","sovereign/android/b.kt"]
        graph={"nodes":[{"id":"a","label":"model_control","source_file":"/workspace/sovereign/flutter/a.dart","source_location":"L42"},{"id":"b","label":"fetch_data","source_file":"sovereign/android/b.kt","source_location":"L7"},{"id":"x","label":"outside","source_file":"../private.py"}],"links":[{"source":"a","target":"b","relation":"calls","confidence":"EXTRACTED"}]}
        with tempfile.TemporaryDirectory() as td:
            out=Path(td)
            build_index(graph,{"files":files,"source_sha":"a"*40,"bytes":42},out)
            m=json.loads((out/"manifest.json").read_text())
            self.assertEqual(m["indexed_files"],2)
            self.assertEqual(prefix("model_control"),"mo")
            row=json.loads((out/"index/symbols/mo-000.jsonl").read_text())
            self.assertEqual((row["file"],row["line"]),("sovereign/flutter/a.dart","L42"))
            item=json.loads((out/"index/files/sovereign/flutter/a.dart.json").read_text())
            self.assertEqual(item["related_files"][0]["confidence"],"EXTRACTED")
            self.assertFalse((out/"index/symbols/ou-000.jsonl").exists())
    def test_empty_graph_fails(self):
        with tempfile.TemporaryDirectory() as td:
            with self.assertRaises(ValueError):
                build_index({"nodes":[],"links":[]},{"files":["sovereign/flutter/a.dart"]},Path(td))

if __name__ == "__main__":
    unittest.main()
