# dialysis

<div align="center">
  <img src="assets/logo.svg" alt="dialysis — Blood quality gate" width="640">
</div>

<div align="center">

![version](https://img.shields.io/badge/version-0.1.0-e11d48)
![language](https://img.shields.io/badge/written%20in-Blood-7c3aed)
![checks](https://img.shields.io/badge/checks-9-0ea5e9)
![policy](https://img.shields.io/badge/exemptions-0-brightgreen)

</div>

**A Blood-native quality-gate CLI: checks nine rules, auto-repairs Stepdown order, scores native coverage and CRAP, and fails on any finding — zero baselines, zero exemptions.**

<div align="center">
<h3>Quick Install</h3>

```bash
git clone https://github.com/graffhyrum/dialysis.git
cd dialysis
blood build
./dialysis full .
```

</div>

## TL;DR

**The Problem:** `blood check`, `blood lint`, and `blood map` each report useful facts, but Blood has no gate runner that combines them with structural rules (caller-before-callee order, module size, complexity, dependency cycles, naming), scopes them to either a whole project or a commit diff, and fails closed on violations.

**The Solution:** `dialysis` is one CLI written in Blood with one check registry, two modes (`full` and `commit`), safe Stepdown auto-repair before checks, and `file:line:check:rule: message` output. It gates its own source with zero exemptions.

### Why Use dialysis?

| Feature                  | What It Does                                                                                                                                | Concrete Example                                                                          |
| ------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------- |
| **Stepdown auto-repair** | Moves whole declarations so callers sit above callees, then verifies with `blood check --all-errors` and restores original bytes on failure | First run prints `dialysis: repaired stepdown in main.blood`; second run prints no notice |
| **Strict lint verdict**  | Requires `count == 0` in `blood lint --json`, not exit code 0 (advice-only findings exit 0)                                                 | A single advice finding fails the gate                                                    |
| **Full/commit parity**   | Both modes call the same registry; `commit` narrows checks to files changed since `HEAD` plus staged files                                  | `./dialysis commit .` on a modified `.blood` file reports that file's findings            |
| **Deep-module ceilings** | Enforces 6 public declarations and 300 lines per file, `max_cc <= 15`, and average expression depth `<= 4.0`                                | A file with 9 `pub` declarations reports `main.blood:0:module-size:export_ceiling: ...`   |
| **Native coverage + CRAP** | Runs `blood-cov` once per gate, enforces an 80% line floor and `CRAP = cc × (1 − coverage)^2 <= 10`                                   | A 12-branch function with 0 coverage reports `risky has CRAP 12.0`                       |
| **Actionable output**    | Every finding carries file, line, check, rule, and message, plus a summary with elapsed time                                                | `dialysis full: 9 checks, 0 findings, 6074 ms`                                            |
| **Zero exemptions**      | `blood-lint.json` allows nothing; no baselines or per-file disable comments                                                                 | `{"allow":[],"affine":[],"lexicon":true}`                                                 |

## Quick Example

```bash
blood build                       # compile ./dialysis
./dialysis full .                 # gate this project (9 checks)
./dialysis full demo/clean        # gate a clean sample package
./dialysis commit .               # gate files changed in this git repo
./dialysis full demo/violating    # exit 1: repair notice + findings
./dialysis full demo/crap         # exit 1: native CRAP finding
./demo/demo.sh                    # run the 7-scenario proof suite
blood check && blood test         # verify dialysis' own source
```

Findings use a fixed format, followed by one summary line:

```text
<file>:<line>:<check>:<rule>: <message>
dialysis <mode>: 9 checks, <findings> findings, <elapsed_ms> ms
```

`demo/DEMO.md` records the full observed output of `./demo/demo.sh`.

## Design Philosophy

1. **Zero tolerance, no baselines.** `blood-lint.json` is `{"allow": [], "affine": [], "lexicon": true}`, and the lint check compares `count == 0` in `blood lint --json`. Advice-only findings cannot hide behind exit code 0. See [spec D2](docs/spec.md).
2. **One registry, two scopes.** `full` checks the whole project; `commit` checks changed files. Both dispatch the same nine checks, so verdicts agree on shared files. See [spec D3](docs/spec.md).
3. **Repair fails closed.** Stepdown repair only moves whole blocks and only writes when `blood check --all-errors` passes on the result; otherwise it restores the exact original bytes and reports `stepdown:repair_failed`. Call cycles are reported, never reordered. See [demo/DEMO.md](demo/DEMO.md).
4. **Facts over file paths in checks.** Source facts come from a Blood line scanner joined to `blood map --outline --json`, `check`, `lint`, `map --smells`, `map --deps`, and one fresh native LCOV trace from `blood-cov`; checks operate on parsed facts rather than process handles. See [spec D11](docs/spec.md).
5. **Self-hosting keeps the rules honest.** `dialysis` is written in Blood and its contributor gate runs `blood check`, `blood test`, `blood lint --json` with `count == 0`, `blood run -- full .`, and the demo suite. See [AGENTS.md](AGENTS.md) and [spec D12](docs/spec.md).

## How dialysis Compares

| Capability                              | `dialysis`                     | `blood check` + `blood lint` directly | Shell/CI scripts | TypeScript-style gate policy         |
| --------------------------------------- | ------------------------------ | ------------------------------------- | ---------------- | ------------------------------------ |
| Written in Blood                        | Yes                            | Yes (toolchain)                       | No               | No                                   |
| Full + commit-diff modes                | One registry, both modes       | Manual file arguments                 | Custom per repo  | Separate tooling                     |
| Stepdown order + safe auto-repair       | Yes                            | No                                    | Custom scripts   | ESLint-style rules, no Blood support |
| Module-size, complexity, cycles, naming | Nine checks on Blood CLI JSON + LCOV | `map` reports metrics only           | Custom glue      | Different language ecosystem         |
| Strict `count == 0` lint verdict        | Yes                            | Requires manual JSON inspection       | Custom glue      | Configurable severity tiers          |
| Structural metrics from `map --smells`  | Ceilings enforced              | Reported only                         | Custom parsing   | N/A                                  |
| Native coverage and CRAP scores         | `blood-cov` LCOV, 80% floor, CRAP <= 10 | No coverage report flag          | Custom glue      | `crap4ts` from LCOV                   |

The [capability matrix](docs/capability-matrix.md) documents each Blood capability and verified gap behind these choices. The [spec](docs/spec.md) also lists the policy items deliberately deferred to v2 (dependency-direction tables, consumer-owned `needs` checks, `--all-reaching` and sanitizers inside the gate runner, `@budget` enforcement).

## Installation

### 1. Build from source

Requires the `blood` toolchain on `PATH`:

```bash
git clone https://github.com/graffhyrum/dialysis.git
cd dialysis
blood build
./dialysis full .
```

`blood build` produces the `./dialysis` executable in the repo root (gitignored).

### 2. Run without producing a binary

Blood can run the package entrypoint directly:

```bash
cd dialysis
blood run -- full .
blood run -- commit .
```

### 3. Use a local Blood toolchain directory

`demo/demo.sh` falls back to a local toolchain when `blood` is not globally installed:

```bash
export PATH="$HOME/.blood/toolchains/v0.0.22:$PATH"
cd dialysis
blood build && ./dialysis full .
```

> There is no `curl | bash` installer or published package yet; this project is not distributed as a public Blood package.

## Quick Start

1. **Install Blood** so `blood check`, `blood lint`, `blood map`, and `blood build` are on `PATH`, and install [`blood-cov`](https://github.com/jah2488/blood-cov) on `PATH` for native coverage and CRAP checks.
2. **Clone and build:**
   ```bash
   git clone https://github.com/graffhyrum/dialysis.git
   cd dialysis
   blood build
   ```
3. **Run the full gate on yourself:**
   ```bash
   ./dialysis full .
   ```
   Expect `dialysis full: 9 checks, 0 findings, <ms> ms`.
4. **Prove all modes and fixtures:**
   ```bash
   ./demo/demo.sh
   ```
   Expect `DEMO PASSED: all scenarios`.
5. **Gate a Blood project you own** (note: `full` may rewrite `.blood` files to repair Stepdown order; inspect the diff):
   ```bash
   ./dialysis full /path/to/your/project
   ```
6. **Optionally wire commit mode into a git hook:**
   ```bash
   # .git/hooks/pre-commit
   #!/usr/bin/env bash
   exec /absolute/path/to/dialysis/dialysis commit .
   ```

## Command Reference

| Command                 | Behavior                                                                                                                                           | Exit codes                                           |
| ----------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------- |
| `dialysis full [DIR]`   | Runs Stepdown repair, then all nine checks over every `.blood` file in the root of `DIR` (default `.`)                                            | `0` no findings; `1` findings; `2` I/O or tool error |
| `dialysis commit [DIR]` | Runs Stepdown repair, then all nine checks over files from `git diff --name-only HEAD` and `git diff --name-only --cached` in `DIR` (default `.`) | `0` no findings; `1` findings; `2` I/O or tool error |
| `./demo/demo.sh`        | Builds `./dialysis` and runs clean, violating, stepdown-only, cycle, crap, and commit scenarios against temporary copies                          | `0` all pass; `1` failure                            |

Any other first argument prints `usage: dialysis [full|commit] [DIR]` and returns `2`.

### Checks

| Check         | Enforces                                                                                              | Source                                                   |
| ------------- | ----------------------------------------------------------------------------------------------------- | -------------------------------------------------------- |
| `check`       | `blood check --all-errors` succeeds                                                                   | [facts.blood](facts.blood), [checks.blood](checks.blood) |
| `lint`        | `blood lint --json` reports `count == 0`; findings include file and line when parseable               | [facts.blood](facts.blood), [checks.blood](checks.blood) |
| `stepdown`    | Callers appear above callees; non-repairable order reports `stepdown:repair_failed`                   | [repair.blood](repair.blood), [model.blood](model.blood) |
| `module-size` | At most 6 `pub` declarations and 300 lines per file                                                   | [model.blood](model.blood)                               |
| `complexity`  | `max_cc <= 15`, average expression depth `<= 4.0` from `blood map --smells --json`                    | [model.blood](model.blood)                               |
| `cycles`      | No dependency cycles in `blood map --deps --json`                                                     | [checks.blood](checks.blood)                             |
| `names`       | `package.blood` name matches namespace, entry lives in that namespace, no `pub` name stutters `<ns>_` | [model.blood](model.blood)                               |
| `coverage`    | Fresh `blood-cov` LCOV trace with `LH / LF >= 0.80`; fails closed when the trace is absent or empty   | [coverage.blood](coverage.blood), [facts.blood](facts.blood) |
| `crap`        | `CRAP = cc × (1 − coverage)^2 <= 10` for production definitions from `map --outline` + LCOV           | [coverage.blood](coverage.blood), [checks.blood](checks.blood) |

## Configuration

Strict lint policy lives in `blood-lint.json`:

```json
{ "allow": [], "affine": [], "lexicon": true }
```

`allow` and `affine` are empty by policy; `lexicon` enables Blood's naming rules. Package identity lives in `package.blood`:

```text
Package {
    name: "dialysis"
    version: "0.1.0"
    entry: "dialysis.main"
}
```

Structural limits are constants in [model.blood](model.blood) (`MAX_EXPORTS_PER_FILE = 6`, `MAX_LINES_PER_FILE = 300`, `MAX_CC = 15`, `MAX_DEPTH = 4.0`), not user-configurable flags.

## Architecture

```mermaid
flowchart TD
    A["CLI args: mode + DIR"] --> B["Scope: blood_files or changed_files (git diff)"]
    B --> C["Stepdown repair: plan_file -> write -> blood check --all-errors -> restore on failure"]
    C --> D["Fact collection"]
    D --> E["blood CLI JSON: check, lint, map --smells, map --outline, map --deps"]
    D --> F["Fail-closed Blood source scanner + package.blood"]
    D --> J["blood-cov --lcov --json test, fresh trace"]
    E --> G["Facts"]
    F --> G
    J --> G
    G --> H["Pure checks via one registry: check, lint, stepdown, module-size, complexity, cycles, names, coverage, crap"]
    H --> I["Reporter: file:line:check:rule: message + summary"]
```

Consumer-owned ports sit next to the checks that need them; the composition root (`dialysis.main`) wires concrete adapters. Domain checks take parsed facts, never file paths or process handles. See the [architecture sketch](docs/spec.md) and [GLOSSARY.md](GLOSSARY.md) for vocabulary.

## Full Gate for Contributors

Per [AGENTS.md](AGENTS.md), the complete gate after edits is:

```bash
blood check && blood test && blood lint --json   # require "count": 0
blood run -- full .
./demo/demo.sh
```

## Troubleshooting

| Symptom                                           | Cause                                                                | Fix                                                                                                                           |
| ------------------------------------------------- | -------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------- |
| `blood: command not found`                        | Toolchain is not on `PATH`                                           | Add `export PATH="$HOME/.blood/toolchains/v0.0.22:$PATH"` or install Blood globally; `demo/demo.sh` already does the fallback |
| `main.blood:0:check:blood_check: ...`             | Compiler or wiring error in the target project                       | Run `blood check --all-errors` in that directory and fix the reported error first                                             |
| `main.blood:0:stepdown:repair_failed: ...`        | Call cycle or order that cannot be repaired safely                   | Break the cycle or reorder the declarations manually; `dialysis` left the file bytes unchanged                                |
| `:lint:lint_count: ... findings without details`  | JSON count was non-zero but no finding entries were parseable        | Run `blood lint --json` directly to inspect the raw output                                                                    |
| `dialysis commit .` finds nothing on changed code | No `.blood` files in the unstaged or staged git diff                 | Check `git status --short`; run `dialysis full .` to gate the whole project                                                   |
| Unexpected `.blood` diff after running `full`     | Stepdown auto-repair reordered declarations and passed `blood check` | Review the moved blocks; this is the expected behavior before other checks run                                                |

## Limitations

- **Repair writes to disk.** Both `full` and `commit` run Stepdown repair before checks; a successful repair modifies `.blood` files in place. Only failed or unsafe repairs leave bytes untouched.
- **Partial spec rollout.** The nine implemented checks are the first pass of [docs/spec.md](docs/spec.md); dependency-direction tables, consumer-owned `needs` checks, `--all-reaching`/sanitizer execution, `@budget` enforcement, and `bench`/`profile` comparisons are not wired into the runner yet.
- **No exemption or threshold config.** There are no baselines, allowlists, per-file disables, or CLI flags for the structural ceilings; edit `blood-lint.json` or `model.blood` to change policy.
- **Line scanner, not compiler spans.** Source order and call edges come from a fail-closed line scanner joined to `blood map --outline --json`, because Blood does not yet expose declaration spans. A compiler query returning source-ordered declarations is the preferred upstream fix.
- **Full mode is non-recursive.** `full` lists `.blood` files in the root of the target directory; `commit` can include nested paths reported by `git diff`.
- **Requires `blood` and `blood-cov`.** `check`, `lint`, `map`, and `blood-cov` are invoked as subprocesses; there is no packaged installer or standalone binary distribution. `blood-cov` measures native execution only, so VM-only tests, `--fuzz`, and `--replay` are outside its trace.
- **No license file** is present in this repository yet.

## FAQ

**Does `dialysis` enforce `count == 0` or just exit code 0?**
`count == 0` from `blood lint --json`. Blood ignores severity thresholds and advice-only findings exit 0, so exit code alone is not strict enough.

**Why does the first run sometimes print a repair notice and the second does not?**
Stepdown repair orders declarations once. The second run finds nothing to move, which is verified in `demo/DEMO.md` for both `demo/violating` and `demo/stepdown-only`.

**Can `dialysis` break my code while reordering declarations?**
Repair moves whole blocks without editing lines inside them, verifies the result with `blood check --all-errors`, and restores the exact original bytes if that check fails or if a call cycle prevents a safe order.

**What is the difference between `full` and `commit` modes?**
`full` scans every `.blood` file in the target directory; `commit` scans only files from the unstaged and staged git diff. Both call the same nine-check registry.

**Does `commit` mode run `blood check` on just the changed files?**
No. `blood check --all-errors` and `blood map` run at the project level; the `commit` scope narrows the file-based source checks (Stepdown, module size), as specified in [spec D3](docs/spec.md).

**Can I ignore a single finding?**
No. There are no baselines, allowlists, or inline disables by design.

## About Contributions

Issues and pull requests are welcome. Please run the full gate and `./demo/demo.sh` before submitting a change; see [docs/spec.md](docs/spec.md) for decisions that shape the project.

## License

No `LICENSE` file is present in this repository yet.
