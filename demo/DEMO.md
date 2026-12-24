# dialysis demo

`demo.sh` builds `dialysis` from the repo root and proves full and commit gates against two fixtures.

- `demo/clean` is a valid Blood package with stepdown-ordered functions, six or fewer exports per file, low complexity, and an asserting test. `full demo/clean` exits 0 with zero findings.
- `demo/violating` starts from the clean package and adds an assertless test (`lint`), a caller placed above a callee (`stepdown`), nine exported declarations in one file (`module-size`), and a 17-branch function (`complexity`), while keeping `blood check` green. `full demo/violating` exits 1 and reports all four checks.
- Commit mode copies `demo/violating` into a temporary git repo, commits it, changes `main.blood`, and runs `dialysis commit .`. It exits 1 with findings from the changed file's source checks.

Run from the repo root:

```bash
./demo/demo.sh
```

Observed output:

```text
PASS build: built /home/graff/projects/dialysis/dialysis
PASS clean: full demo/clean exits 0 with zero findings
PASS violating: full demo/violating exits 1 with lint, stepdown, module-size, complexity findings
PASS commit: commit mode on changed fixture exits 1 with source-check findings
DEMO PASSED: all scenarios
```
