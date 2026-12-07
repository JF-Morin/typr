# Unified Window — Feature Spec

Status: implemented (phases 1–6) · Branch: `feature/UnifiedWindow` (based on `feature/KeyByKeyLessons`)

## 1. Summary

Typr today opens two unrelated floating windows: the typing window (`:Typr`, also hosting lessons as a mode) and the stats window (`:TyprStats`). They share a global state module, don't link to each other, and can conflict when both are open (`state.win` / `state.h` are overwritten).

This feature replaces them with **one window** with a tab bar: **Typing · Lessons · Stats**. Typing is free practice (words/phrases), Lessons gets its own tab with an in-window lesson map, Stats keeps its panels and gains a Lessons panel. The window has a fixed size, unfinished tests survive tab switches with the timer paused, and every existing command opens the same window on its tab.

### Decisions

| Topic | Decision |
|---|---|
| Structure | One floating window, tab bar **Typing · Lessons · Stats** |
| Tab keys | `<Tab>` / `<S-Tab>` cycle (normal mode). Stats months toggle moves from `<Tab>` to `m` |
| Size | Fixed: 80 columns; height = Stats' height (≈43 rows with the tab bar), or less on small terminals (content scrolls). Never resizes when switching tabs or finishing a test |
| Typing tab | Free practice only (words / phrases). Lessons mode, `l` and the header Lessons button are removed. Content vertically centered |
| Lessons tab | Opens on a lesson map (units, lessons, stars, locks, current). `Enter` starts a lesson in the tab; after it, back to the map or on to the next lesson. Replaces the `vim.ui.select` picker |
| Switching mid-test | The test is kept (text + what was typed) and its timer paused; typing again resumes it |
| Stats tab | Dashboard / Keystrokes / History sub-tabs + new **Lessons** panel |
| Wide stats layout | Dropped: no horizontal two-panel layout, no `Ctrl-T` pane cycling; `winlayout` ignored and documented as removed |
| Commands | `:Typr`, `:TyprLessons`, `:TyprStats` all kept, all open the same window (on Lessons / Stats for the last two) |
| Start tab of `:Typr` | `default_tab = "last"` (default) \| `"typing"` \| `"lessons"` \| `"stats"`; "last" = tab used last in this Neovim session, Typing the first time |

## 2. Window model

### 2.1 One window, one buffer per view

The window shows one **view** at a time; each view is its own scratch buffer, swapped in with `nvim_win_set_buf`:

| Tab | View(s) | Buffer filetype |
|---|---|---|
| Typing | `typing` | `typr` |
| Lessons | `lessons_map`, `lessons_typing` | `typrlessons`, `typr` |
| Stats | `stats` | `typrstats` |

Why one buffer per view instead of redrawing one buffer: in typing views the text the user types lives in **real buffer lines** (plus extmarks for the colored target text). A hidden buffer keeps all of it untouched, so "kept while away" (decision above) comes for free, and each view keeps its own volt layout (`volt.gen_data` is per buffer). Rejected alternative: a single buffer whose lines/extmarks are saved and restored on every switch — more code, more ways to lose typed text.

Window-local settings (`wrap`, `virtualedit`, `sidescrolloff`, highlight namespace via `nvim_win_set_hl_ns`, `FloatBorder`/`Normal` links) are set once on the window and survive buffer swaps. `cursorline` is turned on only while `lessons_map` is shown.

Buffers are created when the window opens (Stats first: its height sets the window's) and all deleted when it closes.

### 2.2 Tab bar

The tab bar is the window's **`winbar`** (checked: renders inside a floating window on Neovim 0.12 and takes one row of the window height). Benefits over a volt section: one implementation for all views, stays visible when Stats scrolls, no change to any view's row arithmetic.

```
 󰌌 Typing   Lessons   Stats                          <Tab> next tab
```

- Active tab: highlight `TyprTabActive` (linked to `PmenuSel`), others `TyprTab` (linked to `Comment`); right side hint in `Comment`.
- Mouse: each label is clickable (`%@v:lua.require'typr.window'.click_tab@`), when `mouse` is enabled.
- Rebuilt on every tab switch (`window.update_winbar()`).

### 2.3 Size and position

- Width: `state.w` = 80 (unchanged; Stats uses its current vertical layout, which already fits 80).
- Height: `H = min(H_stats, vim.o.lines - 5)` where `H_stats` is the tallest Stats sub-tab including the new Lessons panel (measured today: 40 lines for Dashboard/Keystrokes/History) plus the winbar; 5 = border (2) + command line + status line + 1 margin. Computed when the window opens and on `VimResized`.
- Centered in the editor, recomputed on `VimResized` (window config + dim backdrop size).
- **Small terminals**: views taller than `H` scroll (Stats, Lessons map). The Typing views must fit: their tallest content is 19 rows (9 lines + results), so the minimum supported terminal height is about 26 lines; below that, typing views also scroll (cursor follows the typed line, as Neovim does).

### 2.4 Vertical centering of typing views

A typing view's layout gets a top padding section. Its height is computed from the content height **with the results box** (`content + 2`), so the text does not jump when results appear at the end of a test:

```
pad = max(0, floor((H_view - (content_h + 2)) / 2))
```

`H_view` = window height minus winbar. `words_row` (where the typed lines start) is no longer a constant 4: it is read from the layout after `volt.gen_data` (`volt.state[buf].layout[i].row` of the `words` section).

## 3. Tabs

### 3.1 Typing tab

Free practice, same as today's `:Typr` minus lessons:

```
 󰌌 Typing   Lessons   Stats                          <Tab> next tab
                                                                       (padding)
  ┌──────────────────────────────────────────────────────────────────────────┐
  │  Symbols   Numbers   Random   Phrases                 Lines  3 * 6 * 9   │
  └──────────────────────────────────────────────────────────────────────────┘

  wave river roam react flow fruit female fate chin berry fate kitchen relax
  fierce efficient feature serenity tone position xylocarp bee hike donate

   ESC  or  q  - Quit    i  - Start                     CTRL   R  - Restart
                                                                       (padding)
```

- Header buttons: Symbols, Numbers, Random, Phrases, Lines (the Lessons button is removed; icon spacing can go back to two spaces).
- Keys unchanged: `i`, `<C-r>`, `s`, `n`, `r`, `p`, `3`, `6`, `9`. `l` is removed.
- `config.mode` becomes `"words" | "phrases"` only; `"lessons"` is ignored (treated as `"words"`).

### 3.2 Lessons tab

Two views; the tab remembers which one is shown.

**Map view** (`lessons_map`), shown first:

```
 Typing   󰌌 Lessons   Stats                          <Tab> next tab
  Lessons · layout:qwerty                          12/36 passed   ★ 27/108

  Home row                                                          4/5
    ✓  ★★★   1. F J                                        41 WPM   98%
    ✓  ★★☆   2. D K                                        33 WPM   97%
  ▶       3. S L                                         current
    🔒      4. A G H
    🔒      5. Review: Home row
  Top row                                                           0/6
    🔒      6. R U
    ...

   j/k  Move   Enter  Start   q  Quit
```

- One row per lesson, grouped under unit headers with passed/total. Columns: status (`▶` current, `✓` passed, `🔒` locked, blank = unlocked), best stars, number and title, best WPM/accuracy when played.
- Selection: `j`/`k` (also `<Down>`/`<Up>`) move between lesson rows (headers skipped), `gg`/`G` first/last, the selected row drawn with `Visual`. Opens with the current lesson selected and scrolled into view.
- `Enter` on an unlocked lesson (or any lesson with `lock = false`) switches to the typing view on that lesson; on a locked one shows a message in the hint row ("Pass the previous lessons first"), no `vim.notify`.
- Mouse click on a row selects it (volt clickables), double click/`Enter` starts.

**Typing view** (`lessons_typing`): exactly today's lessons mode (header with lesson/step/stars, keys row, step/lesson results, hints), in its own buffer, with these key changes:

| Key | Action |
|---|---|
| `<CR>` | after a step: next step; after a passed lesson: next lesson; after a failed one: retry |
| `<C-r>` | new text / retry step / retry lesson (unchanged) |
| `<BS>` or `L` | back to the map (an unfinished attempt is dropped, like closing the window today) |
| `i` | start typing |

After the last lesson of the curriculum, `<CR>` returns to the map.

### 3.3 Stats tab

Today's vertical layout with an extra sub-tab:

```
 Typing   Lessons   󰌌 Stats                          <Tab> next tab
  ┌───────────────┐ ┌──────────────┐ ┌─────────────┐ ┌────────────┐
  │   Dashboard  │ │  Keystrokes │ │   History  │ │ 󰌌 Lessons  │
  └───────────────┘ └──────────────┘ └─────────────┘ └────────────┘
  ...
```

- Sub-tab keys: `D`, `K`, `H` (unchanged), `L` for Lessons. The sub-tab bar must fit 76 columns (check with the 4th tab; shorten labels if needed).
- `m` toggles the activity months (was `<Tab>`).
- Removed: horizontal layout, `<C-t>` pane cycling, `state.horiz_i`, `state.winlayout`, `config.winlayout` (ignored).
- Redrawn every time the tab is shown (a finished test or lesson may have changed `state.data` / lesson progress).

**Lessons panel** (new, `stats/lessons.lua`), height ≤ the other panels:

```
  Lessons · layout:qwerty
  ┌────────────────────────────────────────────────────────────────────────┐
  │ Passed 12 / 36      Stars ★ 27 / 108      Current: Top row · E I       │
  └────────────────────────────────────────────────────────────────────────┘

  Home row      ████████████████████████████████████████████   5/5  ★ 13/15
  Top row       ██████████████░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░   2/6  ★  5/18
  Bottom row    ░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░   0/4
  Capitals      ...

  Attempts 31 · Time in lessons 0:42:10
  Keys missed most in lessons: e i r      (from the last attempt of each lesson)
```

- Source: `typrlessons` for the curriculum built from the current config (`lessons.order` + `kblayout`); progress for other curricula is not shown.
- New data needed: time in lessons → `progress.record` also accumulates `entry.total_secs` (backward compatible: missing = 0).

## 4. Typing sessions (engine refactor)

### 4.1 Problem

The typing engine is a set of globals: `state.buf`, `default_lines`, `ui_lines`, `stats`, `secs`, `timer`, `lastchar`, `linecount`, `words_row`, `words_row_end`, `h`, plus `lasttime` local to `init.lua`. Two typing views (Typing, Lessons) must exist at the same time, each with a test in progress, so the engine must become per-view.

### 4.2 Session object

New module `lua/typr/session.lua`:

```lua
session = {
  buf = <buffer>,
  name = "typing" | "lessons",
  gen_lines = function(session) -> lines,     -- text source (words/phrases, lesson step)
  on_finish = function(session),              -- save stats / lesson step
  linecount, default_lines, ui_lines,
  stats = { ... },                            -- today's state.stats
  secs, timer, lastchar, lasttime,
  paused = false, finished = false,
  words_row, words_row_end,
}
```

Functions currently in `utils.lua` that read or write test state become session functions taking the session as first argument: `gen_default_lines`, `gen_lines_diff` (pure, stays in utils), `count_correct_words`, `get_accuracy`, `char_accuracy`, `char_times_calc`, `start_timer`, `set_emptylines`, `on_finish`, `handle_test_end`, plus `attach` (today's `nvim_buf_attach` block from `init.lua`) and `reset` (today's `api.reset_test`).

Volt passes the buffer to every section function (`lines(buf)`), so section renderers find their session with `sessions.by_buf[buf]` instead of reading globals.

### 4.3 Global state after the refactor

```lua
state = {
  config, data, ns,                 -- unchanged
  w = 80, xpad = 2,
  win, dim_win, h,                  -- the one window and its fixed height
  tab = "typing" | "lessons" | "stats",
  last_tab,                         -- for default_tab = "last" (session lifetime)
  lessons_view = "map" | "typing",
  views = { typing = buf, lessons_map = buf, lessons_typing = buf, stats = buf },
  sessions = { typing = session, lessons = session, by_buf = { [buf] = session } },
  lesson = { ... },                 -- lesson session meta (unchanged from lessons feature)
  stats_view = { tab = "Dashboard", months_toggled = false },
}
```

`state.buf`, `state.statsbuf`, `state.winlayout`, `state.horiz_i`, `state.months_toggled`, `state.tab` (stats sub-tab) and the per-test fields are removed or moved. `require("typr.api")` functions keep working for user mappings (`config.mappings`) by acting on the Typing session.

### 4.4 Pause and resume

- Leaving a typing view (tab switch, lessons `<BS>`/`L`, map ↔ typing) while its session has started and not finished: stop the timer, `paused = true`.
- First keystroke after coming back (`on_lines` with `paused`): restart the timer, `paused = false`, and set `lasttime` to now so the first key's time in `char_times` doesn't include the time away.
- `secs` keeps counting whole seconds from where it stopped (the sub-second remainder at pause time is lost, same granularity as today).
- Not in scope: pausing when leaving insert mode inside the same view (today's behavior, timer keeps running, is unchanged).

## 5. Window module and commands

New module `lua/typr/window.lua` (replaces `M.open` in `init.lua` and `stats/init.lua`):

| Function | Purpose |
|---|---|
| `open(tab?)` | open the window (or focus it if open) on `tab`, else per `default_tab` |
| `show(tab)` / `next_tab()` / `prev_tab()` | switch tab: pause the leaving session, `nvim_win_set_buf`, redraw the view (Stats, map), update winbar, set `last_tab` |
| `show_lessons_view("map" \| "typing")` | switch inside the Lessons tab |
| `close()` | close window + backdrop, delete all view buffers, stop timers, drop an unfinished lesson attempt |
| `resize()` | `VimResized`: recompute `H`, window + backdrop config, recenter, re-layout views |
| `click_tab(minwid)` | winbar mouse handler |

Commands (`plugin/typr.lua`), all calling `window.open`:

| Command | Opens on |
|---|---|
| `:Typr` | `config.default_tab` (`"last"` → last tab of this session, Typing the first time) |
| `:TyprLessons` | Lessons (map view, or the lesson in progress if one is unfinished) |
| `:TyprStats` | Stats |

Running a command while the window is open switches its tab instead of opening a second window. `require("typr").open()` and `require("typr.stats").open()` stay as wrappers.

### 5.1 Mappings

All normal mode, buffer-local, set when a view buffer is created:

| Scope | Keys |
|---|---|
| every view | `<Tab>` / `<S-Tab>` next / previous tab, `q` / `<Esc>` close (volt), `<C-t>` mapped to next tab (volt's default `<C-t>` cycles buffers by window and would break with several buffers in one window) |
| Typing | `i`, `<C-r>`, `s`, `n`, `r`, `p`, `3`, `6`, `9`, `o` (no-op, as today); insert `<CR>` no-op |
| Lessons map | `j`/`k`/`<Down>`/`<Up>`, `gg`/`G`, `<CR>` |
| Lessons typing | `i`, `<C-r>`, `<CR>`, `<BS>`, `L`; insert `<CR>` no-op |
| Stats | `D`, `K`, `H`, `L`, `m` |

`config.mappings(buf)` and `config.on_attach(buf)` are called for **each typing buffer** (Typing and Lessons typing), so user settings like disabling autopairs apply to both.

## 6. Configuration changes

```lua
default_tab = "last", -- "last" | "typing" | "lessons" | "stats"
-- removed: winlayout (ignored if set)
-- mode: "words" | "phrases" ("lessons" ignored)
```

Everything else unchanged, including `config.lessons`.

## 7. Code structure

### New

| File | Responsibility |
|---|---|
| `lua/typr/window.lua` | window, backdrop, tabs, winbar, view buffers, resize, close |
| `lua/typr/session.lua` | typing engine per view (see 4.2) |
| `lua/typr/lessons/map.lua` | lesson map view: layout, selection, mappings |
| `lua/typr/stats/lessons.lua` | Stats Lessons panel |

### Changed

- `init.lua`: `setup` unchanged; `open` → `window.open "typing"`; attach code moves to `session.lua`.
- `utils.lua`: text generation (`words_to_lines`, `phrases_to_lines`, `gen_word`, `gen_lines_diff`) stays; per-test functions move to `session.lua`.
- `api.lua`: acts on `state.sessions.typing`; `toggle_lessons` removed; lessons guards removed (lessons no longer share the Typing session).
- `mappings.lua`: split per view (or one function per view).
- `ui/init.lua`, `ui/layout.lua`: sections take `buf` → session; top padding section; Lessons button and `lessonkeys` move to a lessons typing layout (`lessons/layout.lua`).
- `lessons/init.lua`: no mode enter/leave; `open` → `window.open "lessons"`; `continue`/`restart` act on the lessons session; `on_close` dropped attempt logic kept.
- `lessons/ui.lua`: `pick` (vim.ui.select) removed, replaced by the map view.
- `stats/init.lua`: becomes a view builder; `stats/layout.lua`: vertical only, plus Lessons sub-tab.
- `lessons/progress.lua`: `entry.total_secs`.
- `plugin/typr.lua`: commands call `window.open`.

## 8. Implementation phases

1. ✅ **Sessions**: move the typing engine into `session.lua` with one session for the current window. No visible change; existing e2e test passes (adjusted to the new state paths).
   - Done: `lua/typr/session.lua` (`session.new`, `Session:reset/attach/finish/...`, `session.get(buf)`); one session (`require("typr").typing_session()`, kept in `state.sessions.typing` across window open/close so the line count survives) shared by words / phrases / lessons until phase 3. `words_row` is now read from the layout. `stats.utils.save(stats, secs)` takes the test instead of reading globals.
   - Also fixed: the first key of every test was timed from `lasttime = 0` (time since Neovim started) and added to that key's average speed; the first key is now not timed.
2. ✅ **Window shell**: `window.lua`, winbar tab bar, view buffers for Typing and Stats in one fixed-size window, `<Tab>`/`<S-Tab>`, `default_tab`, commands, `VimResized`, typing view centering. Stats vertical-only, `m` for months, horizontal layout removed.
   - Done: `lua/typr/window.lua` (`open`, `show`, `next_tab`/`prev_tab`, `resize`, `close`, `winbar`); tabs Typing and Stats (Lessons stays a mode of Typing until phase 3; `:TyprLessons` opens the Typing tab in lessons mode). View buffers are created when the window opens (not lazily): the Stats buffer first, since the tallest Stats sub-tab sets the window height (`state.stats_h`).
   - `state.h` = text rows (window height minus the winbar). `Session:initialize_volt(true)` computes the top padding (`pad` section in `ui/layout.lua`) keeping 2 rows for the results box; `Session:finish()` keeps the padding, so the text never moves. Tests no longer resize the window (`api.set_linecount` / `api.restart` are `Session:reset()`).
   - `VimResized`: new size and position; the Typing view is re-centered only if its test has not started.
   - Typr no longer calls `volt.mappings`: `q` / `<Esc>` / `<Tab>` / `<S-Tab>` / `<C-t>` are mapped per view, and the window's `WinClosed` closes everything (backdrop, views, timers).
   - Stats: `stats/init.lua` builds the view (`create_view`, `refresh` on every show), `stats/layout.lua` is the vertical layout only (`.subtabs` = names), sub-tab and months state in `state.stats_view`. Highlights for Stats are set after the views exist (they mix volt's `ExRed`/`ExGreen`..., defined once volt has run).
3. ✅ **Lessons tab**: lessons move out of the Typing tab into their own session/buffer; map view; `<BS>`/`L` back to the map; remove `l`, the Lessons button and the `vim.ui.select` picker.
   - Done: `lessons.session()` (its own typing session, layout `lessons/layout.lua`), `lessons.create_view()` (typing view, keys `<CR>` `<C-r>` `<BS>` `L`), `lessons/map.lua` (map view, `create_view` / `refresh`). `window.show_lessons_view("map" | "typing")`; `state.lessons_view` remembers which one the tab shows. `Session:create_view()` / `Session:user_hooks()` build both typing views (`config.mappings` / `on_attach` run for each).
   - Typing tab: free practice only. `config.mode = "lessons"` falls back to words; header buttons restored to upstream; `api` has no lessons guards.
   - Differences from the mockup in 3.2: the map's key hints are on the second row (under the summary) instead of at the bottom, so they stay visible when the list scrolls; status icons are Nerd Font glyphs (play / check / lock) instead of emoji (emoji width varies between terminals); the selected row is drawn with `Visual` (no `cursorline`); mouse selection of rows is not implemented.
4. ✅ **Pause / resume** on view switches.
   - Done: `window.show()` calls `Session:pause()` on the view it hides (timer stopped if a test is in progress). The next keystroke in that test restarts the timer with a 1 s delay (no extra second counted) and skips timing that key (`lasttime = 0`), so neither WPM nor per-key times include the time away. `Session:in_progress()`, `Session:resume_position()`.
   - Also fixed: `i` always put the cursor back at the start of the first line, so continuing a test after `<Esc>` (or now after a tab switch) typed over it; it now continues after the last typed character (or at the start of the next line).
   - Resize (9): typing views are re-laid out unless a test is in progress; a finished test (results shown) is re-laid out too.
5. ✅ **Stats Lessons panel** (+ `total_secs` in progress).
   - Done: `lua/typr/stats/lessons.lua` (title + curriculum key, summary box: passed, stars, current lesson; one bar per unit with passed/total and stars; attempts and time in lessons; keys missed most in the last attempt of each lesson), sub-tab `󰑴 Lessons`, key `L`. `progress.record` accumulates `entry.total_secs`.
   - Sub-tabs now have different heights: switching sub-tab (and refreshing the tab) clears the Stats buffer's extmarks before redrawing, otherwise rows of a taller sub-tab stayed under a shorter one.
6. ✅ **Tests and docs**: update `tests/e2e.lua` (tabs, views, pause, map navigation, single window), README (one window, tabs, `default_tab`, `winlayout` removed), `CLAUDE.md`, this spec.
   - Tests were updated in each phase (`tests/e2e.lua` covers all tabs, views, pause / resume, the map, the Stats Lessons panel, resize, close / reopen, `default_tab`); this phase updated README, `tests/README.md`, `CLAUDE.md` and both specs.

## 9. Edge cases

- Command run while the window is open → switches tab, never a second window.
- Window closed with `:q` / `:close` / `<C-w>c` → `WinClosed` closes everything (backdrop, all view buffers, timers).
- Lesson attempt unfinished when the window closes → dropped (unchanged). Typing test unfinished → dropped.
- Tab switch in insert mode: `<Tab>` is only mapped in normal mode; in insert mode it inserts a tab (counted as a wrong char, as today).
- Terminal shorter than ~26 lines: typing views scroll (2.3).
- Terminal resized while a test is in progress: the window is resized, the view's padding is kept until the test ends (typed lines don't move); views without a test in progress are re-centered.
- `config.mode = "lessons"` from an older config → treated as `"words"`; `winlayout` set → ignored.
- Lesson progress / stats changed by a test → Stats and the map redraw when shown.
- `volt.mappings` `<C-t>` buffer cycling → overridden (5.1).

## 10. Out of scope

- Pausing on InsertLeave within a view.
- Configurable window size.
- Showing progress of other curricula (other layouts / orders) in Stats.
- Keyboard-only clickable tab bar (mouse only via winbar; keys are `<Tab>`/`<S-Tab>`).
