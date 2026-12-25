# bench: on-demand benchmark harness

This is a standalone Blood package that measures `dialysis` gate speed and source size. It is on demand only, per [spec D9](../../docs/spec.md). Do not add it to the standard gate.

## Data shapes

`model.blood` defines `StepTiming`, `Stats`, and `Snapshot`. `capture` produces a `Snapshot`, `write_snapshot` encodes it as JSON, and `compare` decodes two snapshots and prints deltas marked BETTER or WORSE.

## Run

From `scripts/bench` with `blood` on `PATH`:

```bash
blood check && blood test && blood lint --json   # require "count": 0
DIALYSIS_ROOT=../.. blood run -- record <label> [reps]   # reps defaults to 3
DIALYSIS_ROOT=../.. blood run -- compare <label-a> <label-b>
```

`blood run scripts/bench/main.blood -- record <label>` also works from the repo root. `DIALYSIS_ROOT` selects the project root (defaults to `.`), and `BLOOD_BIN` selects the `blood` executable (defaults to `blood`). Child processes inherit `PATH`, so no machine-specific paths are required. Snapshots land in `<DIALYSIS_ROOT>/.benchmarks/<label>.json`, which the root `.gitignore` excludes.

`record` times `blood check`, `blood test`, `blood lint --json`, `blood build`, `blood run -- full .`, `./dialysis full .`, and `./demo/demo.sh`. It scans root `.blood` files for line counts, exports, function counts, and cross-module references. It also repeats `./dialysis full .` with millisecond jitter normalized to record determinism.

Verify this package with `blood check && blood test && blood lint --json` from `scripts/bench` before committing changes. Require `"count":0` from `blood lint --json` because advice-only findings exit 0.

## Snapshot schema

`compare` decodes snapshots into `Snapshot` from `model.blood`. Older pretty-printed snapshots that contain `loc_root_blood` instead of `stats` fail with `bench: bad snapshot JSON`. Record fresh labels before comparing across schema changes.

## Layout

- `main.blood`: CLI dispatch, comparison report, snapshot loading.
- `runner.blood`: timed subprocess execution, snapshot capture and writing.
- `scan.blood`: line and structure statistics over root `.blood` files.
- `model.blood`: JSON snapshot types.
- `scan_tests.blood`: tests for identifier matching, declaration parsing, output parsing, and timing normalization.
