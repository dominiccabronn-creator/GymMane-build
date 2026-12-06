#!/usr/bin/env python3
"""Stage committed source only; produce small, GitHub-readable navigation indexes."""
import argparse
import collections
import json
import re
import subprocess
from pathlib import Path, PurePosixPath

VERSION = "0.9.127"
ROOTS = [".github/workflows/", "scripts/", "sovereign/", "tools/graphify/"]
CODE_SUFFIXES = {".py", ".sh", ".bash", ".js", ".mjs", ".cjs", ".ts", ".tsx", ".jsx", ".kt", ".kts", ".java", ".dart"}
MANIFESTS = []
DENY = {"data", "health-data", "runtime", "configs", "config", "cache", "node_modules", "dist", "build", "vendor", "lib3d", "lib", "raw", "backups", "models", "graphify-out", "private", "personal", "secrets", "credentials", ".git", ".venv", "__pycache__", "consume", "media", "export", ".dart_tool", "signing", "keystore", "keystores", "artifacts"}
MAX_FILE = 512 * 1024
MAX_TOTAL = 20 * 1024 * 1024

def allowed(name):
    p = PurePosixPath(name)
    if p.is_absolute() or ".." in p.parts or not any(name.startswith(x) for x in ROOTS) and name not in MANIFESTS:
        return False
    if any(x.lower() in DENY or x.lower().startswith((".env", ".ssh", ".codex", ".claude")) or re.search(r"(?:secret|credential|password|private[_-]?key|api[_-]?key)", x, re.I) for x in p.parts):
        return False
    if p.name.lower() in {"key.properties", "local.properties", "google-services.json", "google_service_info.plist"} or any("keystore" in x.lower() for x in p.parts):
        return False
    if name in MANIFESTS:
        return True
    if name.startswith(".github/workflows/"):
        return p.suffix in {".yaml", ".yml"}
    if p.name in {"compose.yml", "compose.yaml", "docker-compose.yml", "docker-compose.sandbox.yml"}:
        return True
    return p.suffix.lower() in CODE_SUFFIXES and not p.name.endswith((".min.js", ".min.mjs", ".generated.ts"))

def git(*args):
    return subprocess.check_output(["git", *args])

def stage(dest, manifest):
    dest.mkdir(parents=True, exist_ok=True)
    if any(dest.iterdir()):
        raise ValueError("Source snapshot must be empty")
    files = []
    total = 0
    # Read immutable blobs, not the live checkout; symlinks and submodules are excluded.
    for entry in git("ls-tree", "-r", "-z", "HEAD").split(b"\0"):
        if not entry:
            continue
        meta, raw_name = entry.split(b"\t", 1)
        mode, kind, oid = meta.decode("ascii").split()
        name = raw_name.decode("utf-8")
        if kind != "blob" or mode not in {"100644", "100755"} or not allowed(name):
            continue
        size = int(git("cat-file", "-s", oid))
        if size > MAX_FILE:
            continue
        if total + size > MAX_TOTAL:
            raise ValueError("Source snapshot exceeds bound")
        raw = git("cat-file", "blob", oid)
        path = dest / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(raw)
        total += size
        files.append(name)
    if not files:
        raise ValueError("No allowed source files")
    manifest.write_text(json.dumps({"source_sha": git("rev-parse", "HEAD").decode().strip(), "files": sorted(files), "bytes": total}, indent=2)+"\n")
    print(f"Staged {len(files)} committed source files ({total} bytes).")

def dump(path, obj):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(obj, ensure_ascii=False, indent=2)+"\n", encoding="utf-8")

def jsonl(path, rows):
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", encoding="utf-8") as out:
        for row in rows:
            out.write(json.dumps(row, ensure_ascii=False, separators=(",", ":"))+"\n")

def prefix(label):
    return (re.sub(r"[^a-z0-9]", "", label.lower()) + "__")[:2]

def source_path(raw, allowed_files):
    if not isinstance(raw, str):
        return None
    raw = raw.replace("\\", "/")
    for start in ("/workspace/", "./"):
        if raw.startswith(start):
            raw = raw[len(start):]
            break
    return raw if raw in allowed_files else None

def build_index(graph, manifest, dest):
    files = set(manifest["files"])
    nodes, links = graph.get("nodes"), graph.get("links", graph.get("edges"))
    if not isinstance(nodes, list) or not nodes or not isinstance(links, list):
        raise ValueError("Unexpected or empty Graphify graph")
    by_file = collections.defaultdict(list)
    by_symbol = collections.defaultdict(list)
    node_map = {}
    neighbors = collections.defaultdict(collections.Counter)
    for n in nodes:
        path = source_path(n.get("source_file"), files)
        label = n.get("label")
        if not path or not isinstance(label, str) or not label.strip() or len(label) > 180:
            continue
        line = str(n.get("source_location") or "")
        if not re.fullmatch(r"L?\d+(?:-L?\d+)?", line):
            line = ""
        row = {"symbol": label, "file": path, "line": line}
        by_file[path].append(row)
        by_symbol[prefix(label)].append(row)
        node_map[n["id"]] = path
    if not by_file:
        raise ValueError("No graph nodes mapped to staged files")
    for edge in links:
        a, b = node_map.get(edge.get("source")), node_map.get(edge.get("target"))
        if a and b and a != b:
            relation = str(edge.get("relation") or "related")[:60]
            confidence = str(edge.get("confidence") or "UNKNOWN")[:20]
            neighbors[a][(b, relation, confidence)] += 1
            neighbors[b][(a, relation, confidence)] += 1
    order = lambda r: (r["symbol"].casefold(), r["file"], r["line"])
    for key, rows in sorted(by_symbol.items()):
        # Stable shards, split big prefixes for bounded connector reads.
        rows = sorted(rows, key=order)
        for i in range(0, len(rows), 150):
            jsonl(dest / "index" / "symbols" / f"{key}-{i//150:03}.jsonl", rows[i:i+150])
    summary = []
    for path in sorted(files):
        rows = sorted(by_file.get(path, []), key=order)
        related = [{"file": other, "relation": rel, "confidence": conf, "edges": count}
                   for (other, rel, conf), count in neighbors[path].most_common(40)]
        dump(dest / "index" / "files" / (path+".json"), {"file": path, "symbols": rows, "related_files": related, "related_truncated": len(neighbors[path])>40})
        summary.append({"file":path,"symbols":len(rows),"neighbors":len({k[0] for k in neighbors[path]})})
    jsonl(dest / "index" / "files.jsonl", summary)
    counts = {k: (len(v)+149)//150 for k,v in sorted(by_symbol.items())}
    dump(dest / "index" / "symbols.json", counts)
    dump(dest / "manifest.json", {"source_sha":manifest["source_sha"],"graphify_version":VERSION,"mode":"isolated code-only; network disabled during extraction","source_files":len(files),"indexed_files":len(by_file),"nodes":len(nodes),"edges":len(links),"symbol_shards":sum(counts.values()),"source_bytes":manifest["bytes"]})
    print(f"Graphify: {len(nodes)} nodes / {len(links)} edges / {len(by_file)} indexed files.")

def main():
    p = argparse.ArgumentParser()
    sub = p.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("stage")
    s.add_argument("dest", type=Path)
    s.add_argument("manifest", type=Path)
    i = sub.add_parser("index")
    i.add_argument("graph", type=Path)
    i.add_argument("manifest", type=Path)
    i.add_argument("dest", type=Path)
    a = p.parse_args()
    if a.cmd == "stage":
        stage(a.dest, a.manifest)
    else:
        build_index(json.loads(a.graph.read_text()), json.loads(a.manifest.read_text()), a.dest)

if __name__ == "__main__":
    main()
