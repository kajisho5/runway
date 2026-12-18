"""App Store の「ヘッダー」と「検索結果」の画像を API で入れる（iOS 27 からの creative assets）。
<CREATIVE_DIR>/<言語>/header.png（3840×1646）・search.png（3840×2560）を、提出の準備中のバージョンの各言語に置く。
いま置いてある分は入れ替える。何回動かしても大丈夫。動画は入れない（入れるなら appAssetLibraryVideos で同じ流れ）。

環境変数：ASC_KEY_ID・ASC_ISSUER_ID・ASC_KEY_P8_BASE64（Secrets）、ASC_BUNDLE_ID、CREATIVE_DIR（省くと store/creative）。
出典：https://developer.apple.com/documentation/appstoreconnectapi/app-asset-library
実物：kajisho5/shizuka-camera の scripts/asc-creative.py（2026-12-18 に日本語・英語の 4 枚を入れた）。"""

import json, os, time, base64, urllib.error, urllib.parse, urllib.request
import jwt   # pip install pyjwt cryptography

API = "https://api.appstoreconnect.apple.com"
BUNDLE = os.environ["ASC_BUNDLE_ID"].strip()   # 例：com.example.MyApp


def key_pem():
    raw = os.environ["ASC_KEY_P8_BASE64"].strip()
    return raw if "BEGIN PRIVATE KEY" in raw else base64.b64decode(raw).decode()


def token():
    now = int(time.time())
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"].strip(), "iat": now - 30, "exp": now + 600, "aud": "appstoreconnect-v1"},
                      key_pem(), algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"].strip(), "typ": "JWT"})


def call(method, path, body=None, params=None):
    url = (path if path.startswith("http") else API + path) + ("?" + urllib.parse.urlencode(params) if params else "")
    req = urllib.request.Request(url, method=method, data=json.dumps(body).encode() if body else None,
                                 headers={"Authorization": "Bearer " + token(), "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            raw = r.read().decode()
            return r.status, (json.loads(raw) if raw else {})
    except urllib.error.HTTPError as e:
        raw = e.read().decode()
        try:
            errs = json.loads(raw).get("errors", [])
            msg = " / ".join(f"{x.get('code')}: {x.get('detail') or x.get('title')}" for x in errs)
        except Exception:
            msg = raw[:300]
        return e.code, {"error": msg}


def app_id():
    return call("GET", "/v1/apps", params={"filter[bundleId]": BUNDLE})[1]["data"][0]["id"]

import sys
from pathlib import Path

ROOT = Path(os.environ.get("CREATIVE_DIR", "store/creative"))   # <言語>/header.png・search.png を置いたフォルダ
KINDS = {"header.png": "PRODUCT_PAGE_HEADER_ASSET", "search.png": "APP_STORE_SEARCH_RESULTS_ASSET"}


def must(res, what):
    status, body = res
    if status >= 300:
        sys.exit(f"できなかった：{what}（{status} {body.get('error')}）")
    return body


def groups_for(ref, ptype, spec):
    """この置き場所（ptype）で、この画像の仕様（spec）を受け付ける枠の名前を返す。"""
    entry = next((e for e in ref.get("placementTypes", []) if ptype in [v for v in e.values() if isinstance(v, str)]), None)
    if not entry:
        sys.exit(f"Apple の一覧に {ptype} がない（このアプリではまだ使えない）")
    out = []
    for m in entry.get("specMappings", []):
        names = [v for v in m.values() if isinstance(v, str)]
        specs = next((v for v in m.values() if isinstance(v, list)), [])
        if spec in specs and names:
            out.append(names[0])
    if not out:
        sys.exit(f"{ptype}：この画像の仕様を受け付ける枠がない\n{json.dumps(entry, ensure_ascii=False)[:1500]}")
    return out


def upload(lib, f, lang):
    data = f.read_bytes()
    img = must(call("POST", "/v1/appAssetLibraryImages", {"data": {"type": "appAssetLibraryImages",
               "attributes": {"fileName": f"{lang}-{f.name}", "fileSize": len(data), "category": "CREATIVE_ASSETS", "referenceName": f"creative {f.stem} {lang}"},
               "relationships": {"assetLibrary": {"data": {"type": "appAssetLibraries", "id": lib}}}}}), f"{lang} {f.name} の場所を取る")["data"]
    for op in img["attributes"]["uploadOperations"]:
        req = urllib.request.Request(op["url"], method=op["method"], data=data[op["offset"]:op["offset"] + op["length"]],
                                     headers={h["name"]: h["value"] for h in op["requestHeaders"]})
        with urllib.request.urlopen(req, timeout=180):
            pass
    must(call("PATCH", f"/v1/appAssetLibraryImages/{img['id']}", {"data": {"type": "appAssetLibraryImages", "id": img["id"], "attributes": {"uploaded": True}}}), f"{lang} {f.name} を確定する")
    for _ in range(40):
        a = must(call("GET", f"/v1/appAssetLibraryImages/{img['id']}"), "画像の状態を読む")["data"]["attributes"]
        if a["state"] == "PREPARE_FOR_SUBMISSION":
            return img["id"], a["specId"]
        if a["state"] == "FAILED":
            sys.exit(f"{lang} {f.name}：Apple の処理で失敗（{a.get('stateDetails')}）")
        time.sleep(6)
    sys.exit(f"{lang} {f.name}：4 分待っても処理が終わらない（状態 {a['state']}）")


def main():
    versions = must(call("GET", f"/v1/apps/{app_id()}/appStoreVersions", params={"filter[platform]": "IOS", "limit": 5}), "バージョンを読む")["data"]
    ver = next((v for v in versions if v["attributes"]["appStoreState"] == "PREPARE_FOR_SUBMISSION"), None)
    if not ver:
        sys.exit("提出の準備中のバージョンがない")
    lib = must(call("GET", f"/v1/apps/{app_id()}/assetLibrary"), "アセットライブラリを読む")["data"]["id"]
    # 前の実行が途中で止まって、上げかけのまま残った画像を片づける
    for o in must(call("GET", f"/v1/appAssetLibraries/{lib}/images", params={"filter[state]": "AWAITING_UPLOAD", "limit": 50}), "上げかけの画像を読む")["data"]:
        if (o["attributes"].get("referenceName") or "").startswith("creative "):
            must(call("DELETE", f"/v1/appAssetLibraryImages/{o['id']}"), "上げかけの画像を消す")
            print(f"上げかけの {o['attributes']['referenceName']} を消した")
    ref = must(call("GET", "/v1/appAssetLibraryRefData", params={"fields[appAssetLibraryRefData]": "placementTypes", "filter[placementTypes]": ",".join(KINDS.values())}),
               "Apple の一覧を読む")["data"]
    ref = (ref[0] if isinstance(ref, list) else ref)["attributes"]
    locs = must(call("GET", f"/v1/appStoreVersions/{ver['id']}/appStoreVersionLocalizations"), "言語を読む")["data"]
    for loc in locs:
        lang = loc["attributes"]["locale"]
        for name, ptype in KINDS.items():
            f = ROOT / lang / name
            if not f.is_file():
                print(f"{lang}：{name} がないので飛ばした")
                continue
            # 先にいまの分を外す（画像の名前は重ねられないので、上げる前に消す）
            old = must(call("GET", f"/v1/appStoreVersionLocalizations/{loc['id']}/placements", params={"filter[placementType]": ptype}), "いまの置き場所を読む")
            for o in old["data"]:
                must(call("DELETE", f"/v1/appAssetLibraryPlacements/{o['id']}"), "いまの置き場所を外す")
            for o in must(call("GET", f"/v1/appAssetLibraries/{lib}/images", params={"filter[referenceName]": f"creative {f.stem} {lang}", "limit": 50}), "前の画像を読む")["data"]:
                must(call("DELETE", f"/v1/appAssetLibraryImages/{o['id']}"), "前の画像を消す")
                print(f"{lang}：前の {name} を消した")
            image, spec = upload(lib, f, lang)
            group = groups_for(ref, ptype, spec)
            p = must(call("POST", "/v1/appAssetLibraryPlacements", {"data": {"type": "appAssetLibraryPlacements",
                     "attributes": {"placementType": ptype, "placementGroup": group[0]},
                     "relationships": {"image": {"data": {"type": "appAssetLibraryImages", "id": image}},
                                       "appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": loc["id"]}}}}}), f"{lang} {name} を置く")["data"]
            print(f"{lang}：{name} を入れた（{ptype}・枠 {group[0]}・状態 {p['attributes']['state']}）")


main()
