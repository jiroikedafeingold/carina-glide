#!/usr/bin/env python3
"""Finishes Carina Glide's App Store Connect setup through the API.

Usage (after `source ~/Projects/AppStoreConnect/credentials.env`):
    python3 -I Scripts/app_store_setup.py configure   # pricing, availability, rights, age rating, TestFlight
    python3 -I Scripts/app_store_setup.py duo         # upload iPhone Duo screenshots (fastlane can't yet)
    python3 -I Scripts/app_store_setup.py submit      # attach newest build and submit the version for review
    python3 -I Scripts/app_store_setup.py submit-tv   # the same for the Apple TV version (packs go with iOS)
    python3 -I Scripts/app_store_setup.py asset-packs [folder] [id ...]  # upload .aar asset packs
    python3 -I Scripts/app_store_setup.py tv-listing  # Apple TV description, promo text and screenshots

The app record itself and the App Privacy answers cannot be created through the API; they are
done once in App Store Connect on the web (see fastlane/SUBMISSION.md).
"""
import glob
import hashlib
import json
import os
import sys
import time
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from asc_api import call  # noqa: E402

BUNDLE_ID = "com.jirofeingold.carinaglide"
TESTFLIGHT_GROUP = "Carina Glide Testers"
TESTER = {"email": "jiro@feingold5.com", "firstName": "Jiro", "lastName": "Feingold"}


def ok(status, result, what):
    if status >= 300:
        print(f"  ✗ {what}: {status} {json.dumps(result.get('errors', result))[:600]}")
        return False
    print(f"  ✓ {what}")
    return True


def get_all(path):
    items, url = [], path
    while url:
        status, result = call("GET", url)
        if status >= 300:
            raise SystemExit(f"GET {url} failed: {status} {result}")
        items += result.get("data", [])
        url = result.get("links", {}).get("next")
    return items


def find_app():
    status, result = call("GET", f"/v1/apps?filter[bundleId]={BUNDLE_ID}")
    apps = result.get("data", [])
    if not apps:
        raise SystemExit("No App Store Connect app record for " + BUNDLE_ID + " yet. Create it first (fastlane/SUBMISSION.md).")
    return apps[0]["id"]


def set_free_price(app_id):
    status, result = call("GET", f"/v1/apps/{app_id}/appPricePoints?filter[territory]=USA&limit=200")
    free = next((p for p in result.get("data", []) if float(p["attributes"]["customerPrice"]) == 0), None)
    if not free:
        print("  ✗ could not find the free price point"); return
    body = {
        "data": {"type": "appPriceSchedules", "relationships": {
            "app": {"data": {"type": "apps", "id": app_id}},
            "baseTerritory": {"data": {"type": "territories", "id": "USA"}},
            "manualPrices": {"data": [{"type": "appPrices", "id": "${price}"}]}}},
        "included": [{"type": "appPrices", "id": "${price}", "attributes": {"startDate": None},
                      "relationships": {"appPricePoint": {"data": {"type": "appPricePoints", "id": free["id"]}}}}],
    }
    ok(*call("POST", "/v1/appPriceSchedules", body), "price: free")


def set_availability(app_id):
    territories = get_all("/v1/territories?limit=200")
    included, refs = [], []
    for index, territory in enumerate(territories):
        local_id = f"${{t{index}}}"
        refs.append({"type": "territoryAvailabilities", "id": local_id})
        included.append({"type": "territoryAvailabilities", "id": local_id, "attributes": {"available": True},
                         "relationships": {"territory": {"data": {"type": "territories", "id": territory["id"]}}}})
    body = {"data": {"type": "appAvailabilities", "attributes": {"availableInNewTerritories": True},
                     "relationships": {"app": {"data": {"type": "apps", "id": app_id}},
                                       "territoryAvailabilities": {"data": refs}}},
            "included": included}
    ok(*call("POST", "/v2/appAvailabilities", body), f"availability: all {len(territories)} territories")


def set_content_rights(app_id):
    body = {"data": {"type": "apps", "id": app_id,
                     "attributes": {"contentRightsDeclaration": "USES_THIRD_PARTY_CONTENT"}}}
    ok(*call("PATCH", f"/v1/apps/{app_id}", body), "content rights: third-party (NASA) content with rights")


def set_age_rating(app_id):
    status, result = call("GET", f"/v1/apps/{app_id}/appInfos")
    info = next((i for i in result.get("data", []) if i["attributes"].get("appStoreState") != "READY_FOR_SALE"),
                result["data"][0])
    status, result = call("GET", f"/v1/appInfos/{info['id']}/ageRatingDeclaration")
    declaration = result["data"]
    present = declaration["attributes"]
    # Nothing in the app touches any rated content: every frequency is NONE and every flag false.
    # Only the content questions are answered; regional overrides and info URLs are left alone.
    attributes = {key: "NONE" for key in FREQUENCY_KEYS if key in present}
    attributes.update({key: False for key in BOOLEAN_KEYS if key in present})
    for _ in range(4):
        body = {"data": {"type": "ageRatingDeclarations", "id": declaration["id"], "attributes": attributes}}
        status, result = call("PATCH", f"/v1/ageRatingDeclarations/{declaration['id']}", body)
        if status < 300:
            print("  ✓ age rating: all content NONE (4+)"); return
        # A field whose type differs from the guess is retried with the other answer type.
        retried = False
        for error in result.get("errors", []):
            key = error.get("source", {}).get("pointer", "").split("/")[-1]
            if key in attributes:
                attributes[key] = False if attributes[key] == "NONE" else "NONE"
                retried = True
        if not retried:
            break
    ok(status, result, "age rating")


FREQUENCY_KEYS = ["alcoholTobaccoOrDrugUseOrReferences", "contests", "gamblingSimulated", "gunsOrOtherWeapons",
                  "medicalOrTreatmentInformation", "profanityOrCrudeHumor", "sexualContentGraphicAndNudity",
                  "sexualContentOrNudity", "horrorOrFearThemes", "matureOrSuggestiveThemes",
                  "violenceCartoonOrFantasy", "violenceRealisticProlongedGraphicOrSadistic", "violenceRealistic",
                  "datingAndRelationships"]
BOOLEAN_KEYS = ["advertising", "gambling", "healthOrWellnessTopics", "lootBox", "messagingAndChat",
                "parentalControls", "ageAssurance", "sharedLocation", "socialMedia", "socialMediaAgeRestricted",
                "unrestrictedWebAccess", "userGeneratedContent"]


def set_up_testflight(app_id):
    groups = get_all(f"/v1/apps/{app_id}/betaGroups")
    group = next((g for g in groups if g["attributes"]["name"] == TESTFLIGHT_GROUP), None)
    if not group:
        body = {"data": {"type": "betaGroups",
                         "attributes": {"name": TESTFLIGHT_GROUP, "isInternalGroup": True, "hasAccessToAllBuilds": True},
                         "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}}
        status, result = call("POST", "/v1/betaGroups", body)
        if not ok(status, result, f"TestFlight internal group '{TESTFLIGHT_GROUP}'"):
            return
        group = result["data"]
    else:
        print(f"  ✓ TestFlight internal group '{TESTFLIGHT_GROUP}' exists")
    body = {"data": {"type": "betaTesters", "attributes": TESTER,
                     "relationships": {"betaGroups": {"data": [{"type": "betaGroups", "id": group["id"]}]}}}}
    status, result = call("POST", "/v1/betaTesters", body)
    if status == 409:
        print(f"  ✓ tester {TESTER['email']} already in TestFlight")
    else:
        ok(status, result, f"tester {TESTER['email']} added to TestFlight")


def editable_version(app_id, platform="IOS"):
    status, result = call("GET", f"/v1/apps/{app_id}/appStoreVersions?filter[platform]={platform}&limit=10")
    for version in result.get("data", []):
        if version["attributes"]["appStoreState"] in ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED",
                                                      "METADATA_REJECTED", "INVALID_BINARY"):
            return version
    raise SystemExit("No editable App Store version found.")


def newest_valid_build(app_id, version_string, platform="IOS"):
    for _ in range(40):
        status, result = call("GET", f"/v1/builds?filter[app]={app_id}&filter[preReleaseVersion.version]={version_string}"
                                      f"&filter[preReleaseVersion.platform]={platform}&sort=-uploadedDate&limit=5")
        builds = result.get("data", [])
        valid = [b for b in builds if b["attributes"]["processingState"] == "VALID"]
        if valid:
            return valid[0]
        print("  … waiting for the build to finish processing")
        time.sleep(30)
    raise SystemExit("No processed build found for version " + version_string)


def submit(app_id, platform="IOS", include_packs=True):
    version = editable_version(app_id, platform)
    version_string = version["attributes"]["versionString"]
    build = newest_valid_build(app_id, version_string, platform)
    body = {"data": {"type": "builds", "id": build["id"]}}
    ok(*call("PATCH", f"/v1/appStoreVersions/{version['id']}/relationships/build", body),
       f"attached build {build['attributes']['version']} to version {version_string}")
    body = {"data": {"type": "appStoreVersions", "id": version["id"], "attributes": {"releaseType": "AFTER_APPROVAL"}}}
    ok(*call("PATCH", f"/v1/appStoreVersions/{version['id']}", body), "release automatically after approval")
    # Reuse an open, unsubmitted review submission if an earlier attempt left one behind.
    status, result = call("GET", f"/v1/apps/{app_id}/reviewSubmissions?filter[state]=READY_FOR_REVIEW"
                                 f"&filter[platform]={platform}&limit=1")
    if result.get("data"):
        submission_id = result["data"][0]["id"]
        print("  ✓ reusing open review submission")
    else:
        body = {"data": {"type": "reviewSubmissions", "attributes": {"platform": platform},
                         "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}}
        status, result = call("POST", "/v1/reviewSubmissions", body)
        if not ok(status, result, "review submission created"):
            return
        submission_id = result["data"]["id"]
    body = {"data": {"type": "reviewSubmissionItems", "relationships": {
        "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": submission_id}},
        "appStoreVersion": {"data": {"type": "appStoreVersions", "id": version["id"]}}}}}
    status, result = call("POST", "/v1/reviewSubmissionItems", body)
    if status >= 300:
        print("  ✗ App Store Connect is blocking the submission:")
        for error in result.get("errors", []):
            for path, problems in error.get("meta", {}).get("associatedErrors", {}).items():
                for problem in problems:
                    print(f"      - {problem.get('title')} ({problem.get('detail')})")
        return
    print("  ✓ version added to the submission")
    # Downloadable images are Apple-hosted asset packs; App Store users only get a pack version
    # once it's approved, so submit the newest processed version of each with the app.
    for pack in (get_all(f"/v1/apps/{app_id}/backgroundAssets") if include_packs else []):
        pack_id = pack["attributes"]["assetPackIdentifier"]
        versions = [v for v in get_all(f"/v1/backgroundAssets/{pack['id']}/versions")
                    if v["attributes"].get("state") == "COMPLETE"]
        if not versions:
            print(f"  ✗ {pack_id}: no processed version to submit")
            continue
        newest = max(versions, key=lambda v: int(v["attributes"]["version"]))
        body = {"data": {"type": "reviewSubmissionItems", "relationships": {
            "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": submission_id}},
            "backgroundAssetVersion": {"data": {"type": "backgroundAssetVersions", "id": newest["id"]}}}}}
        ok(*call("POST", "/v1/reviewSubmissionItems", body),
           f"asset pack {pack_id} version {newest['attributes']['version']} added")
    body = {"data": {"type": "reviewSubmissions", "id": submission_id, "attributes": {"submitted": True}}}
    ok(*call("PATCH", f"/v1/reviewSubmissions/{submission_id}", body), "SUBMITTED FOR REVIEW")


DUO_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "fastlane", "screenshots_duo")
TV_METADATA_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "fastlane", "metadata_tv")
TV_SCREENSHOT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "fastlane", "screenshots_tv")


def upload_duo_screenshots(app_id):
    """fastlane deliver doesn't know iPhone Duo sizes yet, so upload them as APP_IPHONE_DUO sets."""
    version = editable_version(app_id)
    localizations = get_all(f"/v1/appStoreVersions/{version['id']}/appStoreVersionLocalizations")
    for localization in localizations:
        locale = localization["attributes"]["locale"]
        files = sorted(glob.glob(os.path.join(DUO_DIR, locale, "*.png")))
        if not files:
            continue
        upload_screenshot_set(localization, "APP_IPHONE_DUO", files)


def upload_screenshot_set(localization, display_type, files):
    """Replaces the localization's screenshots of one display type with `files`, in order."""
    locale = localization["attributes"]["locale"]
    for existing in get_all(f"/v1/appStoreVersionLocalizations/{localization['id']}/appScreenshotSets"):
        if existing["attributes"]["screenshotDisplayType"] == display_type:
            call("DELETE", f"/v1/appScreenshotSets/{existing['id']}")
    body = {"data": {"type": "appScreenshotSets", "attributes": {"screenshotDisplayType": display_type},
                     "relationships": {"appStoreVersionLocalization": {"data": {
                         "type": "appStoreVersionLocalizations", "id": localization["id"]}}}}}
    status, result = call("POST", "/v1/appScreenshotSets", body)
    if ok(status, result, f"{locale} {display_type} screenshot set"):
        set_id = result["data"]["id"]
        for path in files:
            data = open(path, "rb").read()
            body = {"data": {"type": "appScreenshots",
                             "attributes": {"fileName": os.path.basename(path), "fileSize": len(data)},
                             "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": set_id}}}}}
            status, result = call("POST", "/v1/appScreenshots", body)
            if not ok(status, result, f"  reserve {os.path.basename(path)}"):
                continue
            shot = result["data"]
            for operation in shot["attributes"]["uploadOperations"]:
                chunk = data[operation["offset"]:operation["offset"] + operation["length"]]
                request = urllib.request.Request(operation["url"], data=chunk, method=operation["method"])
                for header in operation.get("requestHeaders", []):
                    request.add_header(header["name"], header["value"])
                urllib.request.urlopen(request).read()
            body = {"data": {"type": "appScreenshots", "id": shot["id"],
                             "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}}
            ok(*call("PATCH", f"/v1/appScreenshots/{shot['id']}", body), f"  uploaded {os.path.basename(path)}")


def upload_tv_listing(app_id):
    """Sets the Apple TV version's description and promotional text from fastlane/metadata_tv, and its
    screenshots from fastlane/screenshots_tv (other locales fall back to the en-US screenshots)."""
    version = editable_version(app_id, "TV_OS")
    for localization in get_all(f"/v1/appStoreVersions/{version['id']}/appStoreVersionLocalizations"):
        locale = localization["attributes"]["locale"]
        folder = os.path.join(TV_METADATA_DIR, locale)
        if os.path.isdir(folder):
            attributes = {key: open(os.path.join(folder, name)).read().strip()
                          for key, name in (("description", "description.txt"),
                                            ("promotionalText", "promotional_text.txt"))}
            body = {"data": {"type": "appStoreVersionLocalizations", "id": localization["id"], "attributes": attributes}}
            ok(*call("PATCH", f"/v1/appStoreVersionLocalizations/{localization['id']}", body), f"{locale} TV text")
        files = sorted(glob.glob(os.path.join(TV_SCREENSHOT_DIR, locale, "*.png")))
        if files:
            upload_screenshot_set(localization, "APP_APPLE_TV", files)


ASSET_PACKS = ["lmc", "fornax", "abell", "orion", "milkyway"]
ASSET_PACK_DIR = "/Volumes/Sandisk/Builds/CarinaGlide/AssetPacks"


def put_chunk(path, operation):
    """Uploads one part of a file as App Store Connect asked, retrying transient failures."""
    with open(path, "rb") as file:
        file.seek(operation["offset"])
        chunk = file.read(operation["length"])
    for attempt in range(5):
        request = urllib.request.Request(operation["url"], data=chunk, method=operation["method"])
        for header in operation.get("requestHeaders", []):
            request.add_header(header["name"], header["value"])
        try:
            urllib.request.urlopen(request, timeout=300).read()
            return
        except (urllib.error.URLError, TimeoutError) as error:
            if attempt == 4:
                raise
            print(f"    retrying part at {operation['offset']}: {error}")
            time.sleep(5 * (attempt + 1))


def upload_asset_packs(app_id, folder, pack_ids):
    """Creates (or reuses) each asset pack record, adds a new version, and uploads its .aar."""
    existing = {pack["attributes"]["assetPackIdentifier"]: pack["id"]
                for pack in get_all(f"/v1/apps/{app_id}/backgroundAssets")}
    for pack_id in pack_ids:
        path = os.path.join(folder, f"{pack_id}.aar")
        size = os.path.getsize(path)
        print(f"{pack_id}: {size / 1e6:.0f} MB")
        record = existing.get(pack_id)
        if not record:
            body = {"data": {"type": "backgroundAssets", "attributes": {"assetPackIdentifier": pack_id},
                             "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}}
            status, result = call("POST", "/v1/backgroundAssets", body)
            if not ok(status, result, "  asset pack record"):
                continue
            record = result["data"]["id"]
        body = {"data": {"type": "backgroundAssetVersions",
                         "relationships": {"backgroundAsset": {"data": {"type": "backgroundAssets", "id": record}}}}}
        status, result = call("POST", "/v1/backgroundAssetVersions", body)
        if not ok(status, result, "  new version"):
            continue
        version = result["data"]
        print(f"    version {version['attributes'].get('version')}")
        body = {"data": {"type": "backgroundAssetUploadFiles",
                         "attributes": {"assetType": "ASSET", "fileName": f"{pack_id}.aar", "fileSize": size},
                         "relationships": {"backgroundAssetVersion": {"data": {
                             "type": "backgroundAssetVersions", "id": version["id"]}}}}}
        status, result = call("POST", "/v1/backgroundAssetUploadFiles", body)
        if not ok(status, result, "  upload reservation"):
            continue
        upload = result["data"]
        operations = upload["attributes"]["uploadOperations"]
        print(f"    sending {len(operations)} parts")
        start = time.time()
        with ThreadPoolExecutor(max_workers=8) as pool:
            list(pool.map(lambda operation: put_chunk(path, operation), operations))
        print(f"    sent in {time.time() - start:.0f} s")
        body = {"data": {"type": "backgroundAssetUploadFiles", "id": upload["id"], "attributes": {"uploaded": True}}}
        ok(*call("PATCH", f"/v1/backgroundAssetUploadFiles/{upload['id']}", body), "  committed")

    # Report processing; it continues on Apple's side after this script ends.
    for pack_id, record in {pack["attributes"]["assetPackIdentifier"]: pack["id"]
                            for pack in get_all(f"/v1/apps/{app_id}/backgroundAssets")}.items():
        versions = get_all(f"/v1/backgroundAssets/{record}/versions")
        states = [(v["attributes"].get("version"), v["attributes"].get("state")) for v in versions]
        print(f"{pack_id}: {states}")


def main():
    command = sys.argv[1] if len(sys.argv) > 1 else "configure"
    app_id = find_app()
    print(f"Carina Glide app {app_id}")
    if command == "configure":
        set_free_price(app_id)
        set_availability(app_id)
        set_content_rights(app_id)
        set_age_rating(app_id)
        set_up_testflight(app_id)
    elif command == "duo":
        upload_duo_screenshots(app_id)
    elif command == "submit":
        submit(app_id)
    elif command == "submit-tv":
        submit(app_id, "TV_OS", include_packs=False)
    elif command == "tv-listing":
        upload_tv_listing(app_id)
    elif command == "asset-packs":
        folder = sys.argv[2] if len(sys.argv) > 2 and sys.argv[2] else ASSET_PACK_DIR
        upload_asset_packs(app_id, folder, sys.argv[3:] or ASSET_PACKS)
    else:
        raise SystemExit(__doc__)


if __name__ == "__main__":
    main()
