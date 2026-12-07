# Tests

Headless scripts, no test framework needed. Run them all with:

```sh
tests/run.sh                       # VOLT_PATH=/path/to/volt for the end-to-end test
```

| Script | Checks |
|---|---|
| `stats.lua` | stats saving: `save_key_stats` / `save_test_stats`, per-key weighted averages, migration of old `typrstats` files, keys never typed correctly |
| `curriculum.lua` | lesson curriculum for every layout and order, custom orders, disabled units, config errors |
| `textgen.lua` | lesson text only uses allowed keys (every lesson × step × layout × order), line format, new key emphasis, adaptive weighting. `TYPR_TEST_VERBOSE=1` prints sample text; the first argument sets samples per step |
| `progress.lua` | lesson progress file, stars, unlocking, best results, time per lesson, corrupt files |
| `e2e.lua` | the typr window, driven like a keyboard through an embedded nvim (`e2e_child.lua`): Typing tab, tabs and commands, pause / resume, lesson map, lesson steps (pass / fail / retry, `<CR>` `<C-r>` `L` `<BS>`), Stats sub-tabs and Lessons panel, fixed window size, resize, stale extmarks, close / reopen, `default_tab` |

Each script prints `PASS` / `FAIL` lines and exits non-zero on failure. See `CLAUDE.md` for the pitfalls of driving typr headless (one key per round-trip, `<Esc>` closes the window).
