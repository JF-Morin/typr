# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

Typr is a Neovim plugin (pure Lua) for typing practice with a stats dashboard. It depends on [nvzone/volt](https://github.com/nvzone/volt) for all UI rendering. User commands, defined in `plugin/typr.lua`: `:Typr` (typing test), `:TyprStats` (stats window), `:TyprLessons` (typing window in lessons mode).

## Commands

- Format: `stylua lua/ plugin/` (config in `.stylua.toml`: 2-space indent, 120 cols, double quotes, no call parentheses — e.g. `require "typr.state"`). Some upstream files (`ui/init.lua`, `utils.lua`) were already not stylua-clean; avoid reformatting unrelated code in them.
- Tests: `tests/run.sh` runs every headless test script in `tests/` (see `tests/README.md`); set `VOLT_PATH` for the end-to-end test (defaults to lazy.nvim's install dir). One script: `nvim --headless -u NONE --cmd "set rtp+=." -l tests/curriculum.lua` (some take a temp dir argument). There is no build step.
- Run the plugin with this repo and volt on the runtimepath:
  `nvim --cmd "set rtp+=.,/path/to/volt" -c "lua require('typr').setup{}" -c Typr`
- Pure modules (`lessons/curriculum.lua`, `lessons/textgen.lua`, `lessons/progress.lua`, `stats/utils.lua`) are tested headless without volt (`tests/stats.lua` stubs it via `package.preload`).
- End-to-end tests (`tests/e2e.lua`) drive an embedded nvim (`jobstart({"nvim","--embed","--headless",...}, {rpc=true})`) with `nvim_input`, **one key per round-trip**. Neovim inserts queued keys as a single change, so sending a whole line at once never triggers typr's per-keystroke end-of-line detection. `<Esc>` in normal mode closes typr (volt mapping): only send it from insert mode. Feeding keys with `nvim_feedkeys(..., "x!")` in `-l` scripts makes headless nvim exit once input runs out.

## In-progress work

Branch `feature/UnifiedWindow` replaces the typing and stats windows with one tabbed window (Typing · Lessons · Stats), specified in `docs/unified-window.md`. Follow that spec and update it when a design decision changes; the architecture notes below describe the code before that change.

## Architecture

**Global state singleton** — `lua/typr/state.lua` holds window/buffer handles of the open windows, layout dimensions (`w`, `h`, `xpad`), persisted stats (`data`), the lesson session (`lesson`), the typing sessions (`sessions`) and user config (`state.config`, merged in `setup()` via `tbl_deep_extend`). Both windows still share `state.win` and `state.h` (until the unified window lands).

**Typing sessions** — `lua/typr/session.lua`: everything about one typing test (target text `default_lines`, colored `ui_lines`, `stats`, `secs`, `timer`, `linecount`, `words_row`, `buf`) lives in a session object with methods `reset`, `attach`, `finish`, `gen_default_lines`, `set_emptylines`... Volt calls section renderers with the buffer; they find their session with `session.get(buf)`. The typing window's session is `require("typr").typing_session()`.

**Volt rendering model** — UIs are declared as layouts: lists of `{ name, lines = fn }` sections where each `fn` returns lines of `{text, hl_group}` chunks. `volt.gen_data` (`typr.initialize_volt()`) registers the layout and computes `volt.state[buf].h` as the sum of the sections' line counts; `volt.redraw(buf, "<section name>" | "all")` draws each line as an extmark with `id = row`. Sections may return zero lines.
- Typing window layout: `lua/typr/ui/layout.lua` (sections `headerbtns`, `words`, `lessonkeys`, `stats`, `mappings`) with renderers in `ui/init.lua`. `words_row` (where the text starts) is fixed at 4, so the header must stay one line inside its border.
- Changing the line count or window height: prefer `api.reset_test()` (new text, `initialize_volt`, height read back from volt, `set_emptylines`, redraw all). Older paths (`api.set_linecount`, `api.restart`, `utils.on_finish`) adjust `state.h` by hand (+/-2 for the results box).
- `utils.set_emptylines()` rewrites every buffer line and clears typr's extmark namespace; callers must redraw everything after it.
- Stats window layout: `lua/typr/stats/layout.lua`, with `vertical` (tabs: Dashboard / Keystrokes / History, keys `D`/`K`/`H`) and `horizontal` (two panes side by side, cycled with `<C-t>`) variants; `winlayout = "responsive"` picks based on screen width.

**Typing test flow** (`session.lua`, text from `utils.lua`):
1. `Session:gen_default_lines()` calls the session's `gen_lines` (typing window: `utils.mode_funcs[state.config.mode]`, i.e. `words`, `phrases` or `lessons`) to produce `linecount` target lines that fit `w_with_pad`. Non-final lines end with a space.
2. The user types into real buffer lines starting at `words_row` (read from the layout's `words` section); target text is drawn as extmark virt_text over them. `nvim_buf_attach` `on_lines` (`Session:attach`) diffs typed vs. target (`utils.gen_lines_diff`), records per-key timing in `stats.char_times` (not for the first key), and calls `handle_test_end` to advance lines.
3. On the last char, `Session:finish()` computes accuracy, WPM, per-char accuracy/times/misses, grows the window by 2 rows, then calls the session's `on_finish` (before the redraw; lessons step results) and `after_finish` (after it; `stats.utils.save(stats, secs)` for words/phrases).

**Lessons** (`lua/typr/lessons/`, spec in `docs/key-by-key-lessons.md` — keep it in sync with design changes):
- `curriculum.lua` — pure: config (`lessons.order`, `kblayout`, `lessons.units`) → units → lessons with `new_keys` and cumulative `allowed` keys. Progress is keyed by `curriculum.key` (`layout:<name>`, `frequency:any`, `custom:...`).
- `textgen.lua` — text for one lesson step (`drill`/`combos`/`words`/`test`). Invariant: only allowed characters; violations are dropped and counted in `textgen.rejected`. Word sources: `constants/words.lua`, `constants/lesson_words.lua`, `constants/code_snippets.lua`, `constants/phrases.lua` (reviews only).
- `progress.lua` — pure apart from load/save: the `typrlessons` JSON file (atomic write, corrupt file moved aside), stars/thresholds, unlocking, best results.
- `init.lua` — session controller (`state.lesson`): `gen_lines` (sets `state.linecount` per step), `on_step_finish`, `continue` (`<CR>`), `restart` (`<C-r>`), enter/leave/toggle mode, `:TyprLessons`.
- `ui.lua` — header, keys row, lesson results box, hints, `L` picker (`vim.ui.select`).
- In lessons mode `api` ignores the words-mode toggles (`s`/`n`/`r`) and line counts (`3`/`6`/`9`).

**Persistence** — `lua/typr/stats/utils.lua`. Stats live at `config.stats_filepath` (default `stdpath("data")/typrstats`) as JSON wrapped in a dumped Lua function (written with `string.dump`, read with `dofile`). `restore_stats()` migrates old files and merges `gen_default_stats()` in for missing fields. `save()` = `save_key_stats()` (per-char accuracy/time averages weighted by `char_*_counts`, `char_stats`) + `save_test_stats()` (WPM/accuracy averages, history ring buffers, `activity`). Lessons call only `save_key_stats()`.

**Keyboard layouts** — `lua/typr/constants/kblayouts.lua` maps layout names to 3 rows × 10 keys; `config.kblayout` may be a name or a custom table. Used by the Keystrokes heatmap (`stats/keystrokes.lua`) and the lesson order.

**Mappings** — test window keys are in `mappings.lua` (`s`/`n`/`r`/`p`/`l` toggles, `3`/`6`/`9` line count, `i` start, `<C-r>` restart, lessons: `<CR>`, `L`) and call `api.lua`; header buttons in `ui/init.lua` and hint rows must be kept in sync. `config.mappings(buf)` and `config.on_attach(buf)` are user hooks. Quit/close handling comes from `volt.mappings`.
