"""Upload every PNG (Image assets) and FBX (Model assets) in a folder to Roblox
via Open Cloud.

Usage:
    python tools/upload-images.py <folder> <out.json> [--user-id 185105675] [--dry-run]

The API key is read ONLY from the environment variable ROBLOX_API_KEY. The
process environment is checked first, then the Windows *User* environment
(registry), so shells opened before the key was set still work. The key is
never printed, logged or written anywhere.

Asset type: we upload with assetType "Image" (not "Decal"). An Image upload
returns the image asset id directly, and that is the id that texture
properties need: Shirt.ShirtTemplate / Pants.PantsTemplate / Decal.Texture =
"rbxassetid://<assetId>". A Decal upload would create a separate image asset
whose id is not returned, and scripts do not convert decal ids to image ids.
(Roblox docs, "Usage guide for assets", supported types: "Decal, Image".)

API (docs: create.roblox.com/docs/cloud/guides/usage-assets):
  POST https://apis.roblox.com/assets/v1/assets   header x-api-key
       multipart: request = JSON {assetType, displayName, description,
                  creationContext:{creator:{userId}}}, fileContent = png
       -> {"path": "operations/<id>"}
  GET  https://apis.roblox.com/assets/v1/operations/<id>
       -> {"done": true, "response": {"assetId": "...", "moderationResult": {...}}}
An FBX becomes a Model of MeshParts, one per mesh, without opening Studio's
importer. Mesh ids are read back with tools/studio_dump_models.luau.
Key permissions: Assets, Read + Write, for the user account that owns it.
Limits: one asset per call, file up to 20 MB, image under 8000x8000.

Output JSON: {"<file stem>": {"assetId": "...", "moderationState": "..."}}.
Files already present in the output JSON are skipped, so a rerun resumes.
Standard library only.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
import time
import urllib.error
import urllib.request
import uuid
from pathlib import Path

API = "https://apis.roblox.com/assets/v1"
DEFAULT_USER_ID = "185105675"  # ErenYfy


def get_api_key() -> str:
    key = os.environ.get("ROBLOX_API_KEY")
    if not key and sys.platform == "win32":
        import winreg

        try:
            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, "Environment") as k:
                key, _ = winreg.QueryValueEx(k, "ROBLOX_API_KEY")
        except OSError:
            key = None
    if not key:
        sys.exit("ROBLOX_API_KEY is not set (process or User environment).")
    return key.strip()


def http(method: str, url: str, key: str, body: bytes | None = None, ctype: str | None = None) -> dict:
    headers = {"x-api-key": key}
    if ctype:
        headers["Content-Type"] = ctype
    for attempt in range(6):
        req = urllib.request.Request(url, data=body, method=method, headers=headers)
        try:
            with urllib.request.urlopen(req, timeout=60) as r:
                return json.loads(r.read() or b"{}")
        except urllib.error.HTTPError as e:
            detail = e.read().decode("utf-8", "replace")[:500]
            if e.code in (429, 500, 502, 503, 504) and attempt < 5:
                time.sleep(2 ** attempt)
                continue
            raise RuntimeError(f"{method} {url} -> HTTP {e.code}: {detail}") from None
        except urllib.error.URLError:
            if attempt < 5:
                time.sleep(2 ** attempt)
                continue
            raise
    raise RuntimeError("unreachable")


# File suffix -> (asset type, content type, description).
KINDS = {
    ".png": ("Image", "image/png", "Greyline texture"),
    ".fbx": ("Model", "model/fbx", "Greyline model"),
}


def multipart(request_json: dict, filename: str, data: bytes, ctype: str) -> tuple[bytes, str]:
    boundary = uuid.uuid4().hex
    parts = [
        f"--{boundary}\r\nContent-Disposition: form-data; name=\"request\"\r\n"
        f"Content-Type: application/json\r\n\r\n".encode(),
        json.dumps(request_json).encode(),
        f"\r\n--{boundary}\r\nContent-Disposition: form-data; name=\"fileContent\"; "
        f"filename=\"{filename}\"\r\nContent-Type: {ctype}\r\n\r\n".encode(),
        data,
        f"\r\n--{boundary}--\r\n".encode(),
    ]
    return b"".join(parts), f"multipart/form-data; boundary={boundary}"


def upload(path: Path, user_id: str, key: str) -> dict:
    asset_type, file_type, description = KINDS[path.suffix.lower()]
    req = {
        "assetType": asset_type,
        "displayName": f"Greyline {path.stem}",
        "description": description,
        "creationContext": {"creator": {"userId": user_id}},
    }
    body, ctype = multipart(req, path.name, path.read_bytes(), file_type)
    op = http("POST", f"{API}/assets", key, body, ctype)
    op_path = op.get("path")
    if not op_path:
        raise RuntimeError(f"no operation path in response: {op}")
    for _ in range(60):
        if op.get("done"):
            break
        time.sleep(2)
        op = http("GET", f"{API}/{op_path}", key)
    if not op.get("done"):
        raise RuntimeError(f"operation {op_path} did not finish")
    if "error" in op:
        raise RuntimeError(f"operation {op_path} failed: {op['error']}")
    resp = op.get("response", {})
    return {
        "assetId": str(resp.get("assetId")),
        "moderationState": resp.get("moderationResult", {}).get("moderationState"),
    }


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("folder", type=Path)
    ap.add_argument("out", type=Path)
    ap.add_argument("--user-id", default=DEFAULT_USER_ID)
    ap.add_argument("--dry-run", action="store_true")
    a = ap.parse_args()

    files = sorted(f for f in a.folder.iterdir() if f.suffix.lower() in KINDS)
    if not files:
        sys.exit(f"no PNG or FBX files in {a.folder}")
    done = json.loads(a.out.read_text(encoding="utf-8")) if a.out.exists() else {}
    todo = [f for f in files if f.stem not in done]
    print(f"{len(files)} files, {len(todo)} to upload, user {a.user_id}")
    if a.dry_run:
        for f in todo:
            print("  would upload", f.name, f.stat().st_size, "bytes")
        return

    key = get_api_key()
    failed = 0
    for f in todo:
        try:
            done[f.stem] = upload(f, a.user_id, key)
            print(f"  {f.stem}: {done[f.stem]['assetId']} ({done[f.stem]['moderationState']})")
        except Exception as e:  # keep going, report at the end
            failed += 1
            print(f"  {f.stem}: FAILED {e}")
        a.out.parent.mkdir(parents=True, exist_ok=True)
        a.out.write_text(json.dumps(done, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    print(f"wrote {a.out} ({len(done)} entries, {failed} failed)")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
