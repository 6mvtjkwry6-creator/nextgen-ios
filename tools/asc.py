"""Uploads the App Store listing text and screenshots for Next Gen 11+ through the App Store Connect API.
Uses the API key Codemagic provides through the App Store Connect integration.
"""
import glob, hashlib, os, sys, time
import jwt, requests
from PIL import Image

APP_ID = "6842960832"
LOCALE = "en-GB"
SUBSCRIPTIONS = ["6842961204", "6842962075", "6842962995"]
API = "https://api.appstoreconnect.apple.com/v1"

LISTING = {
    "description": open(os.path.join(os.path.dirname(__file__), "description.txt")).read().strip(),
    "keywords": "11+,eleven plus,grammar school,GL,CEM,verbal reasoning,non-verbal,mock exam,maths,english,tutor",
    "promotionalText": "15 days free, no card needed. Every lesson, quiz and game, plus 8 full 11+ mock exams a month.",
    "supportUrl": "https://nextgenlearninguk.com/",
    "marketingUrl": "https://nextgenlearninguk.com/",
}
SUBTITLE = "11+ lessons & mock exams"
PRIVACY_URL = "https://nextgenlearninguk.com/privacy-policy"
COPYRIGHT = "2026 Next Generation Learning UK Ltd"

def key():
    import base64, re
    k = os.environ["APP_STORE_CONNECT_PRIVATE_KEY"].strip().strip('"').strip("'")
    for _ in range(3):
        if k.startswith("@env:"):
            k = os.environ.get(k[5:], "").strip()
        elif k.startswith("@file:"):
            k = open(os.path.expanduser(k[6:].strip())).read()
        elif os.path.exists(os.path.expanduser(k)):
            k = open(os.path.expanduser(k)).read()
        else:
            break
    k = k.replace("\\n", "\n")
    if "BEGIN" not in k:
        try:
            d = base64.b64decode(re.sub(r"\s", "", k)).decode()
            if "BEGIN" in d:
                k = d
        except Exception:
            pass
    body = re.sub(r"-----(BEGIN|END)[^-]*-----", "", k)
    body = re.sub(r"[^A-Za-z0-9+/=]", "", body)
    print("key info: len", len(k), "has_begin", "BEGIN" in k, "body_len", len(body))
    lines = "\n".join(body[i:i + 64] for i in range(0, len(body), 64))
    return "-----BEGIN PRIVATE KEY-----\n" + lines + "\n-----END PRIVATE KEY-----\n"

_TOKEN = {}
def headers():
    now = int(time.time())
    if _TOKEN.get("exp", 0) > now + 60:
        return _TOKEN["h"]
    tok = jwt.encode({"iss": os.environ["APP_STORE_CONNECT_ISSUER_ID"], "iat": now, "exp": now + 1100, "aud": "appstoreconnect-v1"},
                     key(), algorithm="ES256", headers={"kid": os.environ["APP_STORE_CONNECT_KEY_IDENTIFIER"], "typ": "JWT"})
    _TOKEN["exp"] = now + 1100
    _TOKEN["h"] = {"Authorization": f"Bearer {tok}", "Content-Type": "application/json"}
    return _TOKEN["h"]

def call(method, path, **kw):
    r = requests.request(method, path if path.startswith("http") else API + path, headers=headers(), timeout=120, **kw)
    if r.status_code >= 400:
        print("ERROR", method, path, r.status_code, r.text[:800])
        r.raise_for_status()
    return r.json() if r.text else {}

def upload_file(create_type, rel_name, rel_type, rel_id, path):
    data = open(path, "rb").read()
    res = call("POST", f"/{create_type}", json={"data": {"type": create_type,
        "attributes": {"fileName": os.path.basename(path), "fileSize": len(data)},
        "relationships": {rel_name: {"data": {"type": rel_type, "id": rel_id}}}}})
    obj = res["data"]
    for op in obj["attributes"]["uploadOperations"]:
        h = {x["name"]: x["value"] for x in op.get("requestHeaders", [])}
        chunk = data[op["offset"]: op["offset"] + op["length"]]
        requests.request(op["method"], op["url"], headers=h, data=chunk, timeout=300).raise_for_status()
    call("PATCH", f"/{create_type}/{obj['id']}", json={"data": {"type": create_type, "id": obj["id"],
        "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
    print("uploaded", path)

def fit(path, size):
    im = Image.open(path).convert("RGB")
    if im.size != size:
        im = im.resize(size, Image.LANCZOS)
    out = path.replace(".png", f"_{size[0]}x{size[1]}.png")
    im.save(out)
    return out

def main():
    shots = os.environ.get("SHOTS_DIR", "screenshots")
    versions = call("GET", f"/apps/{APP_ID}/appStoreVersions?filter[platform]=IOS&limit=5")["data"]
    version = next(v for v in versions if v["attributes"]["appStoreState"] in ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED"))
    vid = version["id"]
    call("PATCH", f"/appStoreVersions/{vid}", json={"data": {"type": "appStoreVersions", "id": vid, "attributes": {"copyright": COPYRIGHT}}})

    locs = call("GET", f"/appStoreVersions/{vid}/appStoreVersionLocalizations")["data"]
    loc = next(l for l in locs if l["attributes"]["locale"] == LOCALE)
    call("PATCH", f"/appStoreVersionLocalizations/{loc['id']}", json={"data": {"type": "appStoreVersionLocalizations", "id": loc["id"], "attributes": LISTING}})
    print("listing text saved")

    info = call("GET", f"/apps/{APP_ID}/appInfos")["data"][0]
    call("PATCH", f"/appInfos/{info['id']}", json={"data": {"type": "appInfos", "id": info["id"],
        "relationships": {"primaryCategory": {"data": {"type": "appCategories", "id": "EDUCATION"}}}}})
    for il in call("GET", f"/appInfos/{info['id']}/appInfoLocalizations")["data"]:
        if il["attributes"]["locale"] == LOCALE:
            call("PATCH", f"/appInfoLocalizations/{il['id']}", json={"data": {"type": "appInfoLocalizations", "id": il["id"],
                "attributes": {"subtitle": SUBTITLE, "privacyPolicyUrl": PRIVACY_URL}}})
    print("app info saved")

    sets = {s["attributes"]["screenshotDisplayType"]: s for s in call("GET", f"/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets")["data"]}
    for display, prefix, size in (("APP_IPHONE_67", "iphone", (1290, 2796)), ("APP_IPAD_PRO_3GEN_129", "ipad", (2048, 2732))):
        files = sorted(f for f in glob.glob(f"{shots}/{prefix}_0*.png") if "x" not in os.path.basename(f).split("_")[-1])
        if not files:
            print("no screenshots for", display); continue
        sset = sets.get(display)
        if sset:
            for old in call("GET", f"/appScreenshotSets/{sset['id']}/appScreenshots")["data"]:
                call("DELETE", f"/appScreenshots/{old['id']}")
        else:
            sset = call("POST", "/appScreenshotSets", json={"data": {"type": "appScreenshotSets", "attributes": {"screenshotDisplayType": display},
                "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": loc["id"]}}}}})["data"]
        for f in files:
            upload_file("appScreenshots", "appScreenshotSet", "appScreenshotSets", sset["id"], fit(f, size))

    review = os.environ.get("REVIEW_SHOT")
    if review and os.path.exists(review):
        r = fit(review, (1290, 2796))
        for sid in SUBSCRIPTIONS:
            try:
                upload_file("subscriptionAppStoreReviewScreenshots", "subscription", "subscriptions", sid, r)
            except Exception as e:
                print("review screenshot for", sid, "failed:", e)
    print("done")

if __name__ == "__main__":
    main()
