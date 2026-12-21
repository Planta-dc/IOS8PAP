# Recovered files

Files that existed earlier in this repository and were deleted, restored byte for
byte from git history. Nothing here is compiled or bundled: `attic/` is outside
`TraceLock_FILES` and outside `Resources/`, so the app and its package are
unchanged. Move a file back to its original path (and re-add it to the build, if it
is code) to use it again.

| File | Original path | Deleted in | Size | Blob | Integrity |
|---|---|---|---|---|---|
| `city.jpg` | `Resources/Images/city.jpg` | `70b91dd` | 302494 B | `d8dcf63f8e` | identical |
| `coast.jpg` | `Resources/Images/coast.jpg` | `70b91dd` | 285584 B | `9f9496cd21` | identical |
| `lake.jpg` | `Resources/Images/lake.jpg` | `70b91dd` | 260782 B | `06e83a052e` | identical |
| `demo.jpg` | `Resources/Images/demo.jpg` | `2577025` | 126909 B | `39bb916b2d` | identical |
| `ZoomingScrollView.h` | `ZoomingScrollView.h` | `70b91dd` | 690 B | `af89f2df01` | identical |
| `ZoomingScrollView.m` | `ZoomingScrollView.m` | `70b91dd` | 4787 B | `37afa210b0` | identical |

## Provenance

- **`city.jpg`, `coast.jpg`, `lake.jpg`** — the three sample photos that shipped with
  the original pinch-to-zoom starter. Removed in `70b91dd` when the project became
  TraceLock, which does not ship photography.
- **`ZoomingScrollView.h` / `.m`** — the starter's zooming scroll view. Removed in
  `70b91dd`; TraceLock uses gesture recognizers on a plain `UIImageView` instead.
- **`demo.jpg`** — the illustration the app showed on first launch. Removed in
  `2577025`, together with the `bundledDemoImage` code path that loaded it.

## The rest of the old repository

The complete earlier states are still in history and need nothing restored:

```sh
git log --oneline                       # every commit
git show c95f251 --stat                 # the original starter, as uploaded
git show c2f745c --stat                 # the pinch-to-zoom viewer
git checkout c95f251 -- .               # replace the working tree with the starter
```
