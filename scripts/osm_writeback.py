#!/usr/bin/env python3
"""OSM writeback: verified building tags → Editing API 0.6 (OAuth 2.0).

Library rule (project store): docs/osm-primary-source-rule.md
  Primary = Runet cadastral/passport sites (mkdbase / ГИС ЖКХ / …)
  Local JSON/pano/step0 = cache
  Secondary = OSM / Yandex / Google / other public cartography
Repo companion: docs/osm_writeback.md

Поток
-----
1. Dry-run: разобрать osmChange / GeoJSON-план (по умолчанию).
2. Если нет `.osm_token` — напечатать ТОЧНЫЕ browser-шаги + authorize URL;
   live push не выполнять.
3. `--exchange-code CODE` — обменять code на access_token, сохранить в
   `.osm_token` (0600). Токен НИКОГДА не печатать.
4. `--push` — только если токен уже есть: changeset create → upload → close.
   Перед upload обновить version с API и проставить changeset id.

OAuth endpoints (production)
----------------------------
  Authorize: https://www.openstreetmap.org/oauth2/authorize
  Token:     https://www.openstreetmap.org/oauth2/token
  Scopes:    write_api read_prefs
  Redirect:  urn:ietf:wg:oauth:2.0:oob  (as registered on OSM app)

Client id/secret: env OSM_OAUTH_CLIENT_ID / OSM_OAUTH_CLIENT_SECRET
  или gitignored `.osm_oauth_app.json` — регистрирует владелец аккаунта OSM.
  Этот скрипт НЕ регистрирует приложение сам и НЕ выдумывает client_id.

Примеры
-------
  python3 scripts/osm_writeback.py --osmchange data/area_updates.osmChange
  python3 scripts/osm_writeback.py --print-auth-url
  python3 scripts/osm_writeback.py --exchange-code 'CODE_FROM_BROWSER'
  python3 scripts/osm_writeback.py --push --osmchange data/area_updates.osmChange
"""
from __future__ import annotations

import argparse
import base64
import hashlib
import json
import os
import secrets
import sys
import xml.etree.ElementTree as ET
from pathlib import Path
from typing import Any
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode
from urllib.request import Request, urlopen

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_OSMCHANGE = ROOT / "data" / "area_updates.osmChange"
DEFAULT_GEOJSON = ROOT / "data" / "buildings.geojson"
TOKEN_PATH = ROOT / ".osm_token"
APP_PATH = ROOT / ".osm_oauth_app.json"
DEFAULT_API = "https://api.openstreetmap.org/api/0.6"
OAUTH_AUTHORIZE = "https://www.openstreetmap.org/oauth2/authorize"
OAUTH_TOKEN = "https://www.openstreetmap.org/oauth2/token"
# Vadim registered this redirect successfully on the OSM app:
DEFAULT_REDIRECT = "urn:ietf:wg:oauth:2.0:oob"
SCOPES = "write_api read_prefs"
OAUTH_APP_NAME = "zelenaya-roshcha-3d"  # GitHub repo name; not the village display name
GENERATOR = "zelenaya-roshcha-osm-writeback/0.2"
SOURCE_TAG = (
    "Runet cadastral/passport (mkdbase/GIS ZKH) + secondary cartography cache"
)

# Canonical OSM keys only (Map Features / Simple 3D / Key:*). Invent none.
# See docs/osm_building_tags.md.
CANONICAL_OSM_TAGS = frozenset(
    {
        "building",
        "building:use",
        "building:levels",
        "building:levels:underground",
        "building:min_level",
        "building:flats",
        "building:material",
        "building:colour",
        "height",
        "min_height",
        "roof:shape",
        "roof:material",
        "roof:colour",
        "roof:levels",
        "roof:height",
        "roof:orientation",
        "roof:direction",
        "roof:angle",
        "addr:housenumber",
        "addr:housename",
        "addr:place",
        "addr:street",
        "addr:city",
        "addr:suburb",
        "addr:postcode",
        "addr:country",
        "addr:full",
        "addr:unit",
        "addr:floor",
        "name",
        "start_date",
        "architect",
        "ref",
        "image",
        "wikimedia_commons",
        "source",
        "note",
    }
)

# Friendly GeoJSON property → canonical OSM key
GEOJSON_TO_OSM = {
    "building": "building",
    "building_use": "building:use",
    "levels": "building:levels",
    "levels_underground": "building:levels:underground",
    "building_min_level": "building:min_level",
    "flats": "building:flats",
    "wall_material": "building:material",
    "building_colour": "building:colour",
    "height_m": "height",
    "min_height_m": "min_height",
    "roof_type": "roof:shape",
    "roof_material": "roof:material",
    "roof_colour": "roof:colour",
    "roof_levels": "roof:levels",
    "roof_height_m": "roof:height",
    "roof_orientation": "roof:orientation",
    "roof_direction": "roof:direction",
    "roof_angle": "roof:angle",
    "name": "name",
    "start_date": "start_date",
    "architect": "architect",
    "ref": "ref",
    "image": "image",
    "wikimedia_commons": "wikimedia_commons",
    "note": "note",
}

ADDR_TO_OSM = {
    "housenumber": "addr:housenumber",
    "housename": "addr:housename",
    "place": "addr:place",
    "street": "addr:street",
    "city": "addr:city",
    "suburb": "addr:suburb",
    "postcode": "addr:postcode",
    "country": "addr:country",
    "full": "addr:full",
    "unit": "addr:unit",
    "floor": "addr:floor",
}


# --- secrets / token helpers (never print secret values) -------------------

def load_dotenv(path: Path | None = None) -> None:
    """Load gitignored .env into os.environ (does not override existing)."""
    env_path = path or (ROOT / ".env")
    if not env_path.is_file():
        return
    try:
        for line in env_path.read_text(encoding="utf-8").splitlines():
            line = line.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            key, _, val = line.partition("=")
            key = key.strip()
            val = val.strip().strip("'").strip('"')
            if key and key not in os.environ:
                os.environ[key] = val
    except OSError:
        pass


def _read_json_file(path: Path) -> dict[str, Any]:
    if not path.is_file():
        return {}
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return {}
    return data if isinstance(data, dict) else {}


def load_oauth_app() -> dict[str, str]:
    """client_id / client_secret / redirect_uri from env, .env, or .osm_oauth_app.json."""
    load_dotenv()
    file_cfg = _read_json_file(APP_PATH)
    client_id = (
        os.environ.get("OSM_OAUTH_CLIENT_ID")
        or file_cfg.get("client_id")
        or ""
    ).strip()
    client_secret = (
        os.environ.get("OSM_OAUTH_CLIENT_SECRET")
        or file_cfg.get("client_secret")
        or ""
    ).strip()
    redirect_uri = (
        os.environ.get("OSM_OAUTH_REDIRECT_URI")
        or file_cfg.get("redirect_uri")
        or DEFAULT_REDIRECT
    ).strip()
    # Prefer the registered app redirect (oob). Allow loopback http://127.0.0.1/…
    # only if explicitly set to match an alternate registered URI.
    allowed = redirect_uri == DEFAULT_REDIRECT or redirect_uri.startswith(
        "http://127.0.0.1/"
    ) or redirect_uri == "http://127.0.0.1/"
    if not allowed:
        print(
            f"WARNING: redirect_uri should be {DEFAULT_REDIRECT!r} "
            "(as registered on the OSM app). Using project default.",
            file=sys.stderr,
        )
        redirect_uri = DEFAULT_REDIRECT
    return {
        "client_id": client_id,
        "client_secret": client_secret,
        "redirect_uri": redirect_uri,
    }


def token_present() -> bool:
    for name in ("OSM_OAUTH_TOKEN", "OSM_OAUTH_ACCESS_TOKEN"):
        if os.environ.get(name, "").strip():
            return True
    if TOKEN_PATH.is_file():
        raw = TOKEN_PATH.read_text(encoding="utf-8").strip()
        return bool(raw)
    return False


def load_access_token() -> str | None:
    for name in ("OSM_OAUTH_TOKEN", "OSM_OAUTH_ACCESS_TOKEN"):
        env = os.environ.get(name, "").strip()
        if env:
            return env
    if TOKEN_PATH.is_file():
        raw = TOKEN_PATH.read_text(encoding="utf-8").strip()
        return raw or None
    return None


def save_access_token(token: str) -> None:
    """Write token to .osm_token and .env OSM_OAUTH_TOKEN. Never log the value."""
    value = token.strip()
    TOKEN_PATH.write_text(value + "\n", encoding="utf-8")
    try:
        os.chmod(TOKEN_PATH, 0o600)
    except OSError:
        pass
    # Merge into gitignored .env as OSM_OAUTH_TOKEN=… (never print)
    env_path = ROOT / ".env"
    lines: list[str] = []
    if env_path.is_file():
        lines = env_path.read_text(encoding="utf-8").splitlines()
    out: list[str] = []
    seen = False
    for line in lines:
        if line.strip().startswith("OSM_OAUTH_TOKEN="):
            out.append("OSM_OAUTH_TOKEN=" + value)
            seen = True
        else:
            out.append(line)
    if not seen:
        out.append("OSM_OAUTH_TOKEN=" + value)
    env_path.write_text("\n".join(out) + "\n", encoding="utf-8")
    try:
        os.chmod(env_path, 0o600)
    except OSError:
        pass


def auth_status() -> dict[str, Any]:
    app = load_oauth_app()
    has_file = TOKEN_PATH.is_file() and bool(
        TOKEN_PATH.read_text(encoding="utf-8").strip()
    ) if TOKEN_PATH.is_file() else False
    # Accept both env names used across main stub and OAuth writeback.
    has_env = bool(
        os.environ.get("OSM_OAUTH_TOKEN", "").strip()
        or os.environ.get("OSM_OAUTH_ACCESS_TOKEN", "").strip()
    )
    mode = "oauth2_bearer" if (has_file or has_env) else None
    return {
        "mode": mode,
        "token_file_present": has_file,
        "token_env_present": has_env,
        "client_id_present": bool(app["client_id"]),
        "client_secret_present": bool(app["client_secret"]),
        "redirect_uri": app["redirect_uri"],
        "scopes": SCOPES,
        "api_url": os.environ.get("OSM_API_URL", DEFAULT_API),
        "ready_for_push": mode == "oauth2_bearer",
        "oauth_authorize": OAUTH_AUTHORIZE,
        "oauth_token": OAUTH_TOKEN,
    }


# --- OAuth authorize / exchange --------------------------------------------

def _pkce_pair() -> tuple[str, str]:
    verifier = secrets.token_urlsafe(64)
    challenge = base64.urlsafe_b64encode(
        hashlib.sha256(verifier.encode("ascii")).digest()
    ).rstrip(b"=").decode("ascii")
    return verifier, challenge


def build_authorize_url(
    app: dict[str, str],
    *,
    use_pkce: bool = True,
) -> tuple[str, str | None]:
    if not app["client_id"]:
        raise SystemExit(
            "No OSM_OAUTH_CLIENT_ID / .osm_oauth_app.json client_id. "
            "Register an app first (see docs/osm_writeback.md)."
        )
    params: dict[str, str] = {
        "response_type": "code",
        "client_id": app["client_id"],
        "redirect_uri": app["redirect_uri"],
        "scope": SCOPES,
    }
    verifier: str | None = None
    if use_pkce:
        verifier, challenge = _pkce_pair()
        params["code_challenge"] = challenge
        params["code_challenge_method"] = "S256"
        # stash verifier next to token file for exchange (not a secret token)
        (ROOT / ".osm_pkce_verifier").write_text(verifier, encoding="utf-8")
        try:
            os.chmod(ROOT / ".osm_pkce_verifier", 0o600)
        except OSError:
            pass
    return f"{OAUTH_AUTHORIZE}?{urlencode(params)}", verifier


def print_browser_steps(authorize_url: str, app: dict[str, str]) -> None:
    print("\n=== OSM OAuth 2.0 — exact browser steps ===")
    print("1. Open (logged into the OSM account that will edit):")
    print(f"   {authorize_url}")
    print("2. Confirm scopes: write_api, read_prefs.")
    print("3. Click Authorize.")
    print(
        "4. OSM shows an authorization code on the page (oob flow). "
        "Copy that code (not a token)."
    )
    print("5. Exchange (token is written to .osm_token, never printed):")
    print("   python3 scripts/osm_writeback.py --exchange-code 'PASTE_CODE'")
    print("6. Then push:")
    print(
        "   python3 scripts/osm_writeback.py --push "
        "--osmchange data/area_updates.osmChange"
    )
    print("=== end browser steps ===\n")


def print_register_steps() -> None:
    print("\n=== Register OAuth app (one-time, owner) ===")
    print("1. Log in: https://www.openstreetmap.org/login")
    print("2. Open: https://www.openstreetmap.org/oauth2/applications/new")
    print(f"3. Name: {OAUTH_APP_NAME}  (GitHub repo name)")
    print(f"4. Redirect URI — paste EXACTLY (one line):")
    print(f"     {DEFAULT_REDIRECT}")
    print("5. Confidential application: optional (CLI can use PKCE without secret).")
    print("6. Scopes: check ONLY these two — uncheck everything else:")
    print("     • write_api   (modify the map)")
    print("     • read_prefs  (read user preferences)")
    print("7. Register → put client id (and secret if shown) into gitignored .env:")
    print("     OSM_OAUTH_CLIENT_ID=…")
    print("     OSM_OAUTH_CLIENT_SECRET=…   # if confidential")
    print("   or .osm_oauth_app.json:")
    print('     {"client_id":"…","client_secret":"…",')
    print('      "redirect_uri":"' + DEFAULT_REDIRECT + '"}')
    print("8. Tell the agent client_id is ready — authorize URL is printed immediately:")
    print("     python3 scripts/osm_writeback.py --print-auth-url")
    print("=== end register steps ===\n")


def exchange_code(code: str) -> int:
    app = load_oauth_app()
    if not app["client_id"]:
        print_register_steps()
        return 2
    body: dict[str, str] = {
        "grant_type": "authorization_code",
        "code": code.strip(),
        "redirect_uri": app["redirect_uri"],
        "client_id": app["client_id"],
    }
    if app["client_secret"]:
        body["client_secret"] = app["client_secret"]
    verifier_path = ROOT / ".osm_pkce_verifier"
    if verifier_path.is_file():
        body["code_verifier"] = verifier_path.read_text(encoding="utf-8").strip()
    data = urlencode(body).encode("utf-8")
    req = Request(
        OAUTH_TOKEN,
        data=data,
        method="POST",
        headers={"Content-Type": "application/x-www-form-urlencoded"},
    )
    try:
        with urlopen(req, timeout=60) as resp:
            raw = resp.read()
            status = resp.getcode()
    except HTTPError as e:
        err = e.read()[:400].decode("utf-8", errors="replace") if e.fp else ""
        print(f"token exchange failed: HTTP {e.code}", file=sys.stderr)
        print(err, file=sys.stderr)
        return 1
    except URLError as e:
        print(f"token exchange network error: {e}", file=sys.stderr)
        return 1
    if status != 200:
        print(f"token exchange failed: HTTP {status}", file=sys.stderr)
        return 1
    try:
        payload = json.loads(raw.decode("utf-8"))
    except json.JSONDecodeError:
        print("token exchange: invalid JSON response", file=sys.stderr)
        return 1
    token = payload.get("access_token")
    if not token or not isinstance(token, str):
        print("token exchange: access_token missing in response", file=sys.stderr)
        return 1
    save_access_token(token)
    if verifier_path.is_file():
        try:
            verifier_path.unlink()
        except OSError:
            pass
    print(
        f"Access token stored in {TOKEN_PATH.name} and .env OSM_OAUTH_TOKEN "
        "(present=yes; value not printed)."
    )
    print("Scopes granted (from response if any):", payload.get("scope") or SCOPES)
    print(
        "GitHub Actions secret (run on a machine with repo secret write access; "
        "never paste the token into chat):"
    )
    print("  gh secret set OSM_OAUTH_TOKEN < .osm_token")
    return 0


# --- osmChange / GeoJSON planning ------------------------------------------

def changeset_create_xml(comment: str) -> bytes:
    osm = ET.Element("osm")
    cs = ET.SubElement(osm, "changeset")
    for k, v in (
        ("created_by", GENERATOR),
        ("comment", comment),
        ("source", SOURCE_TAG),
    ):
        t = ET.SubElement(cs, "tag")
        t.set("k", k)
        t.set("v", v)
    return ET.tostring(osm, encoding="utf-8", xml_declaration=True)


def count_osmchange(path: Path) -> dict[str, int]:
    tree = ET.parse(path)
    root = tree.getroot()
    counts = {"modify": 0, "create": 0, "delete": 0, "ways": 0, "nodes": 0}
    for action in ("modify", "create", "delete"):
        for block in root.findall(action):
            counts[action] += 1
            counts["ways"] += len(block.findall("way"))
            counts["nodes"] += len(block.findall("node"))
    return counts


def filter_canonical_tags(tags: dict[str, Any]) -> dict[str, str]:
    """Keep only wiki-canonical keys; drop invented keys silently."""
    out: dict[str, str] = {}
    for k, v in tags.items():
        if k not in CANONICAL_OSM_TAGS:
            continue
        if v is None or v == "":
            continue
        out[k] = str(v)
    return out


def plan_from_geojson(path: Path) -> list[dict[str, Any]]:
    data = json.loads(path.read_text(encoding="utf-8"))
    plans: list[dict[str, Any]] = []
    for feat in data.get("features") or []:
        props = feat.get("properties") or {}
        bid = props.get("building_id") or feat.get("id")
        if bid is None:
            continue
        tags: dict[str, str] = {}
        for prop, osm_key in GEOJSON_TO_OSM.items():
            val = props.get(prop)
            if val is None or val == "":
                continue
            if props.get(f"gap_{prop}") or props.get(
                f"gap_{osm_key.replace(':', '_')}"
            ):
                continue
            tags[osm_key] = str(val)
        addr = props.get("addr") or {}
        if isinstance(addr, dict) and not props.get("gap_addr"):
            for field, osm_key in ADDR_TO_OSM.items():
                val = addr.get(field)
                if val is None or val == "":
                    continue
                tags[osm_key] = str(val)
        # Passthrough exact osm_tags (allowlist filtered)
        raw_osm = props.get("osm_tags") or {}
        if isinstance(raw_osm, dict):
            tags.update(filter_canonical_tags(raw_osm))
        tags = filter_canonical_tags(tags)
        if not tags:
            continue
        plans.append(
            {
                "building_id": str(bid),
                "tags": tags,
                "source": props.get("source"),
                "sources": props.get("sources") or [],
                "gaps": props.get("gaps") or [],
            }
        )
    return plans


# --- HTTP / push -----------------------------------------------------------

def api_request(
    method: str,
    url: str,
    headers: dict[str, str],
    body: bytes | None = None,
    timeout: float = 60.0,
) -> tuple[int, bytes]:
    req = Request(url, data=body, method=method)
    for k, v in headers.items():
        req.add_header(k, v)
    if body is not None and "Content-Type" not in headers:
        req.add_header("Content-Type", "text/xml")
    try:
        with urlopen(req, timeout=timeout) as resp:
            return resp.getcode(), resp.read()
    except HTTPError as e:
        return e.code, e.read() if e.fp else b""
    except URLError as e:
        raise SystemExit(f"network error talking to OSM API: {e}") from e


def bearer_headers(token: str) -> dict[str, str]:
    return {"Authorization": f"Bearer {token}"}


def refresh_versions_and_changeset(
    osmchange_path: Path,
    changeset_id: str,
    api_base: str,
    headers: dict[str, str],
) -> bytes:
    """Re-GET each way version; set changeset=; strip user metadata for upload."""
    tree = ET.parse(osmchange_path)
    root = tree.getroot()
    for action in root:
        for el in list(action):
            if el.tag not in ("way", "node", "relation"):
                continue
            eid = el.get("id")
            if not eid:
                continue
            code, raw = api_request(
                "GET", f"{api_base}/{el.tag}/{eid}", headers
            )
            if code != 200:
                raise SystemExit(
                    f"failed to GET {el.tag}/{eid}: HTTP {code} "
                    f"{raw[:200]!r}"
                )
            live = ET.fromstring(raw)
            live_el = live.find(el.tag)
            if live_el is None:
                raise SystemExit(f"no {el.tag} in API response for {eid}")
            el.set("version", live_el.get("version", el.get("version", "1")))
            el.set("changeset", changeset_id)
            for attr in ("user", "uid", "timestamp"):
                if attr in el.attrib:
                    del el.attrib[attr]
    return ET.tostring(root, encoding="utf-8", xml_declaration=True)


def push_osmchange(osmchange_path: Path, comment: str, status: dict[str, Any]) -> int:
    token = load_access_token()
    if not token:
        return 2
    base = status["api_url"].rstrip("/")
    headers = bearer_headers(token)
    code, raw = api_request(
        "PUT", f"{base}/changeset/create", headers, changeset_create_xml(comment)
    )
    if code != 200:
        print(f"changeset/create failed: HTTP {code}", file=sys.stderr)
        print(raw[:500].decode("utf-8", errors="replace"), file=sys.stderr)
        return 1
    changeset_id = raw.decode("utf-8").strip()
    print(f"opened changeset {changeset_id}")
    try:
        payload = refresh_versions_and_changeset(
            osmchange_path, changeset_id, base, headers
        )
    except SystemExit as e:
        print(str(e), file=sys.stderr)
        api_request("PUT", f"{base}/changeset/{changeset_id}/close", headers, b"")
        return 1
    code, raw = api_request(
        "POST", f"{base}/changeset/{changeset_id}/upload", headers, payload
    )
    if code != 200:
        print(f"changeset upload HTTP {code}", file=sys.stderr)
        print(raw[:800].decode("utf-8", errors="replace"), file=sys.stderr)
        api_request("PUT", f"{base}/changeset/{changeset_id}/close", headers, b"")
        return 1
    code_close, _ = api_request(
        "PUT", f"{base}/changeset/{changeset_id}/close", headers, b""
    )
    print(f"closed changeset {changeset_id} (HTTP {code_close})")
    print(
        "Next: refresh data/area.osm via Overpass; re-run GeoJSON sync; "
        "keep unresolved gap flags; tag sources[] from Runet primary / "
        "cartography secondary."
    )
    return 0 if code_close == 200 else 1


# --- CLI -------------------------------------------------------------------

def _check_fillable_gaps(gj: Path, plans: list[dict[str, Any]]) -> int:
    """CI gate from main: gap_* must not contradict filled properties."""
    bad: list[str] = []
    if not gj.is_file():
        print(f"GeoJSON not found for fillable-gap check: {gj}", file=sys.stderr)
        return 1
    data = json.loads(gj.read_text(encoding="utf-8"))
    for feat in data.get("features") or []:
        props = feat.get("properties") or {}
        wid = props.get("building_id")
        for gap_name, prop_name in (
            ("height", "height_m"),
            ("levels", "levels"),
            ("roof_material", "roof_material"),
            ("wall_material", "wall_material"),
        ):
            if props.get(f"gap_{gap_name}") and props.get(prop_name) not in (
                None,
                "",
            ):
                bad.append(
                    f"way {wid}: gap_{gap_name}=true but {prop_name}="
                    f"{props.get(prop_name)!r}"
                )
        if props.get("gap_addr") and (props.get("addr") or {}).get("housenumber"):
            bad.append(f"way {wid}: gap_addr=true but addr present")
    filled = [
        f
        for f in data.get("features") or []
        if any(
            (f.get("properties") or {}).get(k) not in (None, "")
            for k in ("height_m", "levels", "roof_type", "wall_material")
        )
    ]
    if filled and not plans:
        bad.append(
            "fillable attributes present in GeoJSON but writeback plan is empty"
        )
    if bad:
        print("FAIL fillable gaps / writeback plan:", file=sys.stderr)
        for row in bad:
            print(f" - {row}", file=sys.stderr)
        return 1
    print("fillable-gap check: OK")
    return 0


def run_dry_plan(args: argparse.Namespace) -> tuple[Path | None, int]:
    """Print plan; return (osmchange_path_or_None, error_code)."""
    status = auth_status()
    print("OSM auth status (presence only, no secrets):")
    print(json.dumps(status, ensure_ascii=False, indent=2))

    osmchange = args.osmchange
    if osmchange is None and DEFAULT_OSMCHANGE.is_file():
        osmchange = DEFAULT_OSMCHANGE

    plans: list[dict[str, Any]] = []
    gj = args.from_geojson
    if gj is None and DEFAULT_GEOJSON.is_file():
        gj = DEFAULT_GEOJSON
    # Both: OAuth dry-run GeoJSON plan + main CI draft/gap triggers.
    want_geojson = args.from_geojson is not None or (
        args.from_geojson is None
        and (
            osmchange is None
            or getattr(args, "fail_on_fillable_gaps", False)
            or getattr(args, "write_changeset_draft", None) is not None
        )
        and gj is not None
        and gj.is_file()
    )
    if want_geojson:
        if gj is not None and gj.is_file():
            plans = plan_from_geojson(gj)
            print(f"\nGeoJSON plan: {len(plans)} way(s) from {gj}")
            for row in plans[:20]:
                print(
                    f"  way {row['building_id']}: {row['tags']} "
                    f"source={row['source']} sources={row['sources']} "
                    f"gaps={row['gaps']}"
                )
            if len(plans) > 20:
                print(f"  … +{len(plans) - 20} more")
        elif args.from_geojson is not None:
            print(f"GeoJSON not found: {args.from_geojson}", file=sys.stderr)

    if getattr(args, "write_changeset_draft", None) is not None:
        draft = {
            "generator": GENERATOR,
            "mode": "dry-run-draft",
            "auth": status,
            "comment": args.comment,
            "ways": plans,
        }
        args.write_changeset_draft.parent.mkdir(parents=True, exist_ok=True)
        args.write_changeset_draft.write_text(
            json.dumps(draft, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
        )
        print(f"wrote changeset draft: {args.write_changeset_draft}")

    if osmchange is not None:
        if not osmchange.is_file():
            print(f"osmChange not found: {osmchange}", file=sys.stderr)
            return None, 1
        counts = count_osmchange(osmchange)
        print(f"\nosmChange: {osmchange}")
        print(json.dumps(counts, ensure_ascii=False))
        print("changeset create XML preview:")
        print(changeset_create_xml(args.comment).decode("utf-8"))
    else:
        print(
            "\nNo osmChange path; generate one with "
            "scripts/osm_update_heights.py first "
            "или используйте --from-geojson / --write-changeset-draft.",
            file=sys.stderr,
        )

    if getattr(args, "fail_on_fillable_gaps", False):
        check_gj = args.from_geojson or gj or DEFAULT_GEOJSON
        code = _check_fillable_gaps(check_gj, plans)
        if code:
            return osmchange, code

    return osmchange, 0


def main(argv: list[str] | None = None) -> int:
    load_dotenv()
    p = argparse.ArgumentParser(
        description=(
            "OSM OAuth2 writeback. Dry-run by default; push only with "
            "existing .osm_token. Never prints tokens. "
            "Also supports main CI: --fail-on-fillable-gaps / "
            "--write-changeset-draft."
        )
    )
    p.add_argument("--osmchange", type=Path, default=None)
    p.add_argument("--from-geojson", type=Path, default=None)
    p.add_argument(
        "--comment",
        default=(
            "Zelenaya Roshcha: building levels/height/materials from "
            "Runet cadastral passports + secondary maps/panoramas"
        ),
    )
    p.add_argument(
        "--dry-run",
        action="store_true",
        default=True,
        help="только план (по умолчанию; совместимость с CI/main)",
    )
    p.add_argument(
        "--print-auth-url",
        action="store_true",
        help="print register/authorize browser steps and URL, then exit",
    )
    p.add_argument(
        "--exchange-code",
        metavar="CODE",
        help="exchange authorization code; save token to .osm_token",
    )
    p.add_argument(
        "--push",
        action="store_true",
        help="upload osmChange (requires existing .osm_token)",
    )
    p.add_argument(
        "--no-pkce",
        action="store_true",
        help="omit PKCE on authorize URL (confidential client + secret)",
    )
    p.add_argument(
        "--fail-on-fillable-gaps",
        action="store_true",
        help=(
            "CI: exit 1 если в GeoJSON ещё есть критичные gap_*, "
            "которые уже закрыты в properties (план writeback неполный) "
            "или если writable plan пуст при наличии заполненных полей"
        ),
    )
    p.add_argument(
        "--write-changeset-draft",
        type=Path,
        default=None,
        help="записать черновик osmChange-плана (JSON) без upload",
    )
    args = p.parse_args(argv)

    if args.exchange_code:
        return exchange_code(args.exchange_code)

    if args.print_auth_url:
        app = load_oauth_app()
        if not app["client_id"]:
            print_register_steps()
            return 2
        url, _ = build_authorize_url(app, use_pkce=not args.no_pkce)
        print_browser_steps(url, app)
        return 0

    osmchange, err = run_dry_plan(args)
    if err:
        return err

    if not args.push:
        if not token_present():
            app = load_oauth_app()
            print(
                "No .osm_token — live push skipped after dry-run. "
                "Complete OAuth first."
            )
            if not app["client_id"]:
                print_register_steps()
            else:
                url, _ = build_authorize_url(app, use_pkce=not args.no_pkce)
                print_browser_steps(url, app)
            return 0
        print(
            "\nDry-run complete. Token present — re-run with --push to upload."
        )
        return 0

    # --push
    status = auth_status()
    if not status["ready_for_push"]:
        print(
            "Refusing --push: no access token in .osm_token or "
            "OSM_OAUTH_ACCESS_TOKEN. Dry-run + auth URL follow.",
            file=sys.stderr,
        )
        app = load_oauth_app()
        if not app["client_id"]:
            print_register_steps()
        else:
            url, _ = build_authorize_url(app, use_pkce=not args.no_pkce)
            print_browser_steps(url, app)
        return 2
    if osmchange is None or not osmchange.is_file():
        print("--push requires an existing --osmchange file", file=sys.stderr)
        return 1
    counts = count_osmchange(osmchange)
    print(
        f"\nPushing {counts['ways']} way(s) to {status['api_url']} "
        f"(token present; value not printed)."
    )
    return push_osmchange(osmchange, args.comment, status)


if __name__ == "__main__":
    sys.exit(main())
