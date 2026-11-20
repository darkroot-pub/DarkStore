# Catalogue architecture (Orion + F-Droid) - v21

## What was wrong
| Symptom | Cause |
|---|---|
| Stutter while the sources load | Parsing and Home recompute ran at full speed on every core, right after start-up, and Home rebuilt 3 times (boot, Orion, F-Droid). |
| App killed on 4 GB phones | `json.decode` of the whole F-Droid index (40-60 MB) = ~250 MB of Dart objects at once. |
| Visible "Loading catalogues" box, jumping layout | Banner + shimmer skeleton animating for the whole download. |
| Wasted work | Both sources re-read from disk after every refresh, even the unchanged one. |

## The model (borrowed from how a browser works)
A browser stays smooth on huge pages because it follows a few rules. Each one is now in the app:

| Browser idea | In DarkStore |
|---|---|
| Separate processes: UI never parses | UI isolate only draws. A catalogue worker isolate owns the data; ingest runs in short-lived isolates. |
| Streaming parser (HTML is drawn while it downloads) | `fdroid_stream.dart`: one app record at a time, constant memory. |
| Stale-while-revalidate cache | Disk cache is shown at once; refresh happens later, silently, and swaps in. |
| Idle-time scheduling (`requestIdleCallback`) | `IngestGate.calm()` waits for smooth frames before heavy work. |
| Time-slicing / yielding | `IngestPacer` works ~22 ms, rests ~9 ms. |
| Virtualised layout and paint | Home shelves and Orion sections are lazy slivers; shelves page their apps from the worker (25 at a time). |
| Dirty-checking (only changed nodes re-render) | `HomeFeed.signature`: no signature change, no rebuild. Only the changed source is re-read. |
| Batched DOM updates | `_bump` merges version notifications within 600 ms. |
| Progressive rendering, no blocking spinner | No loading box; content fades in with `Reveal`; skeleton only after 600 ms on first run. |
| Bounded memory per tab | Off source = no files, no memory, no worker work. |

## Pipeline
```
start -> first frame + 450 ms
      -> worker reads disk caches (changed source only)     -> Home fills (instant on 2nd start)
      -> calm gate -> Orion ensureCache (isolates)          -> worker re-reads Orion only
      -> calm gate -> F-Droid download -> streamed, paced parse -> worker re-reads F-Droid only
      -> updates merged (600 ms) -> Home recomputes ONE slice -> fingerprint same? skip : fade in
```

## Coding conventions used (so the next change stays fast)
- **Layers, one direction:** `data/` (files, network, parsing) -> `core/catalog/` (pipeline, worker, scheduling) -> providers -> widgets. Widgets never parse or sort big lists.
- **Primitives across isolates:** send maps, lists and small value classes; never UI objects.
- **No work in `build()`:** big lists are computed in the worker and arrive as small previews.
- **Watch the smallest thing:** `ref.watch(p.select(...))`; read big data with `ref.read`.
- **Lazy by default:** `SliverList` + builder; never `SliverToBoxAdapter` for something long.
- **Stable keys:** `ValueKey('shelf-id')`, never index keys.
- **Every long job has a generation id** and stops when it is stale.
- **Animation:** only opacity/translate/scale (`FadeTransition`, `SlideTransition`), 300-420 ms `easeOutCubic`, once per item (`Reveal`), disabled when "reduce animations" is on.

## Tuning knobs
- `IngestPacer(workMs: 22, restMs: 9)` - raise `restMs` for even gentler CPU use.
- `IngestGate.calm(quiet: 700 ms, max: 6 s)`, `slowMs = 24`.
- `streamIndexPackages(chunkSize: 256 KB)`.
- `_bump` delay 600 ms in `catalog_providers.dart`.
- `DeferredShelfSkeleton(delay: 600 ms)`.

## Not done (ideas for later)
- SQLite store with indexed queries (the worker keeps lists in memory: ~10 MB for 7,000 apps, fine today).
- Conditional download (ETag) and F-Droid `entry.json` diffs, so a daily refresh downloads only changes.
