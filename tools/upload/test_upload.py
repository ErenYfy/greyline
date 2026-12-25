"""Uploads a small pack to a pretend Roblox on this computer, with everything
that can go wrong on the way: `python tools/upload/test_upload.py`"""

import base64
import collections
import hashlib
import json
import os
import subprocess
import sys
import tempfile
import threading
import unittest
import zipfile
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import ids  # noqa: E402
import upload  # noqa: E402

KEY = "secret-key-for-the-test"


class Pretend(BaseHTTPRequestHandler):
    def log_message(self, *_):
        pass

    def answer(self, code, what, **headers):
        body = json.dumps(what).encode()
        self.send_response(code)
        for name, value in headers.items():
            self.send_header(name.replace("_", "-"), value)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_POST(self):
        site, body = self.server, self.rfile.read(int(self.headers["Content-Length"]))
        assert self.headers["x-api-key"] == KEY
        if self.path.endswith(":archive"):
            site.archived.append(self.path.split("/")[-1])
            return self.answer(200, {"state": "Archived"})
        about = json.loads(body.split(b"\r\n\r\n")[1].split(b"\r\n--")[0])
        name, kind = about["displayName"], about["assetType"]
        assert about["creationContext"]["creator"]["userId"] == "77"
        with site.lock:
            site.tries[name] += 1
            if site.tries[name] <= site.busy.get(name, 0):
                return self.answer(429, {"message": "Too many requests"}, Retry_After="0")
            if site.banned:
                return self.answer(403, {"message": "User is moderated"})
            if name in site.bad:
                return self.answer(400, {"message": f"bad file {KEY}"})
            if kind == "Audio" and site.audio == 0:
                return self.answer(429, {"message": "Monthly quota exceeded"})
            site.audio -= kind == "Audio"
            site.sent.append(name)
            if about.get("published") is False:
                site.drafts.append(name)
            site.operations.append(name)
            self.answer(200, {"path": f"operations/{len(site.operations)}"})

    def do_GET(self):
        site, number = self.server, int(self.path.rsplit("/", 1)[1])
        with site.lock:
            if site.asleep:
                return self.answer(200, {"path": f"operations/{number}"})
            if self.path.startswith("/assets/v1/assets/"):
                number -= 1000
            states = site.states.get(site.operations[number - 1], ["Approved"])
            state = states.pop(0) if len(states) > 1 else states[0]
            state = {"moderationState": f"MODERATION_STATE_{state.upper()}"}
            if self.path.startswith("/assets/v1/assets/"):
                return self.answer(200, {"moderationResult": state})
            done = {"assetId": str(1000 + number), "moderationResult": state}
            self.answer(200, {"done": True, "response": done})


class Uploading(unittest.TestCase):
    def setUp(self):
        self.site = ThreadingHTTPServer(("127.0.0.1", 0), Pretend)
        self.site.lock, self.site.tries = threading.Lock(), collections.Counter()
        self.site.sent, self.site.operations, self.site.drafts = [], [], []
        self.site.busy, self.site.bad, self.site.audio, self.site.asleep = {}, set(), 100, False
        self.site.banned, self.site.states, self.site.archived = False, {}, []
        threading.Thread(target=self.site.serve_forever, daemon=True).start()
        self.address = f"http://127.0.0.1:{self.site.server_port}"
        self.folder = tempfile.TemporaryDirectory()
        self.pack = self.folder.name
        self.write({"model/Guns/a": b"a", "picture/b": b"b", "sound/c": b"c", "sound/d": b"d"})

    def tearDown(self):
        self.site.shutdown()
        self.site.server_close()
        self.folder.cleanup()

    def write(self, contents):
        os.makedirs(f"{self.pack}/parts", exist_ok=True)
        endings = {"model": ("Model", ".fbx"), "picture": ("Image", ".png"), "sound": ("Audio", ".wav")}
        self.files = []
        with zipfile.ZipFile(f"{self.pack}/parts/001.zip", "w") as part:
            for i, (key, data) in enumerate(contents.items()):
                kind, ending = endings[key.split("/")[0]]
                part.writestr(f"{i}{ending}", data)
                sha = hashlib.sha256(data).hexdigest()
                self.files.append({"key": key, "kind": kind, "file": f"{i}{ending}", "part": "001.zip", "sha": sha})
        with open(f"{self.pack}/plan.json", "w") as file:
            json.dump({"files": self.files}, file)

    def go(self):
        journal = upload.Journal(f"{self.pack}/journal.jsonl")
        site = upload.Roblox(self.address, KEY, 77, wait=0.001)
        full, failed = upload.run(self.pack, [f for f in self.files if "asset" not in journal.of(f)], journal, site)
        return journal, full, failed

    def test_texture_packs_come_out_of_the_log(self):
        with open(f"{self.pack}/looks.json", "w") as file:
            look = {"class": "SurfaceAppearance", "maps": {"ColorMap": "rbxassetid://5"}}
            json.dump({"aa11": look, "bb22": {**look, "clear": True}, "cc33": look}, file)
        ids.make_packs(self.pack, self.pack)
        with open(f"{self.pack}/{ids.PACKS}") as file:
            self.assertIn('["bb22"] = { class = "SurfaceAppearance", clear = true', file.read())
        # What Studio would write, made with Lune: aa11 has a pack, bb22 has none.
        script = f"{self.pack}/make.luau"
        with open(script, "w") as file:
            file.write("""local fs, roblox = require("@lune/fs"), require("@lune/roblox")
local serde, process = require("@lune/serde"), require("@lune/process")
local a: any, b: any = roblox.Instance.new("SurfaceAppearance"), roblox.Instance.new("SurfaceAppearance")
a.Name, b.Name = "aa11", "bb22"
a.TexturePack = "rbxassetid://777"
fs.writeFile(process.args[1], roblox.serializeModel({ a, b }))
""")
        subprocess.run(["lune", "run", script, f"{self.pack}/looks.rbxm"], check=True)
        with open(f"{self.pack}/looks.rbxm", "rb") as file:
            text = base64.b64encode(file.read()).decode()
        half = len(text) // 2
        with open(f"{self.pack}/studio.log", "w") as log:
            for piece, data in ((1, text[:half]), (2, text[half:])):
                log.write(f"0.1 GLPACK {json.dumps({'go': 1, 'piece': piece, 'of': 2, 'data': data})}\n")
        self.assertFalse(ids.read_packs(self.pack, self.pack, self.pack))
        self.assertEqual(ids.known(self.pack, "packs.json"), {"aa11": "rbxassetid://777"})
        self.assertEqual(sorted(ids.bare(self.pack)), ["bb22", "cc33"])

    def test_archive_takes_one_down_and_sends_nothing(self):
        done = subprocess.run(
            [sys.executable, f"{HERE}/upload.py", self.pack, "--user", "77", "--api", self.address, "--archive", "1234"],
            env={**os.environ, "ROBLOX_API_KEY": KEY}, capture_output=True, text=True,
        )
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertIn("Archived 1234", done.stdout)
        self.assertEqual((self.site.archived, self.site.sent), (["1234:archive"], []))

    def test_everything_once(self):
        self.site.busy = {"Guns/a": 3}
        journal, full, failed = self.go()
        self.assertEqual((full, failed), ({}, []))
        self.assertTrue(all(journal.of(f)["moderation"] == "Approved" for f in self.files))
        self.go()
        self.assertEqual(sorted(self.site.sent), ["Guns/a", "b", "c", "d"])

    def test_stopped_while_roblox_works(self):
        self.site.asleep = True
        journal, _, _ = self.go()
        self.assertTrue(all("asset" not in journal.of(f) for f in self.files))
        with open(f"{self.pack}/journal.jsonl", "a") as file:
            file.write('{"key": "sou')  # the power went
        self.site.asleep = False
        self.go()
        journal, _, _ = self.go()
        self.assertTrue(all("asset" in journal.of(f) for f in self.files))
        self.assertEqual(len(self.site.sent), 4)

    def test_sounds_run_out(self):
        self.site.audio = 1
        journal, full, failed = self.go()
        self.assertEqual((list(full), failed), (["Audio"], []))
        self.assertIn("asset", journal.of(self.files[1]))
        self.site.audio = 100
        self.go()
        self.assertEqual(sorted(self.site.sent), ["Guns/a", "b", "c", "d"])

    def test_waits_until_a_batch_is_judged(self):
        self.addCleanup(setattr, upload, "BATCH", upload.BATCH)
        upload.BATCH = 1
        self.site.states = {"Guns/a": ["Reviewing", "Reviewing", "Approved"]}
        journal, full, _ = self.go()
        self.assertEqual(full, {})
        self.assertEqual(journal.of(self.files[0])["moderation"], "Approved")
        self.assertEqual(len(self.site.sent), 4)

    def test_a_rejected_file_stops_everything(self):
        self.addCleanup(setattr, upload, "BATCH", upload.BATCH)
        upload.BATCH = 1
        self.site.states = {"b": ["Reviewing", "Rejected"]}
        journal, full, _ = self.go()
        self.assertEqual(self.site.sent, ["Guns/a", "b"])
        self.assertEqual(set(full), set(upload.KINDS))
        self.assertEqual(journal.of(self.files[1])["moderation"], "Rejected")

    def test_earlier_files_are_judged_first(self):
        journal, _, _ = self.go()
        row = journal.of(self.files[1])
        journal.write(self.files[1], asset=row["asset"], moderation="Reviewing")
        self.site.states = {"b": ["Rejected"]}
        self.write({"model/Guns/a": b"new", "picture/b": b"b"})
        site = upload.Roblox(self.address, KEY, 77, wait=0.001)
        full, _ = upload.run(self.pack, self.files[:1], journal, site, before=[self.files[1]])
        self.assertEqual((set(full), len(self.site.sent)), (set(upload.KINDS), 4))

    def test_drafts(self):
        site = upload.Roblox(self.address, KEY, 77, wait=0.001, draft=True)
        upload.run(self.pack, self.files, upload.Journal(f"{self.pack}/journal.jsonl"), site)
        self.assertEqual(sorted(self.site.drafts), ["Guns/a", "b"])

    def test_a_word_about_the_account_stops_everything(self):
        self.addCleanup(setattr, upload, "BATCH", upload.BATCH)
        upload.BATCH, self.site.banned = 1, True
        _, full, _ = self.go()
        self.assertIn("moderated", full["Audio"])
        self.assertEqual((self.site.sent, sum(self.site.tries.values())), ([], 1))

    def test_bad_file_and_a_changed_one(self):
        self.site.bad = {"b"}
        _, _, failed = self.go()
        self.assertEqual(len(failed), 1)
        self.assertNotIn(KEY, failed[0])
        self.site.bad = set()
        self.write({"model/Guns/a": b"new", "picture/b": b"b", "sound/c": b"c", "sound/d": b"d"})
        self.go()
        self.assertEqual(sorted(self.site.sent), ["Guns/a", "Guns/a", "b", "c", "d"])

    def test_dry_run_sends_nothing(self):
        env = {**os.environ, "ROBLOX_API_KEY": KEY}
        command = [sys.executable, f"{HERE}/upload.py", self.pack, "--user", "77", "--dry-run", "--api", self.address]
        out = subprocess.run(command, env=env, capture_output=True, text=True, check=True).stdout
        self.assertIn("Every file is there and whole.", out)
        self.assertNotIn(KEY, out)
        self.assertEqual(self.site.sent, [])
        with zipfile.ZipFile(f"{self.pack}/parts/001.zip", "w") as part:
            part.writestr("0.fbx", b"other")
        self.assertEqual(subprocess.run(command, env=env, capture_output=True).returncode, 1)

    def test_reading_the_meshes(self):
        self.go()
        asset = ids.uploaded(self.pack)["model/Guns/a"]
        ids.plugin(self.pack, self.pack)
        with open(f"{self.pack}/{ids.NAME}") as file:
            self.assertIn(f'["model/Guns/a"] = {asset},', file.read())
        row = {"key": "model/Guns/a", "asset": asset, "meshes": [{"name": "Barrel"}]}
        with open(f"{self.pack}/studio.log", "w") as file:
            file.write(f"2026 [print] GLMESH {json.dumps({**row, 'asset': 5})}\n")
        self.assertFalse(ids.read(self.pack, self.pack, self.pack))
        with open(f"{self.pack}/studio.log", "a") as file:
            file.write(f"2026 [print] GLMESH {json.dumps(row)}\n")
        self.assertTrue(ids.read(self.pack, self.pack, self.pack))
        self.assertFalse(os.path.exists(f"{self.pack}/{ids.NAME}"))

    def test_a_model_told_in_pieces(self):
        self.go()
        row = {"key": "model/Guns/a", "asset": ids.uploaded(self.pack)["model/Guns/a"], "of": 2}
        with open(f"{self.pack}/studio.log", "w") as file:
            file.write(f"GLMESH {json.dumps({**row, 'piece': 2, 'meshes': [{'name': 'Bolt'}]})}\n")
        self.assertFalse(ids.read(self.pack, self.pack, self.pack))
        with open(f"{self.pack}/studio.log", "a") as file:
            file.write(f"GLMESH {json.dumps({**row, 'piece': 1, 'meshes': [{'name': 'Barrel'}]})}\n")
        self.assertTrue(ids.read(self.pack, self.pack, self.pack))
        names = [mesh["name"] for mesh in ids.known(self.pack)["model/Guns/a"]["meshes"]]
        self.assertEqual(names, ["Barrel", "Bolt"])


if __name__ == "__main__":
    unittest.main()
