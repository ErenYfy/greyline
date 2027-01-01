"""Makes one readable page out of the notes the private test place took by itself (src/shared/Notes).

    python tools/notes/page.py <folder> > notes.md          entries copied from Roblox's page, one file each
    python tools/notes/page.py --universe <id> > notes.md   fetches them; the key in ROBLOX_API_KEY needs
                                                            only universe-datastores.objects:list and :read

The notes hold no names: "owner" is the game's owner, "friend 1" the first other person on that server.
Times are UTC in the notes; --hours 1 shows them in Berlin's winter time."""
import argparse, collections, glob, json, os, re, sys, urllib.parse, urllib.request

STORE = "TestNotes_1"
SITE = "https://apis.roblox.com/cloud/v2/"


def fetch(universe):
    def ask(path):
        request = urllib.request.Request(SITE + path, headers={"x-api-key": os.environ["ROBLOX_API_KEY"]})
        with urllib.request.urlopen(request, timeout=60) as answer:
            return json.load(answer)

    base, token, found = f"universes/{int(universe)}/data-stores/{STORE}/entries", "", {}
    while True:
        page = ask(f"{base}?maxPageSize=100&pageToken={urllib.parse.quote(token)}")
        for entry in page.get("dataStoreEntries", []):
            name = entry["id"]
            found[name] = ask(f"{base}/{urllib.parse.quote(name, safe='')}")["value"]
        token = page.get("nextPageToken", "")
        if not token:
            return found


def read(folder):
    found = {}
    for path in sorted(glob.glob(os.path.join(folder, "*"))):
        with open(path, encoding="utf-8-sig") as file:
            found[os.path.splitext(os.path.basename(path))[0]] = json.load(file)
    return found


def seconds(clock):
    h, m, s = map(int, clock.split(":"))
    return h * 3600 + m * 60 + s


class Line:
    def __init__(self, server, place, text):
        parts = text.split(" | ")
        self.server, self.place, self.at = server, place, seconds(parts[0])
        self.who, self.kind = parts[1], parts[2]
        last = re.fullmatch(r"(\d+) times, last (\d\d:\d\d:\d\d)", parts[-1]) if len(parts) > 4 else None
        self.times = int(last[1]) if last else 1
        self.text = " | ".join(parts[3:-1] if last else parts[3:])


def lines_of(entries):
    """All servers in the order things happened. A test may go past midnight."""
    days, lines = sorted({name[:10] for name in entries}), []
    for name, value in entries.items():
        start = re.search(r"(\d\d)-(\d\d)-(\d\d) ", name[10:] + " ")
        began, day = seconds(":".join(start.groups())) if start else 0, days.index(name[:10]) * 86400
        for text in value["lines"]:
            line = Line(name, value["place"], text)
            line.at += day + (86400 if line.at < began - 60 else 0)
            lines.append(line)
    return sorted(lines, key=lambda line: line.at)


def trips(lines):
    """For each person: START, leaves, is on the other server, stands in the raid."""
    now, done = {}, []
    for line in lines:
        mine = now.get(line.who)
        if line.text == "presses START":
            now[line.who] = {"start": line.at, "tries": 0}
        elif mine and line.text == "stops waiting":
            del now[line.who]
        elif line.text.startswith("leaves for the raid"):
            mine = now.setdefault(line.who, {"start": line.at, "tries": 0})
            mine.setdefault("left", line.at)
            mine["tries"] += 1
        elif mine and "left" in mine and line.place == "raid" and line.text == "is on this server":
            mine["came"] = line.at
        elif mine and "came" in mine and line.kind == "raid" and line.text.startswith("goes in"):
            done.append((line.who, mine, line.at))
            del now[line.who]
    return done, now


def page(entries, hours=0):
    lines = lines_of(entries)

    def clock(at):
        at = (at + round(hours * 3600)) % 86400
        return f"{at // 3600:02d}:{at // 60 % 60:02d}:{at % 60:02d}"

    out = ["# What the test place wrote down", ""]
    people = sorted({line.who for line in lines if line.who != "server"})
    wrong = [line for line in lines if line.kind == "wrong"]
    done, lost = trips(lines)
    failed = [line for line in lines if "could not be moved" in line.text]
    bad = collections.OrderedDict()
    for line in lines:
        if line.kind in ("error", "warning", "missing"):
            side = "server" if line.who == "server" else "player"
            one = bad.setdefault((line.kind, side, line.text), {"times": 0, "who": set(), "first": line.at, "place": line.place})
            one["times"] += line.times
            one["who"].add(line.who)
    count = collections.Counter(kind for kind, _, _ in bad)
    out += [
        f"{len(entries)} servers, {len(people)} people ({', '.join(people)}). "
        f"Marked with the key: {len(wrong)}. Different errors: {count['error']}, warnings: {count['warning']}, "
        f"things that didn't load: {count['missing']}. Trips that failed for good: {len(failed)}.",
        "",
    ]
    for name, value in sorted(entries.items()):
        cut = f", {value['lost']} lines had no room" if value.get("lost") else ""
        out.append(f"- {name}: version {value.get('version')}, {len(value['lines'])} lines{cut}")

    out += ["", "## Marked as wrong, and what happened in the 30 seconds before", ""]
    for mark in wrong:
        out.append(f"**{clock(mark.at)}, {mark.who}:** {mark.text}")
        for line in lines:
            if 0 <= mark.at - line.at <= 30 and line.server == mark.server and line.kind not in ("wrong", "speed"):
                out.append(f"- {mark.at - line.at} s before: {line.who}, {line.kind}: {line.text[:160]}")
        out.append("")
    if not wrong:
        out += ["Nobody pressed the key.", ""]

    out += ["## From START into the town", "", "| When | Who | Waiting in the lobby | Trip | Until they stand there | Tries |", "|---|---|---|---|---|---|"]
    for who, trip, stands in done:
        out.append(
            f"| {clock(trip['start'])} | {who} | {trip['left'] - trip['start']} s | {trip['came'] - trip['left']} s "
            f"| {stands - trip['came']} s | {trip['tries']} |"
        )
    for who, trip in lost.items():
        out.append(f"| {clock(trip['start'])} | {who} | never stood in the town | | | {trip['tries']} |")
    loads = [line for line in lines if line.kind == "waiting"]
    out += [""] + [f"- {clock(line.at)} {line.who}, {line.place}: {line.text}" for line in loads]

    out += ["", "## In the raid", ""]
    for line in lines:
        if line.kind == "raid":
            out.append(f"- {clock(line.at)} {line.who} {line.text}")

    out += ["", "## Errors, warnings, things that didn't load", "", "| What | Where | How often | Who | First | Text |", "|---|---|---|---|---|---|"]
    order = {"error": 0, "missing": 1, "warning": 2}
    for (kind, side, text), one in sorted(bad.items(), key=lambda x: (order[x[0][0]], -x[1]["times"])):
        safe = text.replace("|", "/").replace("`", "'")[:300]
        out.append(f"| {kind} | {one['place']}, {side} | {one['times']} | {', '.join(sorted(one['who']))} | {clock(one['first'])} | `{safe}` |")

    out += ["", "## How fast it ran, minute by minute", ""]
    for line in lines:
        if line.kind in ("speed", "screen"):
            out.append(f"- {clock(line.at)} {line.place}, {line.who}: {line.text}")
    other = [line for line in lines if line.kind in ("server", "trip")]
    out += ["", "## Trips and the guard against cheating, every line", ""]
    out += [f"- {clock(line.at)} {line.place}, {line.who}: {line.text}" for line in other]
    return "\n".join(out) + "\n"


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("folder", nargs="?")
    parser.add_argument("--universe")
    parser.add_argument("--hours", type=float, default=0)
    asked = parser.parse_args()
    if not asked.folder and not asked.universe:
        sys.exit(__doc__)
    found = fetch(asked.universe) if asked.universe else read(asked.folder)
    sys.stdout.reconfigure(encoding="utf-8")
    print(page(found, asked.hours), end="")
