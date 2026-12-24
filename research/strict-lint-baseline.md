# Which built-in lint rules form the strictest safe baseline?

Research ticket: https://github.com/graffhyrum/dialysis/issues/3 (wayfinder map: https://github.com/graffhyrum/dialysis/issues/1).
Investigated against Blood **0.0.22** (`blood --version`: `blood 0.0.22 (#22a8a91f, store vintage #97d9c993)`), its v0.0.22 compiler source at `anomalyco/blood`, and local probes in scratch packages under `/tmp/opencode` (never in the dialysis working tree).

## Gist

Blood 0.0.22 has exactly **61** accepted built-in lint rules (`RuleId` / `RULE_META`), not 62: 19 `correctness`, 26 `style`, 16 `perf`; 24 `warning`, 37 `advice`; only 5 rules have machine-applicable fixes. `blood-lint.json` recognizes only three keys — `allow`, `affine`, `lexicon` — with **no** severity, threshold, or deny/warn configuration. The strictest safe baseline is therefore **all rules enabled with `{"allow": [], "affine": [], "lexicon": true}` plus a gate that requires `count == 0` in `blood lint --json`** (NOT merely exit code 0, because advice-only findings exit 0). Any `allow` entry must be reviewed and never used to silence high-signal correctness warnings; `unwired_export` is the one warning that legitimately needs a conditional allow for library-style public APIs.

## 1. Complete accepted rule set (61 rules)

Enumeration method: wrote candidate names into `/tmp/opencode/lint-probe/blood-lint.json` as `{"allow":["<candidate>"]}` and ran `blood lint --json`; the config rejects an unknown name with `{"ok":false,"error":"invalid_config","message":"unknown lint rule <candidate> in ..."}` (exit 2). All 61 names below were accepted by that validator, and they match the 61 `RuleId` / `RULE_META` rows in [`compiler/lint/types.blood`](https://raw.githubusercontent.com/anomalyco/blood/v0.0.22/compiler/lint/types.blood) one-for-one (`RuleId.code(r) = blood.Name.name(r)`, `RuleId.from_code` iterates `RULE_META`). Tier and severity are from `RULE_META: [RuleMeta; 61]`; fixability is from `rule_has_fix`, `rule_fix`, `LintFinding.fix_availability`, and `LintFinding.fixable` in the same file; scope notes are from `PATH_GATES` in [`compiler/lint/rules.blood`](https://raw.githubusercontent.com/anomalyco/blood/v0.0.22/compiler/lint/rules.blood), `check_std_naming` in [`compiler/lint/std_naming.blood`](https://raw.githubusercontent.com/anomalyco/blood/v0.0.22/compiler/lint/std_naming.blood), and `RuleScope.WholeBranch` in `types.blood`.

| Rule | Tier | Severity | Fixable | Scope / gates |
| --- | --- | --- | --- | --- |
| `bool_param_flag` | style | advice | no | public fns only |
| `unused_local` | correctness | warning | no | - |
| `shadowed_param` | style | advice | no | - |
| `redundant_self_copy` | perf | warning | **yes** (expr rewrite) | - |
| `empty_catch_swallow` | correctness | warning | no | - |
| `todo_left_in_prod` | correctness | warning | no | non-test definitions |
| `unused_closure_param` | correctness | warning | no | - |
| `silent_catch` | correctness | warning | no | - |
| `assertless_test` | correctness | warning | no | test definitions |
| `conditional_assert` | correctness | warning | no | test definitions |
| `sleep_in_test` | correctness | warning | no | test definitions |
| `unwired_export` | correctness | warning | no | **whole-branch** reach; binary packages |
| `clone_in_loop` | perf | warning | no | - |
| `needless_clone` | perf | warning | **yes** (expr rewrite; advice variant gated) | - |
| `is_and_fallthrough` | correctness | warning | no | - |
| `duplicate_match_arm` | correctness | warning | no | - |
| `feature_other` | style | warning | no | path-gated `compiler/` |
| `ambient_libc` | style | warning | no | path-gated `pkg/http/`, `pkg/ui/` |
| `unmarked_copy` | style | advice | **yes** (decl edit `@derive(Copy)`) | `affine` opt-out |
| `dead_provide_arena` | style | advice | **yes** (expr rewrite) | - |
| `unsafe_text_push_byte` | correctness | warning | no | - |
| `wildcard_enum_match` | correctness | warning | no | path-gated `compiler/` |
| `checked_arith_in_wrap_helper` | perf | advice | no | - |
| `loop_transient_buffer` | perf | advice | no | - |
| `discarded_allocating_call` | perf | advice | no | - |
| `unused_needs` | style | advice | no | - |
| `large_copy_struct` | perf | advice | no | `> 64` byte concrete `@derive(Copy)` struct |
| `unused_pure_result` | correctness | advice | no | - |
| `unchecked_hash_mul` | correctness | warning | no | - |
| `redundant_overflow_wrap` | perf | advice | no | - |
| `silent_try_discard` | correctness | advice | no | - |
| `remove_front_in_loop` | perf | advice | no | - |
| `swappable_str_params` | style | advice | no | - |
| `redundant_is_before_match` | style | advice | no | - |
| `banned_knob_name` | style | advice | no | path-gated `std/`, `pkg/`; `lexicon` |
| `error_other_variant` | style | advice | no | path-gated `std/`, `pkg/`; `lexicon` |
| `multi_letter_generic` | style | advice | no | path-gated `std/` (and `std.` labels) |
| `endian_suffix_missing` | style | advice | no | path-gated `std/`, `pkg/`; `lexicon` |
| `retired_std_alias` | style | advice | no | path-gated `std/`, `pkg/`; `lexicon` |
| `clone_then_clear` | perf | advice | no | - |
| `silent_vec_append` | perf | advice | no | **retired/no-op** (`std.Vec.append` removed) |
| `needless_get_cloned` | perf | advice | **yes** (expr rewrite) | - |
| `blocking_sleep_in_task` | correctness | warning | no | - |
| `irrefutable_let_assert` | correctness | warning | no | - |
| `eager_front_compact` | perf | advice | no | - |
| `lex_stutter_error` | style | warning | no | path-gated `std/`, `pkg/`; `lexicon` |
| `lex_stutter_type` | style | advice | no | path-gated `std/`, `pkg/`; `lexicon` |
| `lex_banned_suffix` | style | advice | no | path-gated `std/`, `pkg/`; `lexicon` |
| `lex_of_prefix` | style | advice | no | path-gated `std/`, `pkg/`; `lexicon` |
| `lex_make_constructor` | style | advice | no | path-gated `std/`, `pkg/`; `lexicon` |
| `reverse_pop_drain` | perf | advice | no | - |
| `while_push_grow` | perf | advice | no | - |
| `map_double_probe` | perf | advice | no | - |
| `manual_for_else` | style | advice | no | - |
| `indexed_for_mut` | style | advice | no | - |
| `unused_fails` | style | advice | no | - |
| `ui_paired_open_end` | style | advice | no | - |
| `ui_hoisted_style` | style | advice | no | - |
| `ui_empty_button_box` | style | advice | no | - |
| `derive_output_concat` | style | warning | no | path-gated `std/`, `pkg/`; `lexicon` |
| `bare_interp_access` | correctness | warning | no | source-span dependent |

**Correction to `docs/capability-matrix.md`:** the matrix says "62 accepted rules"; the authoritative `RuleId` enum and `RULE_META: [RuleMeta; 61]` in `compiler/lint/types.blood` and the `blood-lint.json` validator both give **61**. The matrix also describes `[NAME|FILE...]` alongside rule filtering; see §5 — positional `NAME` is a package/definition name, not a rule name.

### Grouping by tier, severity, and fixability

| Tier | Warning | Advice | Total |
| --- | ---: | ---: | ---: |
| `correctness` | 17 | 2 | 19 |
| `style` | 4 | 22 | 26 |
| `perf` | 3 | 13 | 16 |
| **Total** | **24** | **37** | **61** |

- **Fixable (5):** expression rewrites `redundant_self_copy`, `needless_clone`, `dead_provide_arena`, `needless_get_cloned` (`rule_has_fix`/`rule_fix` in `compiler/lint/types.blood`); declaration edit `unmarked_copy` (`LintFinding.fix_availability` returns `DeclEdit`; applied via `compiler/rewrite/derive_copy.blood`).
- **Fix-gated:** `needless_clone` advice findings (the `NeedlessBorrow` case in `compiler/lint/copy_rules.blood`) have `finding_fix_gated() == true`, so `fix_availability` is `.None` until expression rewrites verify past BIR ownership. `redundant_self_copy` / `needless_clone` warning findings are fixable.
- **Verified against `blood lint --json` probes:** `assertless_test` (`correctness`/`warning`/`fixable:false`), `unused_local` (`correctness`/`warning`/`fixable:false`), `unused_needs` and `unused_fails` (`style`/`advice`/`fixable:false`), `unmarked_copy` (`style`/`advice`/`fixable:true`), `redundant_self_copy` (`perf`/`warning`/`fixable:true`). These match `RULE_META` and `LintFinding.fixable` exactly.

### Severity and exit-code semantics (critical for a zero-warning gate)

- `blood lint --json` output shape (from `LintReport.render_json_with_spans` in `compiler/lint/types.blood` and `lint_render_report` in `compiler/drive/lint/run.blood`):
  `{"count":N,"warnings":W,"advice":A,"findings":[{"rule","tier","severity","def_name","site","span"?,"message","suggestion","fixable"}],"diagnostics":[{"code","stage":"lint","severity":"Warning"|"Advice","symbol","message","span","notes","fix","blocked_callers"}]}`.
- **Only `warning` findings fail the default exit code** (exit 1); advice-only findings exit 0. Primary source: `LintReport.has_warnings` and the `RULE_META` comments ("`blood lint` exits 1 on a warning, and CI lints std/, compiler/ and pkg/ ..."). Probe: fixture with `unused_needs` + `unused_fails` gave `{"count":2,"warnings":0,"advice":2,...}` and exit 0; fixture with `unused_local` gave exit 1.
- `--dead` appends a `"dead"` object to the same JSON document (`lint_render_report` in `compiler/drive/lint/run.blood`) with `paths`, `dead_count`, `dead_lines`, `test_only_count`, `test_only_lines`, `excluded`, `dead[]`, `test_only[]`. Its exit code is 1 when `dead_count > 0`, even if lint warnings are 0 (verified by probe).
- Failures before lint evaluation return one JSON error document with exit 2: invalid config (`invalid_config`), bad flags (`bad_operand`), unknown target (`not_found`), etc.; `blood check` errors block lint output and return the query-v2 JSON with `"ok":false,"stage":"check"|"load","diagnostics":[...]` (probe in `/tmp/opencode/lint-manual`).

## 2. `blood-lint.json` behavior and absence of severity/threshold keys

Primary source: [`compiler/drive/lint/config.blood`](https://raw.githubusercontent.com/anomalyco/blood/v0.0.22/compiler/drive/lint/config.blood) defines `LintFileConfig { allow: Vec<str> = [], affine: Vec<str> = [], lexicon: bool = false }` and `lint_config`, which loads `$root/blood-lint.json` from `cli_find_manifest_root` (walking up from the target to the manifest root; verified by running `blood lint` from a subdirectory with config at root). Unknown rule names fail with `unknown lint rule <name> in <path>`; invalid JSON or wrong field types fail with `invalid <path>`; both are `invalid_config` exit 2.

**There are no severity/threshold keys.** Evidence:
1. `LintFileConfig` in `compiler/drive/lint/config.blood` has only `allow`, `affine`, `lexicon`; `LintConfig` in `compiler/lint/types.blood` has only `allowed: Set<RuleId>`, `affine: Set<str>`, `lexicon: bool`.
2. `RULE_META` hard-codes `tier` and `severity` per rule; `render_json_with_spans` reads severity from the finding and tier from `rule_meta`.
3. Probe: `{"deny":["unused_local"],"warn":["assertless_test"],"severity":"error","max_cognitive_complexity":3,"threshold":1,"tiers":["correctness"],"ignore":["main.blood"]}` produced the identical 3 warnings as `{}` — all keys ignored. `{"allow":[]}` produced the same 3 warnings. Unknown keys are silently ignored (only `allow` suppresses rules).
4. `affine: ["probe.Point"]` suppressed `unmarked_copy` on `probe.Point` (probe); `lexicon: true` enables the 10 lexicon rules outside `std/`/`pkg/` via `sn_rule_on` in `compiler/lint/std_naming.blood`.

## 3. False-positive risk and rules that should never be allowed

**Path-gated rules (14 distinct, 25 `PATH_GATES` rows in `compiler/lint/rules.blood`):** `ambient_libc`, `feature_other`, `wildcard_enum_match`, `banned_knob_name`, `error_other_variant`, `multi_letter_generic`, `endian_suffix_missing`, `retired_std_alias`, `lex_stutter_error`, `lex_stutter_type`, `lex_banned_suffix`, `lex_of_prefix`, `lex_make_constructor`, `derive_output_concat`. `path_rule_enabled` requires the definition's file path to be under a listed prefix (and `lint_under` skips test files), so in a package such as `dialysis/` these rules are inert by default — **unless `lexicon: true` is set**, which opts all 10 lexicon rules in globally. With `lexicon: true`, `lex_stutter_error` and `derive_output_concat` become warnings on any public definition; expect to fix names rather than allow them.

**One no-op rule:** `silent_vec_append` is explicitly marked "Retired (`std.Vec.append` removed); kept only to preserve append-only wire ordinals" in `compiler/lint/types.blood`; never needs an allow entry.

**Documented low-confidence / high-FP rules (comments in `RULE_META`):** `unused_needs`, `unused_fails`, `large_copy_struct` (fixed 64-byte limit, `LARGE_COPY_STRUCT_MAX_BYTES` in `compiler/lint/rules/copy_size.blood`), `unused_pure_result`, `redundant_overflow_wrap`, `silent_try_discard`, `ui_paired_open_end`, `ui_hoisted_style`, `ui_empty_button_box` are `Advice` specifically because existing code in `std/`, `compiler/`, `pkg/`, `apps/bdev/`, `pkg/ui/` would otherwise turn CI red. These are the lowest-risk candidates for a reviewed allowlist in a new project, but keeping them on with `count == 0` is the strictest baseline.

**Never allow in a strict gate (high-signal correctness warnings; suppressing them hides broken behavior or vacuous tests):**
`assertless_test`, `conditional_assert`, `sleep_in_test`, `todo_left_in_prod`, `unused_local`, `unused_closure_param`, `silent_catch`, `empty_catch_swallow`, `is_and_fallthrough`, `duplicate_match_arm`, `irrefutable_let_assert`, `unsafe_text_push_byte`, `blocking_sleep_in_task`, `unchecked_hash_mul`, `bare_interp_access`.
Also keep on: the perf warnings `clone_in_loop`, `needless_clone`, `redundant_self_copy`, and style warnings `feature_other`, `ambient_libc`, `wildcard_enum_match`, `lex_stutter_error`, `derive_output_concat` when in scope.

**Conditional allow only (reviewed, documented, narrowly scoped):**
- `unwired_export` — `RuleScope.WholeBranch` in `RULE_META`; source `compiler/lint/rules/unwired.blood` and `wiring_index` in `compiler/drive/lint/scope.blood` show it only flags public non-test functions in **binary** packages (package manifest names an `entry` or has a public non-test `main`), skipping `pkg/`, `docs/`, `std/`, `seed/`, `libs/`. `dialysis`'s `package.blood` sets `entry: "dialysis.main"` and `main.blood` has `pub fn main`, so it is a binary package: public helper APIs not called from `main` will be flagged. Allow `unwired_export` only if the package intentionally exposes a public API, and record the reason in the allowlist review.
- `ambient_libc` / `feature_other` / `wildcard_enum_match` — path-gated to `pkg/http/`, `pkg/ui/`, `compiler/`; irrelevant unless `dialysis` places code under those prefixes.
- Perf/style advice rules above — only for a concrete, documented reason (e.g., `large_copy_struct` for an intentional cache-line-sized `Copy` struct), never blanket.

## 4. Exact recommended zero-warning baseline

`blood-lint.json` at the package root (or workspace root):

```json
{
  "allow": [],
  "affine": [],
  "lexicon": true
}
```

Gate contract for `dialysis`:
1. Run `blood check --all-errors` first (check errors block lint and produce a different JSON shape).
2. Run `blood lint --json`; fail if `count != 0` (equivalently `warnings != 0 || advice != 0`) **or** if the JSON has `ok:false` / an `error` key. Do not rely on exit code alone, because advice findings exit 0.
3. Set `BLOOD_LINT` allowlist entries only via reviewed changes to `blood-lint.json`; forbid baseline growth (every `allow` entry needs a reason and an owner), and enforce the never-allow list in §3 with a check over `blood-lint.json`.
4. Keep `--dead` as a separate report/gate step (with explicit `--entry` roots for every intended entry point), not folded into the zero-warning lint invocation, because `dead_count > 0` fails exit 1 independently.
5. Use `blood lint --fix --dry-run` to preview the 5 machine-applicable fixes (`fixable: true` in `--json`), and `--fix` to apply them in a separate step, never implicitly inside the verifying gate.

## 5. Flag verification (probes in `/tmp/opencode/lint-manual`)

| Invocation | Verified behavior | Source |
| --- | --- | --- |
| `blood lint --fix --dry-run --json` | Returns `{"ok":true,"lint":{...},"sites":N,"written":false,"remaining":0,"unported":0,"unmarked":[]}`; tty form prints `- before / + after` diff and `dry run: nothing written`. Exit 0 when `remaining == 0` and no unmarked decls; exit 1 otherwise. | `lint_render_fix` in `compiler/drive/lint/run.blood`; `fix_of` in `compiler/drive/cli_parse.blood` |
| `blood lint --fix --json` | Actually rewrites files (`written: true`). Probe: `@derive(Copy)` inserted for `unmarked_copy`; `p.clone()` → `p` for `redundant_self_copy`. Exit 0 after fix clears the warning. | same |
| `blood lint --dry-run --json` (without `--fix`) | Refused: `--dry-run requires --fix`, exit 2. | `fix_of` in `compiler/drive/cli_parse.blood` |
| `blood lint --dead --json` | Adds `"dead"` object with `dead_count`, `dead_lines`, `test_only_count`, `test_only_lines`, `excluded`, `dead[]`, `test_only[]`; exit 1 when `dead_count > 0`. | `lint_render_report`, `lint_dead_report` in `compiler/drive/lint/run.blood` |
| `blood lint --dead --entry=probe.pure` | `--entry` **replaces** default roots; `probe.pure` became live but `probe.main` became dead (`dead_count: 1`). Passing `--entry=probe.pure --entry=probe.main` gave `dead_count: 0`. Unknown entry gives `error: not found: pure` (exit 2). `--entry` without `--dead` is refused: `--entry requires --dead`. | `lint_k2_graph_and_wiring` in `compiler/drive/lint/graph.blood`; `cli_parse.blood` |
| `blood lint --frozen --json` | Read-only lint answers from accepted K2 head; refuses on drift (`error: --frozen checkout differs from the accepted head`, exit 1) until a fresh `blood check`. | `exec_lint_v2_hooked` in `compiler/drive/lint/run.blood`; `guide traps` |
| `blood lint --frozen --fix --dry-run --json` | Allowed (planned, never written). `blood lint --frozen --fix --json` refused: `--frozen cannot be used with 'lint --fix' without --dry-run` (exit 2). | `exec_lint_v2_hooked`, `cli_parse.blood` |
| `blood lint [NAME\|FILE...]` | Target ladder (from `lint_k2_select` in `compiler/drive/lint/select.blood` and `lint_k2_target_paths` in `compiler/drive/lint/scope.blood`): manifest skipped, `.blood` file, directory, package name, then definition symbol name; no target selects all definitions except `@derive` stubs. Probe: `main.blood`, `extra.blood`, `extra.extra_fn`, `extra_fn` each scoped to their findings; `nonexistent.blood` → `not_found` (exit 2). **Rule names are not positional targets** (`blood lint clone_in_loop` → `not_found`); rule toggling is only via `blood-lint.json` `allow`. | same |
| `blood lint --json` | Shape documented in §1; findings exit 1 on warnings, 0 on advice; check/config failures produce distinct error JSON. | `LintReport.render_json_with_spans` in `compiler/lint/types.blood`; probes |

## 6. Source inventory

- Blood 0.0.22 binary: `~/.blood/toolchains/v0.0.22/blood` (`blood --version`, `blood lint --help`, `blood --help-all`, NUL-delimited string table).
- `https://raw.githubusercontent.com/anomalyco/blood/v0.0.22/compiler/lint/types.blood` — `Severity`, `LintTier`, `RuleId`, `RULE_META`, `rule_has_fix`, `rule_fix`, `LintFinding.fixable`, `LintConfig`, JSON/human renderers.
- `https://raw.githubusercontent.com/anomalyco/blood/v0.0.22/compiler/drive/lint/config.blood` — `LintFileConfig` (`allow`, `affine`, `lexicon`), `lint_config`.
- `https://raw.githubusercontent.com/anomalyco/blood/v0.0.22/compiler/lint/rules.blood` — `PATH_GATES`, `lint_core`, rule dispatch comments.
- `https://raw.githubusercontent.com/anomalyco/blood/v0.0.22/compiler/lint/std_naming.blood` — `sn_rule_on`, `lexicon` behavior.
- `https://raw.githubusercontent.com/anomalyco/blood/v0.0.22/compiler/lint/rules/copy_size.blood` — `LARGE_COPY_STRUCT_MAX_BYTES = 64`.
- `https://raw.githubusercontent.com/anomalyco/blood/v0.0.22/compiler/lint/rules/unwired.blood`, `.../test_quality.blood`, `.../landmines.blood`, `compiler/lint/copy_rules.blood` — rule semantics.
- `https://raw.githubusercontent.com/anomalyco/blood/v0.0.22/compiler/drive/cli_parse.blood` — `VERB_SPECS` for `lint`, `fix_of`, `--entry requires --dead`.
- `https://raw.githubusercontent.com/anomalyco/blood/v0.0.22/compiler/drive/lint/run.blood`, `.../select.blood`, `.../scope.blood`, `.../graph.blood` — execution, target ladder, `--dead`/`--entry` reachability, `--fix` rendering.
- Local scratch probes: `/tmp/opencode/lint-probe` (rule-name validation), `/tmp/opencode/lint-manual` (config/flags/fixtures), `/tmp/opencode/lint-enum`.
