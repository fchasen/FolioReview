# Benchmarks

macOS-only harness for `FolioView` rendering performance and snapshots. Run commands from the repository root.

## Build

```sh
swift build -c release -Xswiftc -enable-testing --package-path Benchmarks
BIN=$(swift build -c release -Xswiftc -enable-testing --package-path Benchmarks --show-bin-path)
```

## FolioBench

```sh
$BIN/FolioBench                      # scroll benchmark: first frame, avg/p95/max frame time, frames over 16.7 ms
$BIN/FolioBench --mode unified       # scroll benchmark in unified mode
$BIN/FolioBench --artifact           # time FolioRenderArtifactBuilder.full per file
$BIN/FolioBench --runs               # time computeRuns, then tree-sitter parse / query compile / highlights
```

- `--mode split|unified` — diff layout (default `split`).
- `--file <path>` — source text for each synthetic hunk (default `Sources/FolioReview/FolioView.swift`).
- `--path <name>` — path used for language detection (default: file name of `--file`).
- `--every <n>` — change every n-th line (default `20`).
- `--files <n>` — number of `FolioView`s / hunks (default `8`).
- `--selection 0|1` — bind a line selection (default `1`).
- `--hover` — move the pointer to the middle of the benchmark window before the window is shown, so hover tracking runs under a stationary pointer while content scrolls. SwiftUI picks up hover only when the pointer is already inside the window as it appears. Moving the mouse during the run changes the result, and the pointer stays there after the run.

## FolioSnapshot

```sh
$BIN/FolioSnapshot --mode split /tmp/split.png
$BIN/FolioSnapshot --mode unified --file Sources/FolioModel/UnifiedDiffParser.swift --every 7 /tmp/unified.png
```

- `<output.png>` — PNG written after the artifact loads.
- `--mode split|unified` — diff layout (default `split`).
- `--file <path>` — source text for the hunk (default: synthetic 420-line hunk with six changed lines).
- `--path <name>` — path used for language detection (default: file name of `--file`, or `test.js`).
- `--every <n>` — change every n-th line of `--file` (default `20`).
- `--width <pt>`, `--height <pt>` — viewport size (default `900` x `1400`).

## Profiling

```sh
xctrace record --template 'Time Profiler' --output /tmp/scroll.trace --launch -- $BIN/FolioBench --mode split
xctrace export --input /tmp/scroll.trace --xpath '/trace-toc/run[@number="1"]/data/table[@schema="time-profile"]' > /tmp/tp.xml
python3 -I Benchmarks/Scripts/agg.py /tmp/tp.xml 2 'Folio'
python3 -I Benchmarks/Scripts/callees.py /tmp/tp.xml 2 'FolioView.body' 3
```

- `agg.py <xml> <min-seconds> [regex]` — main-thread inclusive percentages (filtered by regex) and top 30 self percentages for samples after `min-seconds`.
- `callees.py <xml> <min-seconds> <frame-substring> [depth]` — share of main-thread samples under the first matching frame, broken down by callee chains up to `depth` frames.
