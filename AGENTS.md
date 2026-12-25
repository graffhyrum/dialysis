This is a Blood package (`package.blood` + `.blood` files).
Run `blood guide` for syntax/laws, `blood guide std` for typed stdlib signatures, and `blood guide list` for all topics.
Run `blood check` and `blood test` after edits (both auto-sync disk).

Full gate (run all of it after edits; `blood lint --json` must report `"count":0`):
`blood check && blood test && blood lint --json` (with `count == 0`), then `blood run -- full .` and `./demo/demo.sh`.

Stepdown auto-repairs caller-before-callee order in both `full` and `commit` modes before the other checks run. Repair moves whole blocks, verifies the result with `blood check`, and reports `stepdown:repair_failed` without modifying the file on cycles or failed verification.

`blood run -- full .` requires `blood-cov` on PATH for the `coverage` and `crap` checks. They run `blood-cov --lcov <cwd>/.blood/dialysis-cov.lcov --json test` once per gate invocation and fail closed when the trace is absent, empty, or the collector fails.
