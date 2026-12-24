"""Uploads what tools/upload/plan.py packed to Roblox. Stops and goes on safely.

    python tools/upload/upload.py <pack> --user <Roblox user id> --dry-run
    python tools/upload/upload.py <pack> --user <Roblox user id>

Everything done is written to <pack>/journal.jsonl at once, so run it again after
a stop and it goes on where it was: a file that is up is never sent twice, and
one that Roblox was still working on is only asked about. A changed file is
sent again. When Roblox takes no more of one kind (sounds have a monthly limit),
the other kinds go on, and the rest waits for a later run.

--dry-run checks every file and the state, and sends nothing. --only Model,
Image or Audio, and --most N, send a part of it. The key is read from the
environment variable ROBLOX_API_KEY only, and never shown or written down.

Standard library only. Ends with 0 when everything is up, 2 when something
waits, 1 when something failed.
"""

import argparse
import collections
import hashlib
import json
import os
import sys
import threading
import time
import urllib.error
import urllib.request
import uuid
import zipfile
from concurrent.futures import ThreadPoolExecutor

ROBLOX = "https://apis.roblox.com"
TYPES = {".fbx": "model/fbx", ".png": "image/png", ".wav": "audio/wav", ".ogg": "audio/ogg", ".mp3": "audio/mpeg"}
KINDS = ("Model", "Image", "Audio")


class Full(Exception):
    """Roblox takes no more of this kind for now."""


class Refused(Exception):
    """Roblox doesn't take this file, or not from this key."""


def api_key():
    key = os.environ.get("ROBLOX_API_KEY")
    if not key and sys.platform == "win32":
        import winreg  # set for the user, but after this shell was opened

        try:
            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, "Environment") as folder:
                key = winreg.QueryValueEx(folder, "ROBLOX_API_KEY")[0]
        except OSError:
            pass
    return key.strip() if key else None


class Roblox:
    def __init__(self, address, key, user, wait=2.0):
        self.address, self.key, self.user, self.wait = address, key, user, wait
        self.calm = 0.0  # nobody sends before this time

    def call(self, method, path, body=None, kind=None):
        headers = {"x-api-key": self.key}
        if kind:
            headers["Content-Type"] = kind
        problem = ""
        for attempt in range(7):
            time.sleep(max(0.0, self.calm - time.monotonic()))
            request = urllib.request.Request(self.address + path, body, headers, method=method)
            try:
                with urllib.request.urlopen(request, timeout=120) as answer:
                    return json.loads(answer.read() or b"{}")
            except urllib.error.HTTPError as error:
                problem = f"{error.code} {error.read().decode('utf-8', 'replace')[:300]}".replace(self.key, "***")
                if error.code == 429:
                    if "quota" in problem.lower() or "month" in problem.lower():
                        raise Full(problem) from None
                    asked = error.headers.get("Retry-After") or ""
                    pause = float(asked) if asked.isdigit() else self.wait * 2**attempt
                    if pause > 300:
                        raise Full(problem) from None
                    self.calm = time.monotonic() + pause
                elif error.code < 500:
                    raise Refused(problem) from None
                else:
                    time.sleep(self.wait * 2**attempt)
            except (urllib.error.URLError, TimeoutError, ConnectionError) as error:
                # The answer to a file that was sent may be lost. Sending it again
                # can leave a second copy on the account, which does no harm.
                problem = type(error).__name__
                time.sleep(self.wait * 2**attempt)
        raise Full(f"no luck after 7 tries: {problem}")

    def send(self, file, data):
        """Hands a file over. Returns the operation to ask about."""
        ending = os.path.splitext(file["file"])[1]
        about = {
            "assetType": file["kind"],
            "displayName": file["key"].split("/", 1)[1][-50:],
            "description": "Game asset",
            "creationContext": {"creator": {"userId": str(self.user)}},
        }
        edge = uuid.uuid4().hex
        body = b"".join((
            f'--{edge}\r\nContent-Disposition: form-data; name="request"\r\n'
            f"Content-Type: application/json\r\n\r\n{json.dumps(about)}\r\n"
            f'--{edge}\r\nContent-Disposition: form-data; name="fileContent"; filename="{file["file"]}"\r\n'
            f"Content-Type: {TYPES[ending]}\r\n\r\n".encode(),
            data,
            f"\r\n--{edge}--\r\n".encode(),
        ))
        answer = self.call("POST", "/assets/v1/assets", body, f"multipart/form-data; boundary={edge}")
        operation = answer.get("path", "").removeprefix("operations/") or answer.get("operationId")
        if not operation:
            raise Refused("no operation in the answer")
        return operation

    def result(self, operation):
        """The asset id and what the moderation says, or None while it works on it."""
        for attempt in range(10):
            answer = self.call("GET", f"/assets/v1/operations/{operation}")
            if answer.get("done"):
                if "error" in answer:
                    problem = str(answer["error"].get("message", answer["error"]))[:300]
                    if "quota" in problem.lower() or "limit" in problem.lower():
                        raise Full(problem)
                    raise Refused(problem)
                done = answer.get("response", {})
                if not str(done.get("assetId", "")).isdigit():
                    raise Refused("done, but without an asset id")
                state = done.get("moderationResult", {}).get("moderationState", "")
                return int(done["assetId"]), state.removeprefix("MODERATION_STATE_").capitalize()
            time.sleep(min(self.wait * 1.5**attempt, 20))
        return None


class Journal:
    """One line for each thing that happened. The newest line of a file counts."""

    def __init__(self, path):
        self.path, self.lock, self.state = path, threading.Lock(), {}
        if os.path.exists(path):
            with open(path, encoding="utf-8") as lines:
                for line in lines:
                    try:
                        row = json.loads(line)
                    except ValueError:
                        continue  # cut off when the power went
                    self.state[row["key"], row["sha"]] = row

    def of(self, file):
        return self.state.get((file["key"], file["sha"]), {})

    def write(self, file, **what):
        row = {"key": file["key"], "sha": file["sha"], **what}
        with self.lock:
            self.state[row["key"], row["sha"]] = row
            start = "\n" if self.cut() else ""
            with open(self.path, "a", encoding="utf-8") as out:
                out.write(start + json.dumps(row) + "\n")
                out.flush()
                os.fsync(out.fileno())

    def cut(self):
        if not os.path.exists(self.path) or os.path.getsize(self.path) == 0:
            return False
        with open(self.path, "rb") as file:
            file.seek(-1, os.SEEK_END)
            return file.read(1) != b"\n"


def read(pack, file):
    with zipfile.ZipFile(f"{pack}/parts/{file['part']}") as part:
        data = part.read(file["file"])
    if hashlib.sha256(data).hexdigest() != file["sha"]:
        raise Refused("the file in the pack is damaged")
    return data


def check(pack, files):
    """Reads every file once. Returns what is wrong."""
    wrong = []
    for file in files:
        try:
            data = read(pack, file)
            if len(data) > 20_000_000:
                wrong.append(f"{file['key']}: {len(data):,} bytes, Roblox takes 20 MB")
        except (Refused, OSError, KeyError, zipfile.BadZipFile) as problem:
            wrong.append(f"{file['key']}: {type(problem).__name__} {problem}")
    return wrong


def run(pack, files, journal, roblox, workers=4, say=print):
    """Uploads what isn't up yet. Returns {kind: why it stopped} and the failures."""
    full, failed, done = {}, [], collections.Counter()

    def one(file):
        if file["kind"] in full:
            return
        try:
            operation = journal.of(file).get("operation")
            if operation is None:
                operation = roblox.send(file, read(pack, file))
                journal.write(file, operation=operation)
            result = roblox.result(operation)
            if result:
                journal.write(file, asset=result[0], moderation=result[1])
                done[file["kind"]] += 1
                if sum(done.values()) % 100 == 0:
                    say(f"{sum(done.values())} up")
        except Full as problem:
            if file["kind"] not in full:
                full[file["kind"]] = str(problem)
        except (Refused, OSError, KeyError) as problem:
            failed.append(f"{file['key']}: {problem}")
            if journal.of(file).get("operation"):
                journal.write(file, problem=str(problem))  # send it again next time
        if len(failed) >= 20 and not done:
            for kind in KINDS:
                full.setdefault(kind, "nothing works, see the problems")

    with ThreadPoolExecutor(workers) as pool:
        list(pool.map(one, files))
    return full, failed


def main():
    args = argparse.ArgumentParser()
    args.add_argument("pack")
    args.add_argument("--user", required=True, help="Roblox user id of the owner")
    args.add_argument("--dry-run", action="store_true")
    args.add_argument("--only", choices=KINDS)
    args.add_argument("--most", type=int, help="send at most this many files")
    args.add_argument("--api", default=ROBLOX, help=argparse.SUPPRESS)
    args = args.parse_args()
    with open(f"{args.pack}/plan.json", encoding="utf-8") as file:
        files = json.load(file)["files"]
    journal = Journal(f"{args.pack}/journal.jsonl")
    files = [f for f in files if args.only in (None, f["kind"])]
    todo = [f for f in files if "asset" not in journal.of(f)]
    for kind in KINDS:
        all_of = [f for f in files if f["kind"] == kind]
        if all_of:
            print(f"{kind}: {len(all_of)}, still to do {sum(f['kind'] == kind for f in todo)}")
    if args.dry_run:
        wrong = check(args.pack, todo)
        print("\n".join(wrong[:50]) or "Every file is there and whole.")
        print("The key is set." if api_key() else "ROBLOX_API_KEY is not set.")
        print("Nothing was sent.")
        sys.exit(1 if wrong else 0)
    key = api_key()
    if not key:
        sys.exit("ROBLOX_API_KEY is not set.")
    full, failed = run(args.pack, todo[: args.most], journal, Roblox(args.api, key, args.user))
    for kind, why in full.items():
        print(f"STOPPED {kind}: {why}")
    for line in failed[:50]:
        print(f"FAILED {line}")
    held = [f["key"] for f in files if journal.of(f).get("moderation") not in (None, "", "Approved")]
    if held:
        print(f"{len(held)} not approved by the moderation yet: {', '.join(held[:20])}")
    left = sum("asset" not in journal.of(f) for f in files)
    print(f"{len(files) - left} of {len(files)} are up.")
    sys.exit(1 if failed else 2 if left else 0)


if __name__ == "__main__":
    main()
