# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

Typr is a Neovim plugin (pure Lua) for typing practice with a stats dashboard. It depends on [nvzone/volt](https://github.com/nvzone/volt) for all UI rendering. Everything happens in one floating window with three tabs — Typing (free practice), Lessons, Stats. User commands, defined in `plugin/typr.lua`, open it on a tab: `:Typr` (`config.default_tab`, "last" by default), `:TyprLessons`, `:TyprStats`.

## Commands

- Format: `stylua lua/ plugin/` (config in `.stylua.toml`: 2-space indent, 120 cols, double quotes, no call parentheses — e.g. `require "typr.state"`). Some upstream files (`ui/init.lua`, `utils.lua`) were already not stylua-clean; avoid reformatting unrelated code in them.
- Tests: `tests/run.sh` runs every headless test script in `tests/` (see `tests/README.md`); set `VOLT_PATH` for the end-to-end test (defaults to lazy.nvim's install dir). One script: `nvim --headless -u NONE --cmd "set rtp+=." -l tests/curriculum.lua` (some take a temp dir argument). There is no build step.
- Run the plugin with this repo and volt on the runtimepath:
  `nvim --cmd "set rtp+=.,/path/to/volt" -c "lua require('typr').setup{}" -c Typr`
- Pure modules (`lessons/curriculum.lua`, `lessons/textgen.lua`, `lessons/progress.lua`, `stats/utils.lua`) are tested headless without volt (`tests/stats.lua` stubs it via `package.preload`).
- End-to-end tests (`tests/e2e.lua`) drive an embedded nvim (`jobstart({"nvim","--embed","--headless",...}, {rpc=true})`) with `nvim_input`, **one key per round-trip**. Neovim inserts queued keys as a single change, so sending a whole line at once never triggers typr's per-keystroke end-of-line detection. `<Esc>` in normal mode closes typr (volt mapping): only send it from insert mode. Feeding keys with `nvim_feedkeys(..., "x!")` in `-l` scripts makes headless nvim exit once input runs out.

## Architecture

Design specs, kept in sync with design changes: `docs/unified-window.md` (window, tabs, sessions) and `docs/key-by-key-lessons.md` (lessons; its UI section predates the Lessons tab).

**Window** — `lua/typr/window.lua`: one floating window (`state.win`, fixed size: `state.w` × `state.h` text rows + the winbar, which is the tab bar) plus a dim backdrop. Each **view** is a scratch buffer in `state.views` (`typing`, `lessons_map`, `lessons_typing`, `stats`), all created when the window opens (Stats first: its tallest sub-tab sets `state.h`, capped by the terminal height) and deleted when it closes. `window.show(tab)` swaps the view buffer into the window (`nvim_win_set_buf`), reapplies window options and the winbar, pauses a test in progress in the view it hides, and refreshes Stats / the map. The Lessons tab shows `lessons_map` or `lessons_typing` (`state.lessons_view`, `window.show_lessons_view`). Every view maps `<Tab>`/`<S-Tab>`/`<C-t>` (tabs) and `q`/`<Esc>` (`window.close`); `WinClosed` and `VimResized` autocmds handle `:close` and terminal resizes. Typr does not use `volt.mappings` (its `<C-t>` buffer cycling assumes one window per buffer).

**Global state** — `lua/typr/state.lua`: window and views (`win`, `h`, `tab`, `last_tab`, `views`, `lessons_view`), typing sessions (`sessions`), lesson state (`lesson`, `lesson_map`), Stats state (`stats_view`: sub-tab, months toggle), persisted stats (`data`) and user config (`config`, merged in `setup()` via `tbl_deep_extend`).

**Typing sessions** — `lua/typr/session.lua`: everything about one typing test (target `default_lines`, colored `ui_lines`, `stats`, `secs`, `timer`, `linecount`, `words_row`, `pad`, `paused`, `buf`) lives in a session object, so the Typing and Lessons tabs each keep their own test. Two sessions, created once and reused across window opens: `require("typr").typing_session()` (words / phrases, saves full stats) and `require("typr.lessons").session()` (lesson steps). `Session:create_view()` builds a typing view (buffer, volt layout, `on_lines` attach, `i`/`o` mappings), `Session:user_hooks()` runs `config.mappings` / `config.on_attach` for it. Volt calls section renderers with the buffer; they find their session with `session.get(buf)`.

**Volt rendering model** — UIs are declared as layouts: lists of `{ name, lines = fn(buf) }` sections returning lines of `{text, hl_group}` chunks. `volt.gen_data` registers a layout and computes `volt.state[buf].h` (sum of the sections' line counts); `volt.redraw(buf, "<section>" | "all")` draws each line as an extmark with `id = row`. Sections may return zero lines.
- Layouts: Typing `ui/layout.lua` (renderers in `ui/init.lua`), lesson typing `lessons/layout.lua`, lesson map `lessons/map.lua` (`M.layout`), Stats `stats/layout.lua` (sub-tabs Dashboard / Keystrokes / History / Lessons; `.subtabs` = names with icons).
- Typing layouts start with a `pad` section that centers the content: `Session:initialize_volt(true)` computes it keeping 2 rows for the results box, `Session:finish()` keeps it, so the text never moves. `words_row` is read from the `words` section's row.
- Anything that rewrites every buffer line (`Session:set_emptylines`, the map's and Stats' redraws) must clear typr's extmark namespace and redraw all sections: otherwise extmarks of rows that no longer exist pile up on the last row, or rows of a taller layout stay visible.
- The window never resizes for content: `state.h` changes only on `VimResized`. Buffers have `max(state.h, content)` rows; taller content scrolls.

**Typing test flow** (`session.lua`, text from `utils.lua` or `lessons/textgen.lua`):
1. `Session:gen_default_lines()` calls the session's `gen_lines` (Typing: `utils.mode_funcs[config.mode]`, `words` or `phrases`; Lessons: `lessons.gen_lines`, which also sets the step's `linecount`) to produce `linecount` target lines that fit `w_with_pad`. Non-final lines end with a space.
2. The user types into real buffer lines starting at `words_row`; target text is drawn as extmark virt_text over them. `nvim_buf_attach` `on_lines` diffs typed vs. target (`utils.gen_lines_diff`), records per-key timing in `stats.char_times` (not for the first key, nor the first key after a pause), starts / resumes the timer, and calls `handle_test_end` to advance lines.
3. On the last char, `Session:finish()` computes accuracy, WPM, per-char accuracy/times/misses, then calls the session's `on_finish` (before the redraw: lesson step results) and `after_finish` (after it: `stats.utils.save(stats, secs)` for the Typing tab).
4. `Session:pause()` (view hidden) stops the timer of a test in progress; `i` continues at `Session:resume_position()`.

**Lessons** (`lua/typr/lessons/`):
- `curriculum.lua` — pure: config (`lessons.order`, `kblayout`, `lessons.units`) → units → lessons with `new_keys` and cumulative `allowed` keys. Progress is keyed by `curriculum.key` (`layout:<name>`, `frequency:any`, `custom:...`).
- `textgen.lua` — text for one lesson step (`drill`/`combos`/`words`/`test`). Invariant: only allowed characters; violations are dropped and counted in `textgen.rejected`. Word sources: `constants/words.lua`, `constants/lesson_words.lua`, `constants/code_snippets.lua`, `constants/phrases.lua` (reviews only).
- `progress.lua` — pure apart from load/save: the `typrlessons` JSON file (atomic write, corrupt file moved aside), stars/thresholds, unlocking, best results, time per lesson.
- `init.lua` — controller (`state.lesson`: data, curriculum, progress, lesson, step, phase): `session()`, `create_view()` (lesson typing view, keys `<CR>` continue, `<C-r>` restart, `L`/`<BS>` back to the map), `start`, `continue`, `restart`, `back_to_map`, `on_step_finish`, `open` (`:TyprLessons`), `reset_progress`.
- `map.lua` — the lesson map view (selection in `state.lesson_map`, `j`/`k`/`gg`/`G`/`<CR>`). `ui.lua` — lesson header, keys row, lesson results box, hints. `layout.lua` — lesson typing layout.

**Stats** — `stats/init.lua` builds the Stats view (`create_view`, `refresh` on every show; keys `D`/`K`/`H`/`L` sub-tabs, `m` months). Panels: `dashboard.lua`, `keystrokes.lua`, `history.lua`, `lessons.lua` (current curriculum's progress).

**Persistence** — `lua/typr/stats/utils.lua`. Stats live at `config.stats_filepath` (default `stdpath("data")/typrstats`) as JSON wrapped in a dumped Lua function (written with `string.dump`, read with `dofile`). `restore_stats()` migrates old files and merges `gen_default_stats()` in for missing fields. `save(stats, secs)` = `save_key_stats()` (per-char accuracy/time averages weighted by `char_*_counts`, `char_stats`) + `save_test_stats()` (WPM/accuracy averages, history ring buffers, `activity`). Lessons call only `save_key_stats()`.

**Keyboard layouts** — `lua/typr/constants/kblayouts.lua` maps layout names to 3 rows × 10 keys; `config.kblayout` may be a name or a custom table. Used by the Keystrokes heatmap (`stats/keystrokes.lua`) and the lesson order.

**Mappings** — Typing tab keys in `mappings.lua` (`s`/`n`/`r`/`p` toggles, `3`/`6`/`9` line count, `<C-r>` restart) call `api.lua` (acts on the Typing session); header buttons in `ui/init.lua` and hint rows must be kept in sync with the keys. `config.mappings(buf)` and `config.on_attach(buf)` are user hooks, run for both typing views.
