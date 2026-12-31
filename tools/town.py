"""python3 tools/town.py <ways.json>: writes tests/town.luau, everything in the new town that can be searched.
ways.json comes from greyline-pack, loot-test/tools/ways.py."""
import json, os, re, sys
rows = []
for s in json.load(open(sys.argv[1]))["spots"]:
    lock = 0.2 if s["room"].startswith("shut in") or s["room"] == "number 9, workroom" else 0.5 if s["room"] == "wages room" else 1
    rows.append(" ".join([s["kind"], *(str(round(v)) for v in s["at"]), str(lock), *(str(v) for v in s.get("space", []))]))
path = os.path.join(os.path.dirname(__file__), "../tests/town.luau"); old = open(path).read()
open(path, "w").write(re.sub(r"(?<=\[\[\n).*?(?=\n\]\])", lambda m: "\n".join(sorted(rows)), old, flags=re.S))
