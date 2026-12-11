#!/usr/bin/env python3
"""Uploads one large asset pack to App Store Connect across several runs, so each run can stay
short (useful when a long-running background upload would be throttled).

Usage (after `source ~/Projects/AppStoreConnect/credentials.env`):
    python3 -I Scripts/upload_asset_pack_in_steps.py PACK_ID AAR_PATH [SECONDS]

The first run creates a new pack version and an upload reservation. Every run then sends parts
that haven't been sent yet for up to SECONDS (default 500), and records progress next to the .aar
in <AAR>.upload.json. When every part is sent, the run commits the upload.
"""
import json
import os
import sys
import time
from concurrent.futures import ThreadPoolExecutor, as_completed

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from asc_api import call  # noqa: E402
from app_store_setup import find_app, get_all, put_chunk  # noqa: E402


def main():
    pack_id, path = sys.argv[1], sys.argv[2]
    budget = float(sys.argv[3]) if len(sys.argv) > 3 else 500
    state_path = path + ".upload.json"
    size = os.path.getsize(path)

    if os.path.exists(state_path):
        state = json.load(open(state_path))
    else:
        app_id = find_app()
        packs = {p["attributes"]["assetPackIdentifier"]: p["id"] for p in get_all(f"/v1/apps/{app_id}/backgroundAssets")}
        body = {"data": {"type": "backgroundAssetVersions",
                         "relationships": {"backgroundAsset": {"data": {"type": "backgroundAssets", "id": packs[pack_id]}}}}}
        status, result = call("POST", "/v1/backgroundAssetVersions", body)
        if status >= 300:
            raise SystemExit(f"new version failed: {status} {result}")
        version = result["data"]
        body = {"data": {"type": "backgroundAssetUploadFiles",
                         "attributes": {"assetType": "ASSET", "fileName": os.path.basename(path), "fileSize": size},
                         "relationships": {"backgroundAssetVersion": {"data": {
                             "type": "backgroundAssetVersions", "id": version["id"]}}}}}
        status, result = call("POST", "/v1/backgroundAssetUploadFiles", body)
        if status >= 300:
            raise SystemExit(f"reservation failed: {status} {result}")
        state = {"version": version["attributes"].get("version"), "upload": result["data"]["id"],
                 "operations": result["data"]["attributes"]["uploadOperations"], "done": []}
        json.dump(state, open(state_path, "w"))
        print(f"{pack_id} version {state['version']}: {len(state['operations'])} parts reserved", flush=True)

    done = set(state["done"])
    remaining = [i for i in range(len(state["operations"])) if i not in done]
    print(f"{len(done)}/{len(state['operations'])} parts already sent", flush=True)
    deadline = time.time() + budget
    with ThreadPoolExecutor(max_workers=6) as pool:
        futures = {}
        queue = list(remaining)
        while queue or futures:
            while queue and len(futures) < 6 and time.time() < deadline:
                index = queue.pop(0)
                futures[pool.submit(put_chunk, path, state["operations"][index])] = index
            if not futures:
                break
            for future in as_completed(list(futures)):
                index = futures.pop(future)
                future.result()
                done.add(index)
                state["done"] = sorted(done)
                json.dump(state, open(state_path, "w"))
                break
    print(f"{len(done)}/{len(state['operations'])} parts sent", flush=True)

    if len(done) == len(state["operations"]):
        body = {"data": {"type": "backgroundAssetUploadFiles", "id": state["upload"], "attributes": {"uploaded": True}}}
        status, result = call("PATCH", f"/v1/backgroundAssetUploadFiles/{state['upload']}", body)
        print("committed" if status < 300 else f"commit failed: {status} {result}", flush=True)
        if status < 300:
            os.rename(state_path, state_path + ".committed")


if __name__ == "__main__":
    main()
