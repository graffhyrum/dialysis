# bench: on-demand benchmark harness

This is a standalone Blood package that measures `dialysis` gate speed and source size. It is on demand only, per [spec D9](../../docs/spec.md). Do not add it to the standard gate.

## Data shapes

`model.blood` defines `StepTiming`, `Stats`, and `Snapshot`. `capture` produces a `Snapshot`, `write_snapshot` encodes it as JSON, and `compare` decodes two snapshots and prints deltas marked BETTER or WORSE.

## Run from this directory

```bash
export PATH="$HOME/.blood/bin:$PATH"
blood check && blood test && blood lint --json   # require "count": 0
blood run -- record <label> [reps]               # reps defaults to 3
blood run -- compare <label-a> <label-b>
```

`record` times `blood check`, `blood test`, `blood lint --json`, `blood build`, `blood run -- full .`, `./dialysis full .`, and `./demo/demo.sh`. It scans root `.blood` files for line counts, exports, function counts, and cross-module references. It also repeats `./dialysis full .` with millisecond jitter normalized to record determinism. Snapshots land in `/home/graff/projects/dialysis/.benchmarks/<label>.json`, which the root `.gitignore` excludes.

Verify this package with the full check, test, and lint command before committing changes. Require `"count":0` from `blood lint --json` because advice-only findings exit 0.

## Machine-specific paths

`main.blood` and `runner.blood` hardcode the project root `/home/graff/projects/dialysis` and the Blood binary `/home/graff/.blood/bin/blood`. `runner.blood` also pins `/home/graff/.blood/toolchains/v0.0.22` in the child process PATH. Update all three places when moving to another machine or toolchain.

## Snapshot schema

`compare` decodes snapshots into `Snapshot` from `model.blood`. Older pretty-printed snapshots that contain `loc_root_blood` instead of `stats` fail with `bench: bad snapshot JSON`. Record fresh labels before comparing across schema changes.

## Layout

- `main.blood`: CLI dispatch, comparison report, snapshot loading.
- `runner.blood`: timed subprocess execution, snapshot capture and writing.
- `scan.blood`: line and structure statistics over root `.blood` files.
- `model.blood`: JSON snapshot types.
- `scan_tests.blood`: tests for identifier matching, declaration parsing, output parsing, and timing normalization.
