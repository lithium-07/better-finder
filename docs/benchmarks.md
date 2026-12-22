# Performance benchmarks

How BetterFinder's speed is measured, and the latest results against the [v0.4 targets](../ROADMAP.md#v04--performance-and-incremental-updates).

## Method

- **Query and pipeline**: `BetterFinder --dump VIEW --bench 10` runs the live Spotlight query and the same `ResultsPipeline` as the window 10 times, and prints the median and p95 for each stage. Use a release build (`swift build -c release`).
- **Launch to first rows**: the app logs `first rows N s after launch (cached: …)` to the system log (subsystem `com.betterfinder.app`, timing only). Read it with `/usr/bin/log show --last 5m --predicate 'subsystem == "com.betterfinder.app"'`. In zsh, a bare `log` is a shell builtin.
- **New file latency**: `--dump activity --scope DIR --watch 40` while a file is created in `DIR`. Time until its row appears.
- **CPU and memory**: `top -pid PID -stats cpu,mem` and `footprint PID` on the running app, measured after it has settled.
- **Correctness**: `make fixtures` checks results and live updates against the real index. The scoped `in:` search was compared with a full scan of the home folder.

## Results — 22 December 2026

Apple M5 Pro, 15 cores, 24 GB, macOS 27.3, warm Spotlight index. Real home folder, not a synthetic fixture: All Activity's 30-day query returns **64,636** items, more than the 50,000-item target fixture.

| Measure | Median | p95 | Target | Met |
| --- | --- | --- | --- | --- |
| Launch to cached rows | 0.085 s (first launch 0.49 s) | — | < 200 ms | ✅ |
| All Activity, query to rows (66,430 items) | 0.63 s | 2.1–2.5 s | < 2 s to first cold results | ⚠️ median yes, p95 no (Spotlight) |
| — Spotlight first results | 0.53 s | 2.0–2.4 s | | |
| — read results | 0.44 s | 0.45 s | | |
| — filter, group, sort | 0.10 s | 0.10 s | | |
| Edited (63,881 items) | 0.66 s | 2.14 s | | |
| Downloaded | 0.62 s | 1.95 s | | |
| Search `report` | 0.09 s | 0.36 s | | |
| Search `in:downloads` | 0.14 s | 0.96 s | | |
| New file visible, via Spotlight only | 1.7 s (1.4–2.4 s, 5 runs) | — | < 3 s | ✅ |
| New download visible, with Downloads access | immediate (folder watcher) | — | < 3 s | ✅ |
| Switch to a cached view | rows from cache before the query runs | — | < 200 ms | ✅ |
| Input feedback | text appears immediately; results after a 220 ms debounce plus filtering (~0.35 s) | — | < 100 ms feedback | ✅ feedback |
| Idle CPU, background | 0.0–0.1% | — | < 1% | ✅ |
| CPU in front while another app rewrites hidden files every 3 s | 0–0.6% (was ~5%) | — | < 1% | ✅ |
| Memory (physical footprint) | 123–135 MB (peak 146–159 MB) | — | < 150 MB | ✅ settled |

The p95 misses come from Spotlight itself: the first query after a pause occasionally takes about 2 s before returning anything, while reading and filtering stay steady. The cache hides this at launch and when switching views. This is accepted as a known limitation for 1.0.

**Memory and CPU work (v1.0 preparation).** Memory was 162 MB settled (220 MB peak) because each of the 64k results was a ~200-byte record plus a URL object and a second path string, held in three copies (the Spotlight reader's dictionary, the model's list and the merged list). Now:
- a result is a compact record (dates and size stored as numbers, the URL built on demand, the parent path a slice of the path): live heap fell from 179 MB to 118 MB with the same results;
- the Spotlight reader keeps one array and shares it with the model (`KeyedList`), and the merge shares it too when Downloads adds nothing new.

In front, CPU was ~5% on this Mac because an app in ~/Library saves a settings file every few seconds; each save made the app re-filter all 66k results to produce identical rows. Live updates now carry what changed, and when every changed file is hidden before and after (`ResultsPipeline.invisibleDelta`), the rows stay and only the hidden counts are adjusted. Filtering itself also got faster (0.13 s → 0.10 s) by checking ~/Downloads membership without building strings.

### Before and after (All Activity, 64k items)

| Stage | Before v0.4 | After |
| --- | --- | --- |
| Filter, group, sort | 1,335 ms | 131 ms |
| Search `in:downloads` | 16.9 s median, 43.9 s p95 (989k items) | 0.14 s (3,461 items, identical results) |
| Foreground CPU while files change | 12–25% | 0.1% |

### Persistent cache decision

The roadmap allowed SQLite "if benchmarks justify persistence". They don't. A versioned JSON file holding the last rows of each Recents view (37 KB here) meets the 200 ms launch target. Live queries replace it within seconds. A database would add migrations and failure modes without making anything faster.
