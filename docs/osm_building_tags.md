# Canonical OSM building tags to fill (Зелёная Роща)

**Only** keys documented on OSM Wiki Map Features / Simple 3D Buildings /
`Key:*` pages. **Invent none.** Fill every *applicable* canonical tag when
Runet passports, panos, satellite, or OSM already have the data. Cadastral
wins on conflict. Local JSON = cache.

References:
- https://wiki.openstreetmap.org/wiki/Map_features#Building
- https://wiki.openstreetmap.org/wiki/Simple_3D_Buildings
- https://wiki.openstreetmap.org/wiki/Key:building
- https://wiki.openstreetmap.org/wiki/Key:addr:*
- https://wiki.openstreetmap.org/wiki/Key:roof:shape
- https://wiki.openstreetmap.org/wiki/Key:start_date
- https://wiki.openstreetmap.org/wiki/Key:architect

Library: store `docs/osm-primary-source-rule.md`.  
Writeback: `scripts/osm_writeback.py`.  
GeoJSON: store `docs/geojson-building-sync.md`.

## Canonical-only checklist (spoken)

### Building / Simple 3D
1. `building`
2. `building:use`
3. `building:levels`
4. `building:levels:underground`
5. `building:min_level`
6. `building:flats`
7. `building:material`
8. `building:colour`
9. `height`
10. `min_height`
11. `roof:shape`
12. `roof:material`
13. `roof:colour`
14. `roof:levels`
15. `roof:height`
16. `roof:orientation`
17. `roof:direction`
18. `roof:angle`

### Address (`addr:*`)
19. `addr:housenumber`
20. `addr:housename`
21. `addr:place`
22. `addr:street`
23. `addr:city`
24. `addr:suburb`
25. `addr:postcode`
26. `addr:country`
27. `addr:full`
28. `addr:unit`
29. `addr:floor`

### Annotations / identity (documented keys)
30. `name`
31. `start_date`
32. `architect`
33. `ref`
34. `image`
35. `wikimedia_commons`
36. `source`
37. `note`

## Explicitly **not** written to OSM (non-canonical / project-only)

Keep in GeoJSON if useful, **do not** invent OSM keys:

- Passport `cadastre` → GeoJSON `cadastre` only (no `ref:RU:cadastre`)
- Passport `entrances` count → GeoJSON `entrances` only (`entrance=*` is for **nodes**, not a building outline count)
- `facade_ref`, `panorama_ref` → project assets, not OSM tags unless a real `image=` / `wikimedia_commons=` URL exists
- Bare `material` / `colour` on buildings → use `building:material` / `building:colour` instead

## Source → canonical tags

| Source | Canonical tags it may fill |
|---|---|
| Runet / mkdbase / ГИС ЖКХ | `building:levels`, `building:levels:underground`, `building:flats`, `building:material`, `addr:*`, `start_date` |
| Yandex panos | `building:levels`, `height`, `building:colour`, `building:material`, `roof:*`, `addr:housenumber` |
| Satellite | `roof:colour`, `roof:shape` hints; footprint check |
| Existing OSM | any already-present canonical tag; footprint |

## GeoJSON / writeback

- Friendly properties + `properties.osm_tags` using **exact** canonical keys above.
- Writeback uploads only keys from this list (plus passthrough `osm_tags` filtered to the allowlist).
- `source` / `sources[]` required. Gaps only after sources that could provide the tag were queried.
