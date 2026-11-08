# Large catalogue performance architecture

## Current data-source constraints

F-Droid's public repository index is a signed catalogue document, not a paginated REST endpoint. Its v2 format also supports signed entry metadata and diff files. Orion's current public data source exposes `apps.json` and release/mirror JSON documents rather than cursor-based pages. The client therefore cannot request `page=2` from either upstream source without changing the upstream services.

## Implemented client architecture

1. **Ingestion stays off the UI isolate.** F-Droid index decoding/model construction and Orion JSON sanitisation/release attachment run through `compute` in the existing data-source layer.
2. **Search and filtering run off the UI isolate.** F-Droid category counts and text matching, and Orion ranking/filtering/sorting, are computed by top-level worker functions. The worker returns indices or filtered model results; widgets do not perform full-catalogue scans while handling keystrokes.
3. **Progressive list rendering.** The F-Droid and Orion catalogue screens initially expose 40 rows, then add 30 rows as the user approaches the end. `ListView.builder`/`ListView.separated` still create row widgets lazily. A filter change resets the visible window.
4. **Stale-result protection.** Each asynchronous filter request has a generation number/key. Results from an older query are ignored if a newer query has already started.
5. **Existing offline-first caches remain intact.** The current on-disk catalogue cache and stale-while-revalidate behavior are preserved.

## Important limitation

This is **client-side pagination**, not upstream network pagination. F-Droid's current `index-v2.json` and Orion's `apps.json` are still downloaded and parsed as whole catalogue documents, then cached locally. Pagination reduces the number of active row widgets and worker-isolate filtering reduces UI-thread work; it does not by itself reduce the initial catalogue download size or the complete catalogue's in-memory model footprint.

## Recommended next backend/data-layer phase

- F-Droid: consume `entry.json`, verify the signed index metadata, apply supported v2 diffs to a local catalogue snapshot, and fall back to a full signed index when the diff chain is unavailable or invalid. Do not trust unsigned catalogue changes.
- Local storage: persist normalized app rows and searchable fields in a local indexed database (for example SQLite/Drift), with indexes on package id, category, update timestamp, and normalized name. Expose repository methods such as `getPage(limit, cursor, category, query)` and `getByPackageId`.
- Orion: ask the catalogue publisher to provide versioned shards or category-specific files plus a manifest. Until that exists, download `apps.json` as one document, parse it off-isolate, and transactionally replace the local snapshot.
- UI: use keyset/cursor pagination rather than offset pagination for mutable catalogues, and keep detail metadata lazy-loaded from the existing details/mirror path.
- Measurement: profile a release build on a lower-memory Android device. Record frame build/raster times, memory, time-to-first-catalogue-page, and search latency before and after each phase.

This separation avoids pretending that a UI list page is a server-side data page and keeps upstream format changes out of presentation widgets.
