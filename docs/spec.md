# dialysis: first-pass decision-locked spec

Destination: a decision-locked spec for `dialysis`, a Blood-native quality-gate CLI written in Blood. Implementation starts after this spec is accepted. The hello-world package on `main` is the bootstrap and the first negative fixture.

Evidence base: [capability matrix](capability-matrix.md), [source-analysis research](https://github.com/graffhyrum/dialysis/blob/research/source-analysis/research/source-analysis.md), [strict-lint-baseline research](https://github.com/graffhyrum/dialysis/blob/research/strict-lint-baseline/research/strict-lint-baseline.md), xo rules R3, R8, R9, and the recorded TypeScript gate policy.

## Decisions

### D1: Deliverable shape
Build `dialysis` as a standalone CLI written in Blood, gated by its own checks. The endpoint of this map is this spec; the CLI is built in the next effort.

Why: `blood` has no gate runner (research #1, #2) and Blood tooling should be written in Blood. R8 rules out asking the user to choose implementation details.

### D2: Strictness and exemptions
Zero tolerance. No baselines. `blood-lint.json` is `{"allow": [], "affine": [], "lexicon": true}`. The lint gate requires `count == 0` in `blood lint --json`, not exit code 0, because advice-only findings exit 0. The 15 high-signal correctness warnings listed in the strict-lint research are never allowable; `unwired_export` is allowable only for an intentional public library API, with a written reason at the allow site. `--dead --entry` runs as a separate check and fails on any dead definition. `--fix --dry-run` proposes repairs; `dialysis` never rewrites source without an explicit repair mode.

Why: Blood ignores severity and threshold keys, so JSON `count == 0` is the only strict gate. Recorded policy says never soften gates without approval.

### D3: Full and commit gate parity
One check registry. Full mode checks the whole project. Commit mode checks every file in the commit. Commit mode does not read the full gate's checklist and does not widen a check to the whole project unless that check is provably under three seconds. Hooks and manual runs invoke the same registry.

Why: R3 settles commit versus full scope. Both modes must report identical rule verdicts for the files they cover.

### D4: Stepdown Rule
In each file, declaration order puts callers above callees, with `main` and entry points first and tests below production code. Cross-file call cycles and mutual recursion are reported, not reordered. Repair mode moves whole declarations only when it can prove no order-dependent initialization or temporal-dead-zone change; repair returns non-zero if it cannot repair safely. Ordinary check mode fails on the violation.

Why: the hello-world `main.blood` already violates this (`greet` above `main`), giving a ready-made fixture. Blood exposes no source order or spans, so a fail-closed line scanner joined to `blood map --outline --json` supplies them (research #1).

### D5: Clean Architecture and dependency direction
Each Blood project declares a dependency-direction table over namespaces and packages. `dialysis` checks `blood map --deps --json` for cycles and upward edges, requires `needs` effects to be owned by the consumer, and requires executables to wire providers only at the composition root. Business checks stay free of file I/O; adapters hold `std.sys.Fs` and process calls behind consumer-owned ports.

Why: `caps` and `grants` are security boundaries, not dependency-direction rules (research #1, capability matrix). `pub`/`priv` and `needs`/`provide` give Blood-native ways to express boundaries.

### D6: SOLID
Statically enforce the structural encoding of all five SOLID principles. Keep human review for semantic contract correctness and responsibility intent.

| Principle | Static signal in Blood | Check |
| --- | --- | --- |
| Single responsibility | One role per file and module, at most 6 exports, at most 300 lines, bounded fan-out | `module-size`, `names`, `blood map --smells --json` |
| Open/closed | Extension happens by adding a declaration to one registry or `impl` block; closed variant sets are matched exhaustively | registry convention, exhaustive `match`, no `wildcard_enum_match` |
| Liskov substitution | Layer ops may narrow or omit a service op's `fails` row, never widen it (`blood check`); trait signature conformance; explicit contracts on substitutable free functions | `blood check`, trait signature comparison, contract presence |
| Interface segregation | Small traits and services, bounded `needs` sets, every `needs` used, ports owned by consumers | `unused_needs` lint, trait op ceiling, `needs` breadth ceiling, port directory convention |
| Dependency inversion | Consumers declare `needs`; roots alone `provide`; no upward calls across the declared direction table | `service_wiring`, `missing_provider`, `provider_cycle`, `blood map --deps --json`, direction table |

Why: Blood has no named SOLID lint rules, but its effect system gives static variance and wiring signals, and strict architecture and naming conventions turn the remaining four principles into checkable structure. What stays in review is whether a contract states the right behavior and whether a cohesive-looking module really has one reason to change. No static rule proves those two semantic properties.

### D7: Deep Modules
Gate on `blood map --smells --json` with initial thresholds: `shallow == []`, `wrapper_ratio` at most 0.3, `one_caller_wrappers == []`, and `zero_prod_callers == []` except declared entry points and tests. Add a public-surface count of at most 6 exported items per module and a file-length ceiling of 300 lines. No per-file disable comments.

Why: recorded TypeScript policy uses export-count and file-length ceilings as forcing functions without escape hatches (one cleanup reduced 8 exports to 6 and kept a file below 300 lines). `blood map --smells --json` already reports the structural metrics.

### D8: Good names
Enable `lexicon: true` so all 10 lexicon rules apply outside `std/` and `pkg/`. Add two checks on top of the 61 built-in rules: namespace/file alignment, and no stutter between a namespace and its exported item names.

Why: `blood guide naming` defines the vocabulary, and `lexicon: true` activates the built-in naming rules in user packages (research #2).

### D9: Complexity and performance antipatterns
Gate cyclomatic complexity `max_cc <= 15` and nesting `depth <= 4` from `blood map --smells --json`. Enable all 61 built-in lint rules with `count == 0`, including the 16 `perf` rules (`clone_in_loop`, `large_copy_struct` at 64 bytes, `loop_transient_buffer`, `remove_front_in_loop`, `reverse_pop_drain`, `while_push_grow`, `discarded_allocating_call`, `blocking_sleep_in_task`, and the rest). Require `@budget(max_heap_allocs: 0)` on private test wrappers for hot loops. Run `blood bench` and `blood profile --compare` on demand for performance regression work, not in the commit gate.

Why: 15 is the recorded Cognitive Complexity ceiling; Blood's `cc` and `depth` are the closest native measures. No coverage source exists for a CRAP score, so complexity is measured directly. Keeping benchmarks out of the commit gate protects gate speed.

### D10: Tests, coverage, and CRAP scores
Run `blood test --all-reaching` plus `--guard=underflow` and sanitizer modes (`--asan`, `--tsan`, `--ubsan`) in full mode. Rely on `assertless_test`, `conditional_assert`, and `sleep_in_test` lints for test quality. Keep mutation testing ad hoc through `pkg/verify`, outside the standard gate.

Blood 0.0.22 has no `--coverage` report flag. Its `compiler/eval/coverage.blood` holds an opt-in 64 KiB hashed basic-block edge map used only to steer `blood test --fuzz`, with no report serializer and no source spans. However `blood --json test --trace <TEST>` emits `observation.history[]` with `symbol`, `kind` (`Step`, `Call`, `Return`, `Branch { to_bb }`), and `span: null`. That gives measured function-level execution coverage today.

Add coverage and CRAP in three steps.

1. Collector adapter. List tests with `blood --json test --list`, then run `blood --json test --trace <TEST>` once per test with `BLOOD_NO_VERDICT_CACHE=1` to force fresh execution. Parse `history[]` into `Coverage { file, def, steps, branch_hits }`, filtering to project symbols and joining to `Block` start and end lines. Reject a missing or stale report.
2. Coverage check. Fail when production definitions exercised by tests fall below the coverage floor, and fail when the trace report is absent.
3. CRAP check. Join `blood map --outline --json` `cc` per definition with def coverage and score `CRAP(def) = cc × (1 − coverage)^2`. Exclude tests, `std`, and derived symbols. Fail above the agreed threshold. Verify the formula against `crap4ts` before coding, because the recorded TypeScript notes only paraphrase it.

Order the coverage collection before scoring, matching the TypeScript `after: ["test:coverage"]` data dependency so CRAP never reads a missing or previous run's report.

Long-term upgrade. Add `--coverage=lcov` to Blood so normal test runs enable basic-block coverage, map hashed edge slots back to source line spans, and emit LCOV. Dialysis can then read LCOV without changing its CRAP scorer.

Why: Blood's normal `blood --json test` exposes only aggregate `steps`, `edges`, and `milestones` counters, not source coverage. The VM trace is real measured execution coverage, while caller reachability from `blood show --callers` stays a static surrogate and is not valid input for CRAP.

### D11: Runner contract
`dialysis` has one registry of checks with declared dependencies, full and commit modes, dependency-aware parallelism, fail-fast on errors, recursion and preflight protection, and `file:line:rule: message` output with progress and elapsed time. Process invocation uses `std.sys.Process.run_status` and `std.json.Cursor` to read `blood` CLI JSON. Source facts come from a fail-closed Blood line scanner joined to `blood map --outline --json` on `file:line`; `graph.DiGraph` supplies ordering and cycles.

Why: research #1 found no public compiler API for declarations, spans, or call graphs. CLI JSON plus a small scanner is the cheapest reliable source and keeps `dialysis` in Blood.

### D12: Verification
One clean fixture and one intentional-violation fixture per check, plus a gate-smoke suite. Prove full and commit parity, repair idempotence, exit codes, and hook parity. `dialysis` runs its own full gate with zero exemptions.

Why: a gate without negative proof cannot be trusted; self-hosting keeps the rules honest.

## Architecture sketch

```text
composition root (dialysis.main)
  -> cli args + git diff (pkg/git, pkg/walk)
  -> gate runner: registry + dependency graph + parallel executor
       -> adapters: Blood CLI JSON, source scanner, git
       -> pure checks: stepdown, boundaries, depth, names, complexity, lint verdict
       -> reporter: file:line:rule output + progress + elapsed
fixtures (clean and violating pairs)
```

Consumer-owned ports sit next to the checks that need them; the composition root wires concrete adapters. Domain checks take parsed facts, never file paths or process handles.

## Out of scope

- Verbatim TypeScript syntax bans (`as any`, non-null assertions) and oxlint rule ports.
- Building a compiled Blood Tree-sitter grammar; the line scanner is sufficient for v1, and a compiler query returning source-ordered declarations with spans is the preferred upstream improvement.
- Publishing `dialysis` as a public package.
