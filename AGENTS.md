This is a Blood package (`package.blood` + `.blood` files).
Run `blood guide` for syntax/laws, `blood guide std` for typed stdlib signatures, and `blood guide list` for all topics.
Run `blood check` and `blood test` after edits (both auto-sync disk).

Full gate (run all of it after edits; `blood lint --json` must report `"count":0`):
`blood check && blood test && blood lint --json` (with `count == 0`), then `blood run -- full .` and `./demo/demo.sh`.
