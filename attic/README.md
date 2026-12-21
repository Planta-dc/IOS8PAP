# Recovered files

Earlier states of this repository, restored from git history. Nothing here is
compiled or bundled: `attic/` sits outside `TraceLock_FILES` and outside
`Resources/`, so the app and its package are unchanged.

| File | Original path | Deleted in | Size | Blob | Integrity |
|---|---|---|---|---|---|
| `ZoomingScrollView.h` | `ZoomingScrollView.h` | `70b91dd` | 690 B | `af89f2df01` | identical |
| `ZoomingScrollView.m` | `ZoomingScrollView.m` | `70b91dd` | 4 787 B | `37afa210b0` | identical |

- **`ZoomingScrollView.h` / `.m`** — the zooming scroll view from the starter's
  pinch-to-zoom stage. Removed in `70b91dd` when TraceLock replaced it with gesture
  recognizers on a plain `UIImageView`.

## The sample photos are deliberately not kept

`city.jpg` (302 494 B), `coast.jpg` (285 584 B) and `lake.jpg` (260 782 B) were added
to this repository while turning the starter into a pinch-to-zoom viewer; they were
never part of the original upload and no code here reads them. `demo.jpg`
(126 909 B) was the illustration the app briefly showed on first launch, removed in
`2577025` with the code that loaded it. Four unused megabytes of sample imagery have
no place in a package that ships no photography.

They remain in git history, so nothing is lost. To bring one back:

```sh
git show c2f745c:Resources/Images/coast.jpg > coast.jpg          # starter photos
git show 2577025^:Resources/Images/demo.jpg > demo.jpg           # the illustration
```

Their blob hashes, so a restore can be checked: `city.jpg` `d8dcf63f8e`,
`coast.jpg` `9f9496cd21`, `lake.jpg` `06e83a052e`, `demo.jpg` `39bb916b2d`.

## The rest of the old repository

Every earlier state is in history and needs nothing restored:

```sh
git log --oneline                # every commit
git show c95f251 --stat          # the original starter, as uploaded
git show c2f745c --stat          # the pinch-to-zoom viewer
git checkout c95f251 -- .        # replace the working tree with the starter
```
