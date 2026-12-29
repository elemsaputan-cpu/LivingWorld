#!/usr/bin/env python3
"""Fast checks that need no Godot install. Not a GDScript compiler."""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
REQUIRED = [
    "project.godot", "export_presets.cfg", ".github/workflows/android-build.yml",
    "PROJECT_STATUS.md", "ARCHITECTURE.md", "DEVELOPMENT_ROADMAP.md", "KNOWN_ISSUES.md",
    "ANDROID_BUILD_GUIDE.md", "MULTIPLAYER_GUIDE.md", "GITHUB_WORKFLOW_GUIDE.md",
    "RELEASE_NOTES.md", "FILE_MANIFEST.md", "UPLOAD_INSTRUCTIONS.md",
    "TESTING_REPORT.md", "THIRD_PARTY_NOTICES.md", "POPULATION_GUIDE.md", "PLAYER_GUIDE.md", "WORLD_SOCIETY_GUIDE.md", "assets/characters/person.glb", "ECONOMY_GUIDE.md", "TRANSPORT_GUIDE.md",
]
problems = [f"missing required file: {p}" for p in REQUIRED if not (ROOT / p).is_file()]

world_file = ROOT / "data/world/world.json"
try:
    transport = json.loads((ROOT / "data/world/transport.json").read_text(encoding="utf-8"))
    known = {s["id"] for s in json.loads(world_file.read_text(encoding="utf-8"))["settlements"]}
    for line in transport["lines"]:
        problems += [f"transport.json: unknown stop {s}" for s in line["stops"] if s not in known]
    problems += [f"transport.json: unknown station place {s}" for s in transport["stations"] if s["settlement"] not in known]
except (OSError, KeyError, ValueError) as error:
    problems.append(f"transport.json: {error}")
try:
    world = json.loads(world_file.read_text(encoding="utf-8"))
    ids = {s["id"] for s in world["settlements"]}
    for road in world["roads"]:
        if road["from"] not in ids or road["to"] not in ids:
            problems.append(f"world.json: road to unknown settlement {road}")
    for s in world["settlements"]:
        if s["type"] not in world["types"]:
            problems.append(f"world.json: unknown type {s['type']}")
except (OSError, KeyError, ValueError) as error:
    problems.append(f"world.json: {error}")

for path in ROOT.rglob("*"):
    rel = path.relative_to(ROOT)
    if not path.is_file() or rel.parts[0] in (".git", ".godot", "build"):
        continue
    if path.suffix in (".keystore", ".jks"):
        problems.append(f"signing key must not be committed: {rel}")
    if path.suffix not in (".gd", ".tscn", ".tres", ".godot", ".cfg"):
        continue
    text = path.read_text(encoding="utf-8")
    for ref in re.findall(r'"\*?res://([^"]+\.\w+)"', text):
        if not (ROOT / ref).is_file():
            problems.append(f"{rel}: missing resource res://{ref}")
    if path.suffix == ".gd":
        code = re.sub(r'"(\\.|[^"\\\n])*"', '""', text)
        code = re.sub(r"#.*", "", code)
        for pair in ("()", "[]", "{}"):
            if code.count(pair[0]) != code.count(pair[1]):
                problems.append(f"{rel}: unbalanced {pair}")
        if re.search(r"^\t* +\S", text, re.M):
            problems.append(f"{rel}: space indentation")

for problem in problems:
    print(problem)
print(f"{len(problems)} problem(s)")
sys.exit(1 if problems else 0)
