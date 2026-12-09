# OSM writeback (OAuth 2.0)

Запись проверенных тегов зданий в OpenStreetMap Editing API 0.6.
Скрипт: `scripts/osm_writeback.py`. Подготовка osmChange:
`scripts/osm_update_heights.py`.

**Library rule:** project store `docs/osm-primary-source-rule.md` —
primary = рунет кадастр/паспорта; local JSON = cache; secondary =
OSM / Yandex / Google / other public cartography; cadastral wins on conflict.
Canonical building tags only: `docs/osm_building_tags.md` (Map Features /
Simple 3D — invent none).

Токены и client secret **никогда** не коммитить и не печатать в лог.

---

## Register OAuth application (owner, one-time)

We cannot register the app from the agent without your OSM login. Do this in a
browser:

1. Log in at https://www.openstreetmap.org/login
2. Open https://www.openstreetmap.org/oauth2/applications/new
3. **Name:** `zelenaya-roshcha-3d` (GitHub repo name; not the village display name)
4. **Redirect URI — paste exactly (one line):**

   ```
   http://127.0.0.1:8765/oauth/callback
   ```

   **Do not** use `urn:ietf:wg:oauth:2.0:oob` — the OSM register form rejects it
   with «должен содержать схему» (URL field only accepts `http`/`https` schemes).
   **Do not** use `http://localhost/…` — only `http://127.0.0.1/…` is allowed
   without HTTPS (OSM wiki / website rules).

5. **Confidential application:** optional (PKCE works without a secret)
6. **Scopes — check ONLY these two** (uncheck all others):
   - **`write_api`** — modify the map
   - **`read_prefs`** — read user preferences
7. Register and copy **client id** (and **client secret** if shown)

As soon as `OSM_OAUTH_CLIENT_ID` is in `.env` / env, run
`python3 scripts/osm_writeback.py --print-auth-url` — the authorize URL is
printed immediately for Vadim to open.

Store locally (gitignored), either:

```bash
export OSM_OAUTH_CLIENT_ID='…'
export OSM_OAUTH_CLIENT_SECRET='…'   # only if confidential
# Exact value required:
export OSM_OAUTH_REDIRECT_URI='http://127.0.0.1:8765/oauth/callback'
```

or `.osm_oauth_app.json` in the repo root:

```json
{
  "client_id": "…",
  "client_secret": "…",
  "redirect_uri": "http://127.0.0.1:8765/oauth/callback"
}
```

---

## Exact browser authorize steps

```bash
python3 scripts/osm_writeback.py --print-auth-url
```

Then:

1. Open the printed authorize URL while logged into the editing OSM account.
2. Confirm scopes `write_api` and `read_prefs` only.
3. Click **Authorize**.
4. Browser redirects to `http://127.0.0.1:8765/oauth/callback?code=…`
   (page may fail to load — that is OK). Copy the `code` query parameter.
5. Exchange (writes `.osm_token` **and** `.env` `OSM_OAUTH_TOKEN=…`; does **not** print the token):

```bash
python3 scripts/osm_writeback.py --exchange-code 'PASTE_CODE'
```

6. Set GitHub Actions secret (owner machine with secret write access — this
   agent’s `gh` gets HTTP 403):

```bash
gh secret set OSM_OAUTH_TOKEN < .osm_token
```

   Never paste the token into chat or commit `.env` / `.osm_token`.

7. Push only after the token file exists:

```bash
python3 scripts/osm_writeback.py --push --osmchange data/area_updates.osmChange
```

If `.osm_token` is **missing**, `--push` is refused (exit 2). A plain run
always dry-runs first and prints the authorize steps when no token is present.

---

## Endpoints

| | Production |
|---|---|
| Authorize | `https://www.openstreetmap.org/oauth2/authorize` |
| Token | `https://www.openstreetmap.org/oauth2/token` |
| API | `https://api.openstreetmap.org/api/0.6` |

Dev/sandbox uses `https://master.apis.dev.openstreetmap.org` (separate account +
app registration). Override API with `OSM_API_URL` if needed.

Changeset flow: `PUT /changeset/create` → refresh way versions →
`POST /changeset/{id}/upload` → `PUT /changeset/{id}/close`.

---

## Gitignored secrets

| Path | Contents |
|---|---|
| `.osm_token` | OAuth access token |
| `.osm_oauth_app.json` | client_id / client_secret / redirect_uri |
| `.osm_pkce_verifier` | short-lived PKCE verifier |

---

## Keys this project does **not** invent

| Need | Status |
|------|--------|
| OSM OAuth client id/secret + `.osm_token` | Owner-provided; required for live writeback |
| `YANDEX_MAPS_API_KEY` | Geocoder / reverse (secondary). See `docs/yandex_maps_connector.md` |
| `YANDEX_STATIC_API_KEY` | Static map images (secondary) |
| Yandex panorama + satellite tiles | **No** API key; `Referer: https://yandex.ru/maps/` |
| Overpass / OSM read | **No** key |
| Google Maps API | **Not configured** — visual secondary only |

---

## Canonical tags on writeback

Only keys in `CANONICAL_OSM_TAGS` / `docs/osm_building_tags.md` are uploaded.
Non-canonical project fields (`cadastre`, entrance counts, `facade_ref`) stay
in GeoJSON and are never invented as OSM keys.

## Attribution

© OpenStreetMap contributors, ODbL 1.0. Passports: mkdbase / ГИС ЖКХ / Реформа ЖКХ.
Panoramas/sat: © Яндекс. Changeset `source` tag cites Runet cadastral primary +
secondary cartography cache.
