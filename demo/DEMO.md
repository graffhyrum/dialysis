# dialysis demo

`demo.sh` builds `dialysis` from the repo root and proves full and commit gates against five fixtures. Every fixture is copied into a temporary directory before `dialysis` runs, so no file inside the repo is mutated. `demo.sh` adds `$HOME/.local/bin` to PATH so `blood-cov` is available alongside `blood`.

## Auto-repair

In both `full` and `commit` modes, `dialysis` runs Stepdown repair on the target files before collecting facts and running the other checks. `plan_file` computes a stable topological order that places each caller before its callees and production declarations before `test` blocks, then moves whole blocks without editing any line inside a block. A change is written and verified with `blood check --all-errors`; if that check fails, the exact original bytes are restored. Calls cycles and any order that cannot be repaired fail closed: the file is left untouched and `stepdown:repair_failed` is reported. Each successful repair prints `dialysis: repaired stepdown in <file>`. Stepdown therefore contributes to the exit code only when repair fails; other checks keep their normal fail behavior.

## Native coverage and CRAP

The `coverage` and `crap` checks consume one native LCOV trace per gate invocation, collected after Stepdown repair via `blood-cov --lcov <cwd>/.blood/dialysis-cov.lcov --json test`. The collector truncates the report before running and fails closed when `blood-cov` exits non-zero or the report is missing or empty, so neither check can read a previous run's trace.

`coverage.blood` parses `SF`, `FN`, `FNDA`, and `DA` records, normalizes `SF` relative to the target directory, and computes coverage from `DA` hits inside each function's line span (its `FN` line through the next `FN` line or the last `DA` line). It joins each production function with `cc` from `blood map --outline --json`, excluding test files, `std`, and generated symbols, and scores `CRAP = cc × (1 − coverage)^2`.

The line coverage floor is **0.80** and the CRAP threshold is **10.0**. The floor is met by the repo's own behavior-focused tests (measured 91.4% line coverage, 604/661 lines). CRAP 10 is stricter than the classic 30 because `dialysis` already caps `max_cc <= 15`; at 30 a function at maximum complexity would never fail. Measured worst CRAP across `dialysis` is **5.0** (`collect_coverage`), with zero findings above 10.

## Fixtures

- `demo/clean` is a valid Blood package with stepdown-ordered functions, six or fewer exports per file, low complexity, and asserting tests covering both `double` and `main`. `full` on a copy exits 0 with zero findings and no repair notice.
- `demo/violating` starts from the earlier clean package and adds an assertless test (`lint`), a caller placed below a callee (auto-repaired), nine exported declarations in one file (`module-size`), and a 17-branch function (`complexity`), while keeping `blood check` green. The first `full` on a copy exits 1, prints a repair notice for `main.blood`, and reports `lint`, `module-size`, and `complexity` with no `:stepdown:` finding; the second `full` prints no repair notice.
- `demo/stepdown-only` has one inverted caller/callee pair and no other violation, with asserting tests covering both functions. The first `full` on a copy exits 0 with a repair notice and zero findings; the second `full` prints no repair notice and leaves the file bytes identical.
- `demo/cycle` has mutual recursion between two functions in an order that cannot satisfy Stepdown. `full` on a copy exits 1 with `:stepdown:repair_failed:` and leaves the file bytes unchanged.
- `demo/crap` has clean `blood check` and `blood lint --json` (`"count":0`), an asserting test for `main`, and an uncalled 12-branch `risky` function. `full` on a copy exits 1 with `:crap:crap: risky has CRAP 12.0`, proving the score fails without any source-level lint or complexity finding. The scenario also checks that the LCOV report lives inside the temporary copy, not the repo fixture.
- Commit mode copies `demo/violating` into a temporary git repo, commits it, changes `main.blood`, and runs `dialysis commit .`. It exits 1 with findings from the changed file's source checks.

Run from the repo root:

```bash
./demo/demo.sh
```

Observed output:

```text
PASS build: built /home/graff/projects/dialysis/dialysis
PASS clean: full clean copy exits 0 with zero findings and no repair notice
PASS violating: full copy auto-repairs stepdown, reports lint/module-size/complexity, second run is idempotent
PASS stepdown-only: full copy exits 0 with repair notice and zero findings, second run leaves file bytes identical
PASS cycle: full copy exits 1 with stepdown:repair_failed and unchanged file bytes
PASS crap: clean blood check/lint, full copy exits 1 with :crap: finding from temp-local LCOV
PASS commit: commit mode on temporary git repo copy exits 1 with source-check findings
DEMO PASSED: all scenarios
```
