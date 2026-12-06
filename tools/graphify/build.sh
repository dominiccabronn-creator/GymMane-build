#!/usr/bin/env bash
# GitHub-hosted CI only. No live service, application execution, or Oracle access.
set -euo pipefail
umask 077
WORK="$(mktemp -d)"
trap 'rm -rf -- "$WORK"' EXIT
mkdir -p "$WORK/source" "$WORK/results" "$WORK/image"
python3 tools/graphify/code_index.py stage "$WORK/source" "$WORK/source-manifest.json"
cat > "$WORK/image/Dockerfile" <<'DOCKER'
FROM python:3.12-slim
RUN pip install --no-cache-dir graphifyy==0.9.127
DOCKER
# The dependency installation sees no repository contents or secrets.
docker build --pull --tag gymmane-graphify-ci:0.9.127 "$WORK/image"
# Extraction cannot access a network, the original checkout, Docker socket or GitHub token.
docker run --rm --network none --read-only --cap-drop ALL --security-opt no-new-privileges \
  --user "$(id -u):$(id -g)" --tmpfs /tmp:rw,nosuid,nodev,size=512m \
  --memory 3g --cpus 2 --pids-limit 256 \
  -e HOME=/tmp -e GRAPHIFY_BACKEND=none -e GRAPHIFY_QUERY_LOG_DISABLE=1 \
  -v "$WORK/source:/workspace:rw" -v "$WORK/results:/out:rw" \
  -w /workspace gymmane-graphify-ci:0.9.127 \
  sh -c 'graphify extract . --code-only --max-workers 2 --out /out && graphify cluster-only /workspace --graph /out/graphify-out/graph.json --no-label'
G="$WORK/results/graphify-out"
test -s "$G/graph.json"
test -s "$G/GRAPH_REPORT.md"
DEST="$1"
mkdir -p "$DEST/graphify-out"
# Publish only curated outputs, never Graphify caches or the input snapshot.
for name in graph.json GRAPH_REPORT.md graph.html; do
  if [ -f "$G/$name" ] && [ ! -L "$G/$name" ]; then
    cp "$G/$name" "$DEST/graphify-out/$name"
  fi
done
python3 tools/graphify/code_index.py index "$DEST/graphify-out/graph.json" "$WORK/source-manifest.json" "$DEST"
# Verify actual language coverage and index validity on this repository.
python3 - "$DEST" <<'PY'
import json
import sys
from pathlib import Path
out = Path(sys.argv[1])
rows = [json.loads(line) for line in (out / "index/files.jsonl").read_text().splitlines()]
for path in ("sovereign/flutter/heart_zones.dart", "sovereign/android/SovereignHeartBridge.kt", "sovereign/apply.py"):
    assert any(row["file"] == path and row["symbols"] > 0 for row in rows), "Missing indexed symbols: " + path
print("Verified Dart, Kotlin and Python symbol coverage.")
PY
cat > "$DEST/README.md" <<'DOC'
# Generated Graphify code index
<!-- graphify-ci-managed -->
Scope: GymMane-build committed overlay, patch scripts and CI only; upstream InlitX/GymMane and assembled Flutter application are not indexed.
Read manifest.json first: source_sha identifies the precise main commit. This branch is generated only, not a source branch.
Use index/files.jsonl for orientation; index/files/<repo-relative-file>.json for symbols and related files; index/symbols.json lists the number of shards for each prefix.
Prefix = first two ASCII letters/digits of the lowercase symbol after removing punctuation and underscores, padded with underscores. Example: HeartZones -> he, read index/symbols/he-000.jsonl and further numbered shards if present.
The full graph is graphify-out/graph.json; the report is graphify-out/GRAPH_REPORT.md. HTML may be present for visualization.
Graph relationships are hints, not proof. Verify source lines and current commit; fall back to source search for omitted or stale files. No personal data, untracked data, semantic LLM indexing, or runtime service interaction is intended.
DOC
