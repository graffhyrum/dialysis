# Which source-analysis primitives can Blood-native checks use?

Research for [dialysis#2](https://github.com/graffhyrum/dialysis/issues/2), part of the [wayfinder map](https://github.com/graffhyrum/dialysis/issues/1). Blood `0.0.22` (`#22a8a91f`, store vintage `#97d9c993`), verified with `export PATH="$HOME/.blood/bin:$PATH"`.

## Verdict

**There is no public Blood library API that reads a Blood package's declarations, call graph, or metrics.** All semantic source facts live behind the **compiler CLI query verbs** (`blood map`, `blood show`, `blood lint`, `blood --json check`), which are backed by the store's query engine. Blood code can reach those facts by spawning the CLI (`std.sys.Process.run_status`, `std.sig:5141`; `std.sys.Command`, `std.sig:5124`) and decoding its JSON (`std.json.Cursor`, `std.sig:1937-1961`).

What the CLI **does not expose anywhere** is **declaration order and declaration line/byte spans**:
- `blood map --outline --json` returns `file` but no line number, sorted alphabetically by `name`, not in source order.
- `blood show --docs --json` and `blood show --sig --json` return `file` and `sig` but no line number.
- `blood show --callers --json` returns a `line`, but that is the **call site's line in the caller's file**, not the declaration's line.
- `blood lint --json` findings had `span: null` and `site: {"kind": "whole"}` in every probe.
- `blood show --all --json SYM` returns the declaration's source `text` (with `namespace` prepended) but still no line number.

For Blood code that must inspect `.blood` text directly, the only native primitives are generic text/line/regex/file/graph layers plus two packages: `pkg/syntax` (a highlighting lexer, insufficient for declaration semantics) and `pkg/tree_sitter` (a complete query engine with exact byte/point spans, **blocked by the absence of a shipped Blood grammar blob** and by a non-constructible `Node` type).

**Cheapest reliable architecture:** compiler CLI JSON for all semantic facts + a small fail-closed line scanner in Blood for declaration order/spans + `graph.DiGraph` for stepdown ordering. Treat Tree-sitter with a compiled Blood grammar as an optional fallback, not the baseline. Details in [Recommendation](#recommendation).

## Primary sources consulted

- `blood guide packages`, `blood guide testing`, `blood guide style`, `blood guide naming`, `blood guide perf`, `blood guide traps`, and `blood --help-all`.
- `~/.blood/default/share/skill/SKILL.md` and `references/{language,traps,errors}.md` (installed with `0.0.22`).
- `~/.blood/default/share/skill/pkg.sig` (19,717 lines: every public definition in first-party packages) and `std.sig` (7,013 lines).
- Direct CLI probes on two scratch packages created outside the repo:
  - `/tmp/opencode/scratch-probe` (`Package { name: "probe", entry: "probe.main" }`, `main.blood`, `util.blood`), deliberately declaring `caller` above `helper` and `twice` above `add` (Stepdown violations).
  - `/tmp/opencode/scratch-ws` (`Workspace { members: ["app", "lib"] }`, with `app -> lib` and `lib -> app` calls producing a package cycle).

No binary strings, `.blood/store` internals, or secondary write-ups were used as a contract.

## (a) Declaration order and source line spans

### What exists on the CLI

`blood map --help` documents `blood map [PATH|GLOB...] [--in DIR]... [--file PATH]... [--sig] [--docs] [--deps] [--hotspots] [--smells] [--outline] [--kind fn|type|trait|impl|test] [--names] [--all] [--limit N]`. `blood --help-all` lists `blood show [--sig [--docs] | --docs | --callers [--kind calls|types|traits|impls|all] | --expanded] [--all] SYM...`. `blood guide` → "Workflow" names `blood show SYM... --sig,--callers,--expanded` and `blood map [--sig] [PATH|GLOB] tree,deps,hotspots,sigs`.

Probe (`cd /tmp/opencode/scratch-probe && blood map --outline --json`), abbreviated to the fields that matter:

```json
{"outline":[
  {"name":"probe.caller","file":"main.blood","module":".","kind":"fn","visibility":"pub","sig":"pub fn caller(x: u64) -> u64","exprs":4,"cc":1,"callers":1,"callees":1,"wrapper":true},
  {"name":"probe.helper","file":"main.blood","module":".","kind":"fn","visibility":"pub","sig":"pub fn helper(x: u64) -> u64","exprs":3,"cc":1,"callers":1,"callees":0,"wrapper":true},
  ...
],"skipped":0}
```

`main.blood` actually declares `main` (line 3), `caller` (line 7), `helper` (line 11); `util.blood` declares `twice` (line 3), `add` (line 7), `secret` (line 11), `Holder` (line 15), `Holder.get` (line 19), `test "adds"` (line 23). The outline is **alphabetical by fully qualified `name`**, has **no `line`/`start`/`end` key**, and **omits `test` declarations** (8 entries vs 9 in `blood map --names --json | jq '[.[] | select(.name | startswith("probe"))]'`). TTY output (`blood map --outline`, `--format=compact`) has the same order and no line numbers.

Other declaration queries, same probe:

| Command | Result | Order / span |
|---|---|---|
| `blood map --sig --json` | 7 entries; excludes `priv fn probe.util.secret`; `callers`/`callees` all `0` | alphabetical, file only |
| `blood map --outline --docs --json` | 8 entries, same shape as `--outline` | alphabetical, file only |
| `blood map --sig --json --file main.blood` | 3 `main.blood` entries | file only |
| `blood map --outline --json main.blood` | **different shape**: `[{"name","kind","file","sig"}, ...]` (index mode) | no metrics, no line |
| `blood map --outline --kind fn --json` | **different shape**: `{"truncated":true,"total":12763,"groups_total":878,"groups":[{"group","file","count","samples"}],"hint":...}` and includes `std` | no line |
| `blood map --names --json` | flat array of `{name,kind,file}` including `test` and all of `std` (18,839 entries) | no line |
| `blood show --docs --json probe.helper` | `{"ok":true,"name":"probe.helper","hash":"...","file":"main.blood","sig":"pub fn helper(x: u64) -> u64","doc":"","member_docs":[],"text":"pub fn helper(x: u64) -> u64"}` | file only |
| `blood show --sig --json probe.helper` | `{"ok":true,"name":"probe.helper","hash":"...","text":"pub fn helper(x: u64) -> u64"}` | no file, no line |
| `blood show --all --json probe.helper` | `{"ok":true,"name":"probe.helper","hash":"...","text":"namespace probe;\npub fn helper(x: u64) -> u64 {\n    x + 1\n}"}` | full declaration text, no line |
| `blood show --expanded --json probe.helper` | `{"target":"probe.helper","binding":"probe.helper","count":0,"items":[]}` | no declaration span |
| `blood lint --json` (on a fixture with `unwired_export`, `assertless_test`, `unmarked_copy`) | `findings[].site = {"kind":"whole"}`; `diagnostics[].span = null` in all three | no line/span |

`blood guide traps` → "CLI and refusals" confirms `blood --json check` prints `{ ok, diagnostics }`; `blood --json check` on the scratch package returned `{"ok":true,"diagnostics":[]}` with `at file:line:col` only for *expression* errors, not declarations. `blood guide` → "Workflow" and `SKILL.md` → "The CLI" describe the same verbs without mentioning any declaration-line query.

### What exists in Blood code

- `std.sig:7007-7009` defines `ws.FileSpan { pub file: Option<str>, pub byte_lo: Option<u32>, pub byte_hi: Option<u32>, pub line: Option<u32>, pub col: Option<u32>, pub snippet: Option<str> }` and `ws.Diagnostic { pub code: str, pub stage: Stage, pub severity: Severity = .Error, pub symbol: Option<str> = .None, pub message: str, pub span: Option<FileSpan> = .None, pub notes: Vec<str> = [], pub fix: Option<str> = .None, pub blocked_callers: u32 = 0 }`. This is the established finding/span **payload shape**, not an API to query declarations. `references/traps.md:14` notes `blood --json lint` emits structured `findings` and `diagnostics` (`ws.Diagnostic`) objects.
- `std.sig:548` `fn std.bytes.next_line(src: [u8], mut at: u64) -> u64 requires at < src.len`, `std.sig:551` `fn std.bytes.each_line(...)`, `std.sig:6658` `fn std.text.lines(s: str) -> Vec<str>`, `std.sig:6674` `fn std.text.lines_views(s: str) -> Vec<view str>`, `std.sig:5259` `fn std.sys.Fs.read_text(path: str) -> str fails { std.sys.IoError, std.Malformed }`, `pkg.sig:3353` `fn diff.line_count(d: [u8]) -> u64`, and `pkg.sig:19284-19426` (`walk.Walk`, `walk.Entry { pub path, pub rel, pub name, pub kind, pub depth }`, `walk.Walk.next(...) needs { std.sys.Fs }`) are the line-enumeration and file-walking primitives.
- `pkg.sig:3368-3371` `diff.Span { pub start: u64, pub end: u64 }` with `.len()`, `.is_empty()`, `.slice()`; `pkg.sig:10721-10760` `regex.Matcher.compile`, `.captures`, `.captures_all`, `regex.Span { pub lo: u64, pub hi: u64 }`.

**Gap:** no `blood` package function returns declarations in source order with line spans; no CLI flag emits declaration lines. `pkg.sig:1-13` itself is a generated *index* in declaration order of installed packages (`priv` and tests excluded), not a runtime query API.

## (b) Call graph / callers / callees

`blood show --callers --json probe.helper` (scratch-probe):

```json
{"target":"probe.helper","binding":"probe.helper","mode":"direct","edges":"all","count":1,
 "callers":[{"name":"probe.caller","binding":"probe.caller","kind":"fn","file":"main.blood","line":8,"depth":1}]}
```

- `line` is the **call site** (`main.blood:8` is `helper(x) * 2`), not the callee's declaration.
- `blood show --callers --all --json probe.helper` returns transitive callers with `mode: "all"`: `probe.caller` (`depth: 1`, line 8) and `probe.main` (`depth: 2`, line 3). Default is `mode: "direct"`.
- `blood show --callers --kind all --json SYM1 SYM2` returns `{"ok":true,"count":2,"items":[...]}` (plural shape) vs the single-symbol object above.
- `--kind` filters edge types: `--kind calls` (0 for a struct), `--kind types` (`probe.util.Holder.get` at `util.blood:19`), `--kind traits`, `--kind impls`, `--kind all` (`blood show --callers --kind ... --json probe.util.Holder`).
- `blood map --outline --json` provides `callers` and `callees` **counts** per declaration, not callee names. `blood show` has **no `--callees` flag** (`blood show --help`); callee names must be reconstructed by inverting `blood show --callers` over the package's declarations.
- `blood guide perf` → "Which tool" mentions `blood profile ENTRY --lines` and `--callers SUBSTR` — that is a **runtime profile** query, not the static call graph.
- `blood guide testing` → "`blood test` flags": `TARGET...` runs sibling `*_tests.blood` plus 1-hop callers, `--all-reaching` widens; `SKILL.md` → "Pitfalls" notes a `>500` widening guard. This is test selection, not an exposed graph API.
- `std.sig:7009` `ws.Diagnostic.blocked_callers: u32` is a diagnostic count, not a graph.

Blood-level graph building blocks require you to supply edges yourself: `pkg.sig:4040-4266` `graph.DiGraph<N,E>`, `CsrDiGraph`, `UnGraph`, `add_edge` (`4140`), `in_neighbors` (`4154`), `toposort`/`is_acyclic`/`is_cyclic`/`tarjan_scc` (`4227-4230`), `bfs`/`dfs_preorder`/`dfs_postorder`; `std.sig:6985-7003` `std.Worklist`/`std.IdSet`. **No `callers(sym)` or `callees(sym)` function exists in `std.sig` or `pkg.sig`.**

## (c) Public surface / exported symbol counts

- `blood guide style` → "Visibility": "Bare items are public today. Mark exports and exported fields `pub`, hidden items and fields `priv`." `references/language.md` → "Visibility" and `references/traps.md` → "Visibility, sweeps & scanner traps" add that bare `fn` is public and `unwired_export` flags unwired public helpers.
- Probe (`scratch-probe`): `blood map --outline --json | jq '.outline | length'` = `8` (includes `priv fn probe.util.secret`, excludes `test`); `blood map --sig --json | jq '.sigs | length'` = `7` (excludes `priv`, includes only public defs); `blood map --names --json` = `18,839` including `test` and all of `std`. So **`blood map --sig --json` is the direct public-surface inventory** for the root package (plus `visibility` field in `--outline` for pub/priv classification).
- `blood map --help` supplies `--sig`, `--docs`, `--names`, `--all`, `--limit N`, `--kind fn|type|trait|impl|test`. `blood guide packages` → "Workspace and tests": `blood map 'csv.*' --docs` lists what a package offers.
- `std.meta.DefShape`/`DefInfo` (`std.sig:2626-2627`) carry `name`, `path`, `generic_path`, `shape`, `doc`, but `std.meta.Schema` (`std.sig:2628`) is only handed to `@derive` macros by the compiler; there is no function to enumerate it from source. `pkg.sig:1-13` states that `pkg.sig`/`std.sig` index only public definitions and exclude `priv`, test files, and `package.blood`.

## (d) Dependency edges and cycles

Probe (`cd /tmp/opencode/scratch-ws`, `app` calls `lib.compute` twice, `lib.back` calls `app.top` once):

```
$ blood check --json | jq '{ok,diagnostics}'
{"ok": true, "diagnostics": []}

$ blood map --deps --json
{"modules":[],"deps":[{"from":"app","to":"lib","count":2},{"from":"lib","to":"app","count":1}],
 "cycles":[["app","lib"]],"hotspots":[],"smells":[],"outline":[],"sigs":[],"skipped":0}
```

Earlier in the same workspace, with `lib/package.blood` declaring `deps: [Dep { name: "app", ... }]` but **no call** from `lib` into `app`, `blood map --deps --json` reported only `[{"from":"app","to":"lib","count":2}]` and `cycles: []`. Therefore **`--deps` counts actual call edges between packages, not manifest `Dep` declarations**, and `cycles` lists package cycles. `blood check` did not reject the cyclic dependency.

`blood map --json` (default) adds per-package `fan_in`/`fan_out`:

```json
{"modules":[
  {"name":"app","defs":2,"pub":2,"exprs":16,"depth":8.0,"wrappers":1,"test_only":1,"max_cc":1,"max_cc_name":"app.main","fan_in":1,"fan_out":2,"hubs":["app.top","app.main"]},
  {"name":"lib","defs":2,"pub":2,"exprs":5,"depth":2.5,"wrappers":1,"test_only":1,"max_cc":1,"max_cc_name":"lib.back","fan_in":2,"fan_out":1,"hubs":["lib.compute","lib.back"]}
],"deps":[],"cycles":[], ...}
```

`blood map --help` → `--deps`, `--in DIR...`, `--file PATH...`; `blood guide packages` → "Manifest (`package.blood`)" / "`blood pkg`" gives manifest-level `blood pkg why NAME` and `blood pkg info NAME`. Blood-level cycle analysis requires you to build the edge set first, then use `graph.DiGraph` (`pkg.sig:4040-4266`, `is_cyclic`, `tarjan_scc`, `graph.Error.Cycle { node }` at `pkg.sig:4081`). **No package-dependency graph API exists in Blood code.**

## (e) File length and complexity metrics

`blood map --smells --json` on `scratch-probe`:

```json
{"smells":[
  {"metric":"shallow","defs":[],"modules":[]},
  {"metric":"wrapper_ratio","defs":[],"modules":[{"name":".","defs":8,"pub":7,"exprs":45,
    "depth":6.428571428571429,"wrappers":6,"test_only":3,"max_cc":1,"max_cc_name":"probe.caller",
    "fan_in":0,"fan_out":0,"hubs":["probe.caller","probe.helper"]}]},
  {"metric":"zero_prod_callers","defs":[{"name":"probe.main","file":"main.blood",...}, ...],"modules":[]},
  {"metric":"one_caller_wrappers","defs":[{"name":"probe.caller","file":"main.blood",...}, ...],"modules":[]}
]}
```

`blood map --hotspots --json` emits ranked `defs` under metrics `callers`, `cc`, `exprs`. `blood map --outline --json` gives per-declaration `exprs`, `cc`, `callers`, `callees`, `wrapper`. `blood map --json` gives per-package `defs`, `pub`, `exprs`, `depth`, `wrappers`, `test_only`, `max_cc`, `max_cc_name`, `fan_in`, `fan_out`, `hubs`. `blood map --help` lists `--hotspots`, `--smells`, `--outline`, `--limit N`, `--kind`, `--names`.

`blood lint --json` (help: `blood lint [--fix [--dry-run]] [--dead [--entry NAME]...] [NAME|FILE...]`) returns `{"count":3,"warnings":2,"advice":1,"findings":[{"rule","tier","severity","def_name","site":{"kind":"whole"},"message","suggestion","fixable"}],"diagnostics":[{"code","stage":"lint","severity","symbol","message","span":null,"notes":[],"fix","blocked_callers":0}]}`. **Important contract:** when `blood check` fails, `blood lint --json` returns the check JSON envelope (`{"route":"query-v2","stage":"check","ok":false,"diagnostics":[...]}`), not the lint envelope — verified by adding a type-mismatched test and running `blood check --json && blood lint --json`.

`blood guide perf` → "Which tool" / "Benchmarks" / "Budgets and overflow" covers *runtime* metrics (`blood profile`, `blood bench`, `@budget(max_steps, max_heap_allocs, max_buffer_copies)`), not static source complexity. Blood-level building blocks for DIY metrics: `pkg.sig:3353` `diff.line_count`, `std.sig:6658` `std.text.lines`, `std.sig:548`/`551` `std.bytes.next_line`/`each_line`, `std.sig:5259` `std.sys.Fs.read_text`, `pkg.sig:10721-10760` `regex`. **No `cyclomatic_complexity`, `file_len`, `smells`, or `hotspots` function exists for source code in `std.sig` or `pkg.sig`.**

## (f) `pkg/syntax` Blood lexer and `pkg/tree_sitter` viability

### `pkg/syntax` — `pkg.sig:11975-11985` (complete surface, 11 declarations)

```text
11975: enum syntax.Tone { Plain, Space, Keyword, StringLit, Comment, Number, Type, Function, Property, Parameter, Variable, Constant, Operator, Punctuation, Addition, Deletion, Info }
11976: struct syntax.Run { pub end: u64, pub tone: Tone }
11977: struct syntax.Span { pub start: u64, pub end: u64, pub tone: Tone }
11978: enum syntax.Lang { Plain, Blood, Rust, Swift, WebScript, Python, Shell, Json, C, Sql, Diff }
11980: struct syntax.Lexer { pub language: Lang = .Plain priv flags: u8 = 0u8 priv tpl_block: u16 = 0u16 priv next_at: u32 = 0u32 priv next_fp: u64 = 0u64 priv state: State = .Normal priv ws: WsPacked = WsPacked {} }
11981: fn syntax.lang_from_name(name: str) -> Lang
11982: fn syntax.start(language: str) -> Lexer
11983: fn syntax.Lexer.reset(mut lexer: Lexer)
11984: fn syntax.next(mut lexer: Lexer, line: str, start_at: u64) -> Run
11985: fn syntax.lex_line(mut lexer: Lexer, line: str, mut out: Vec<Span>)
```

`blood guide packages` → "Text and search": "`syntax`: a fast lexer for highlighting ten languages". `.Blood` is supported (`Lang.Blood`), and `Lexer` carries cross-line `State` (`pkg.sig:11979`) so comments/strings can span lines.

**Viable for:** lexical/line-level checks — skipping comments and string literals, comment density, line length, terminator/indent checks, when paired with `std.text.lines` and `std.sys.Fs.read_text`.

**Not viable for structural checks:** `Run`/`Span` carry only end/start offsets plus a highlighting `Tone` — no lexeme text, no token-kind enum (`Keyword` merges `pub`, `priv`, `fn`, `struct`, `namespace`, etc.; `Function` does not distinguish declarations from uses), no line/column counters, no scope/nesting tree (`Lexer.state`/`ws`/`flags` are `priv`), no declaration names, and no call edges. `pkg.sig:1-13` notes it is an index; no installed `pkg/syntax` source or `///` docs exist to verify exact tone assignment. **Do not base declaration-order or Stepdown checks on `pkg/syntax` alone.**

### `pkg/tree_sitter` — `pkg.sig:13097-13346` (250 declarations)

`blood guide packages` → "Text and search": "`tree_sitter`: runs Tree-sitter grammars, with incremental edits".

Exact load/parse/query entries:

```text
13132: fn tree_sitter.parser_new() -> Parser
13136: fn tree_sitter.parse_fresh(mut p: Parser, lang: Language, src: [u8]) -> Tree
13159: fn tree_sitter.tree_root(tree: Tree) -> Option<u32>
13163: fn tree_sitter.lang_symbol_name(lang: Language, sym: u16) -> Option<[u8]>
13168: fn tree_sitter.lang_field_id_for_name(lang: Language, name: [u8]) -> Option<u16>
13160: fn tree_sitter.lang_abi_version(lang: Language) -> u32
13189: struct tree_sitter.QueryNode { pub id: u32, pub start_byte: u32, pub end_byte: u32, pub start_point: Point, pub end_point: Point, pub symbol: u16, pub alias_symbol: u16, pub flags: u16, priv resolved_flags: u8, priv _pad: u8 }
13293: struct tree_sitter.Point { pub row: u32, pub col: u32 }
13264: fn tree_sitter.load_language(data: [u8]) -> Language fails { BadTable }
13172: fn tree_sitter.query_new_with_key(lang: Language, src: str, key: std.crypto.SipKey) -> Query fails { BadQuery }
13173: fn tree_sitter.query_new(lang: Language, src: str) -> Query needs { std.sys.Random } fails { BadQuery, std.sys.IoError }
13201: fn tree_sitter.query_cursor_exec_root(mut c: QueryCursor, tree: Tree)
13213: fn tree_sitter.query_cursor_next_match(mut c: QueryCursor, q: Query, tree: Tree, lang: Language) -> Option<QueryMatch>
13214: fn tree_sitter.query_cursor_next_capture(mut c: QueryCursor, q: Query, tree: Tree, lang: Language) -> Option<QueryCaptureHit>
13211: fn tree_sitter.query_cursor_captures(c: QueryCursor, m: QueryMatch) -> [QueryCapture] from { c }
13238: fn tree_sitter.write_sexp_root(tree: Tree, root: u32, lang: Language, mut out: std.bytes.Bytes)
13240: fn tree_sitter.write_points_root(tree: Tree, root: u32, lang: Language, mut out: std.bytes.Bytes)
13239: fn tree_sitter.write_sexp(tree: Tree, lang: Language, mut out: std.bytes.Bytes)
13245/13345: fn tree_sitter.tree_stats(tree: Tree, lang: Language) -> TreeStats  // pub visible: u64, pub named: u64
13346: fn tree_sitter.point_for_offset(src: [u8], offset: u32) -> Point
```

**Viable if** you supply a compiled Tree-sitter grammar for Blood: `load_language(blob)` → `parse_fresh` → `query_new_with_key` → `query_cursor_next_match`/`next_capture` yields `QueryNode` captures with exact `start_byte`/`end_byte`, `start_point.row`/`col`, `end_point`, `symbol`, and `flags`. `lang_symbol_name` maps `symbol` to a name. That would solve declaration order and line spans *exactly*.

**Critical missing pieces:**
1. **No Blood grammar blob or `.scm` queries ship with the install.** `~/.blood/default/` contains only `blood`, `blood-dev`, `LICENSE`/notices, `std-store/`, `share/skill/`, `share/migrations/`. `load_language` fails `BadTable` on a mismatched ABI/table; you must obtain or build a compiled grammar blob yourself.
2. **No public `Node` constructor or accessor.** `struct tree_sitter.Node { priv symbol: u16, ..., priv children_start: u32 }` (`pkg.sig:13292`) and `struct tree_sitter.Tree { priv nodes: Vec<Node>, ... }` (`pkg.sig:13297`) are entirely private. Every `node_*` function (`pkg.sig:13308-13326`: `node_is_visible`, `node_child_count`, `node_point_extent`, `node_total_bytes`, ...) **takes** `Node`, but no declaration in the 250-entry surface returns `Node` or `Option<Node>` — verified by `grep -n "^fn tree_sitter\..*Node\b" ~/.blood/default/share/skill/pkg.sig`, which lists only functions *consuming* `Node` or *returning* `bool`/`u32`/`u64`/`PointExtent`. General parent/child AST traversal is therefore blocked; positional nodes are available only through `QueryNode` captures or by parsing `write_sexp`/`write_points_root` text.
3. **No `node_field(tree, node, field_id)`**; only `lang_field_id_for_name` (`13168`).
4. **No token text accessor** — slice `src[start_byte..end_byte]` yourself.
5. **External scanners cover only `ScannerKind.None`/`.JavaScript`** (`pkg.sig:13226-13237`); no Blood external scanner.
6. **Query predicates need custom `TextMatcher`/`PropertyProvider`** (`pkg.sig:13215-13225`); only `NoRegexMatcher`/`NoProperties` ship, so `#match?` predicates won't evaluate without your own matcher.

## Summary matrix

| Needed fact | Cheapest source | Exact contract | Missing / caveat |
|---|---|---|---|
| (a) Declaration order & line spans | **None native**; line scanner over `std.sys.Fs.read_text` / `std.text.lines` + `walk.Walk`, joined to `blood map --outline --json` | `std.sig:5259`, `6658`, `pkg.sig:19284-19426`; CLI `blood map --outline --json` fields `name,file,module,kind,visibility,sig,exprs,cc,callers,callees,wrapper` | No CLI declaration line/span; `outline` alphabetical and omits tests; `pkg/syntax` lacks token kinds; `tree_sitter` needs external grammar + query-only traversal |
| (b) Callers / callees | `blood show --callers [--all] [--kind ...] --json SYM...`; counts in `blood map --outline --json` | `blood show --help`; probe output `{target,mode,edges,count,callers:[{name,binding,kind,file,line,depth}]}` | `line` is call site, not declaration; no `--callees` flag (invert caller edges); `blood profile --callers` is runtime |
| (c) Public surface | `blood map --sig --json` (public defs only) + `--outline` (`visibility` field) | probe: `--sig` 7 vs `--outline` 8 vs `--names` 18,839; `blood guide style` → "Visibility" | `--names`/`--all` include std; `--sig` zeroes callers/callees; bare items are public today |
| (d) Dep edges & cycles | `blood map --deps --json` (+ `blood map --json` for `fan_in`/`fan_out`) | probe: `deps:[{from,to,count}]`, `cycles:[["app","lib"]]` | Edges are actual cross-package **calls**, not manifest `Dep`; `blood check` allows cycles; `graph.DiGraph` in Blood needs edges supplied |
| (e) Length / complexity | `blood map --smells --json`, `--hotspots --json`, `--outline --json`, `blood map --json`, `blood lint --json` | per-def `exprs,cc,callers,callees,wrapper`; per-package `defs,pub,exprs,depth,wrappers,test_only,max_cc,max_cc_name,fan_in,fan_out,hubs`; smells `shallow,wrapper_ratio,zero_prod_callers,one_caller_wrappers` | No file-line-count or threshold gate; `lint --json` findings had `span: null` and `site:{"kind":"whole"}`; check failure replaces lint JSON with check envelope |
| (f) Parser | `pkg/syntax` for lexical spans only; `pkg/tree_sitter` for exact spans **if** a Blood grammar blob is built | `pkg.sig:11975-11985`; `pkg.sig:13097-13346` | No shipped Blood Tree-sitter grammar; `tree_sitter.Node` fields all `priv` and no function returns `Node`; `syntax.Tone` cannot identify declarations |

## Recommendation

**Adopt the hybrid "compiler CLI JSON + fail-closed line scanner" architecture for `dialysis`, written in Blood.**

1. **Run `blood --json check` first** (`blood guide traps` → "CLI and refusals": `{ok, diagnostics}`; verified that `blood lint --json` returns the check envelope when check fails). Fail fast on `ok: false`.
2. **Collect semantic facts by spawning the compiler CLI** from Blood via `std.sys.Command` (`std.sig:5124`) and `std.sys.Process.run_status` (`std.sig:5141`, no `needs` required; `fails { std.sys.IoError }`) or `std.sys.Process.run` (`std.sig:5987`, `needs { std.sys.Process }`, also fails `std.sys.Nonzero`), decoding stdout with `std.json.Cursor` (`std.sig:1937-1961`) or `std.json.decode<T: std.Json>` (`std.sig:1928`). Note `blood guide packages` → "Capabilities": a check package needs appropriate `caps`/`grants` for `std.sys.Process`/`std.sys.Fs`.
   - `blood map --outline --json` → declaration inventory and `exprs`/`cc`/`callers`/`callees`/`wrapper`/`visibility` (8 entries in `scratch-probe`, excludes tests).
   - `blood map --sig --json` → public-surface count (7 entries in `scratch-probe`).
   - `blood show --callers --all --json <names...>` → direct + transitive caller edges with call-site `file:line`; invert into a callee map. Use `--kind` to separate `calls`, `types`, `traits`, `impls`.
   - `blood map --deps --json` and `blood map --json` → package dependency edges, `cycles`, `fan_in`/`fan_out`, per-module `depth`/`max_cc`.
   - `blood map --smells --json` / `--hotspots --json` and `blood lint --json` → smell metrics and lint findings; treat every finding as a failure.
3. **Derive declaration order and line spans with a small Blood line scanner, not `pkg/syntax` or `tree_sitter`.** Walk `.blood` files via `walk.Walk` (`pkg.sig:19284-19426`), read with `std.sys.Fs.read_text` (`std.sig:5259`), iterate with `std.text.lines` (`std.sig:6658`) / `std.bytes.next_line` (`std.sig:548`), and match top-level declaration headers (`namespace`, `pub`/`priv`/bare `fn`/`struct`/`enum`/`trait`/`impl`/`const`/`service`/`layer`, `test "..."`) with `regex.Matcher` (`pkg.sig:10721-10760`). Optionally use `syntax.lex_line` (`pkg.sig:11985`) to mask `StringLit`/`Comment` spans so braces and keywords inside strings/comments are ignored; it is a helper, not the declaration recognizer. Join scanner entries to `blood map --outline --json` by `(file, name/sig)` to get authoritative `kind`, `visibility`, and call counts. **Fail closed**: if the scanner's declaration count per file disagrees with the compiler outline (or a expected symbol is missing), emit an analysis error rather than a pass. This makes Stepdown order checks reliable without shipping a grammar.
4. **Use `graph.DiGraph`** (`pkg.sig:4040-4266`) to check caller-above-callee order (declaration line from step 3, edges from `blood show --callers --json`), fan-in/fan-out, and cycles; emit findings in the `ws.FileSpan`/`ws.Diagnostic` shape (`std.sig:7007-7009`) with the declaration's `file` and `line`, and use `std.sys.Stdio` / `std.json.encode` (`std.sig:1926`) for the failure report.
5. **Keep Tree-sitter as an escape hatch.** If scanner fidelity fails on multi-line signatures, `@derive` attributes, or raw strings in clean fixtures, supply a compiled Blood Tree-sitter grammar blob and use `load_language` + `query_new_with_key` + `query_cursor_next_capture` with `QueryNode.start_point.row`/`start_byte`/`end_byte` (`pkg.sig:13264`, `13172`, `13214`, `13189`). Expect to write all tree access as `.scm` queries because `tree_sitter.Node` has no public constructor or accessor.

**Missing primitives to name in the spec:** (1) a compiler query or public Blood library API returning declarations in source order with `file:line` / byte spans (equivalently, a `--line`/`--span` field on `blood map --outline --json` and `blood show --docs --json`); (2) a `--callees` query or exported call-graph API; (3) a shipped compiled Tree-sitter Blood grammar blob and public `Node` traversal accessors. The first is the only true blocker for Stepdown and declaration-span checks under the cheapest architecture; the other two are workarounds.

**Proof plan (Blood-native):** use `std.test.TempDir` (`std.sig:6497-6505`) and `provide { std.sys.MemFs }` / `std.sys.Stdio.Capture` (`blood guide testing` → "Test layers") with clean and violating fixtures: a caller-above-callee fixture passes and an inverted one fails with a `file:line` finding; a fat-interface / cyclic-dependency fixture fails; a `max_cc`/`exprs`/`shallow` fixture fails; and a mismatch fixture proves the scanner fails closed when the outline disagrees. Mark package-local test helpers `priv fn` and put tests in `*_tests.blood` (`blood guide packages` → "Workspace and tests"; `blood guide testing` → "Tests and assertions"; `references/traps.md` → "Visibility, sweeps & scanner traps" on `assertless_test`).
