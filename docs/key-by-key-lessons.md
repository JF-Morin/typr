# Key-by-Key Lessons — Feature Spec

Status: implemented (phases 1–7) · Branch: `feature/KeyByKeyLessons`

## 1. Summary

Add a Typing.com-style **lesson curriculum** to typr. Keys are introduced a few at a time through a fixed sequence of lessons grouped into units. Each lesson has several steps (new-key drill → combos → words → test). A lesson is passed when the user's speed and accuracy meet configurable thresholds, which unlocks the next lesson. Text adapts to the user by emphasising new and weak keys. Everything works offline; progress is stored locally.

### Decisions

| Topic | Decision |
|---|---|
| Concept | Fixed curriculum (units → lessons → steps), progressive unlocking by speed + accuracy |
| Key order | User-configurable: `"layout"` (derived from `config.kblayout`, home row first) or `"frequency"` (English letter frequency) |
| Text | Reuse `words.lua` / `phrases.lua`, plus new bundled lesson word lists and procedural generators |
| Entry | Both: a **Lessons** mode inside `:Typr` and a `:TyprLessons` command |
| Unlocking | Configurable accuracy + WPM thresholds; 1–3 stars |
| Lesson structure | Multi-step: Drill → Combos → Words → Test |
| Scope | Letters, Shift/capitals, punctuation, numbers & symbols |
| Persistence | **Separate progress file** (`typrlessons`) **plus** per-key results fed into the existing `typrstats` (per-key accuracy/speed only, never WPM/history/activity) |

## 2. Curriculum

### 2.1 Units

Units run in this order (each can be disabled via `config.lessons.units`). Every unit ends with a **Review** lesson covering all keys of the unit (Words + Test steps only). The allowed character set is cumulative: each lesson may use everything introduced before it.

1. **Letters** (sub-units depend on order mode, see 2.2)
2. **Capitals**: introduces Shift. Lessons: left-hand capitals (typed with right Shift), right-hand capitals (left Shift), Review. Hand = layout column 1–5 (left) / 6–10 (right) from `config.kblayout`.
3. **Punctuation**: `. ,` · `; :` · `' "` · `? ! -` · Review
4. **Numbers**: by finger, same pairing as letters: `4 7` · `3 8` · `2 9` · `1 0` · `5 6` · Review
5. **Symbols**: `( )` · `[ ] { }` · `< > =` · `+ * / _` · `@ # $ %` · `^ & ~ | \ ` `` ` `` · Review

Numbers/symbols are not layout-specific (the layout tables only describe the 3 letter rows); they are taught by character.

### 2.2 Letter ordering

Only lowercase letters `[a-z]` from the layout are used for the letter unit; layout punctuation (`;` `,` `.` `/` `'`) is taught in the Punctuation unit. All built-in layouts contain all 26 letters; for a custom table, letters missing from it are appended in frequency order.

**`order = "layout"`**: walk rows **home → top → bottom**; within a row, take columns in finger order `4,7, 3,8, 2,9, 1,10, 5,6` (index, middle, ring, pinky, then index reach). Skip non-letters, chunk the resulting letters into **pairs**. A trailing single letter joins the previous lesson. Each row is a sub-unit with its own Review.

Example qwerty:
- Home row: `f j` · `d k` · `s l` · `a g h` · Review
- Top row: `r u` · `e i` · `w o` · `q p` · `t y` · Review
- Bottom row: `v m` · `c x` · `z b n` · Review

**`order = "frequency"`**: `e t a o i n s h r d l c u m w f g y p b v k j x q z`, in pairs (13 lessons), grouped into sub-units of 4 lessons, each followed by a Review. A leftover set of a single lesson joins the previous set (so: 4 + 4 + 5 lessons).

**Custom**: `order` may also be a list of strings, each string being one lesson's new keys (e.g. `{ "fj", "dk", ... }`). Keys already taught are skipped; letters the list does not cover are appended (in frequency order, in pairs) so later units only use taught keys. Grouped like frequency order.

Invalid config (unknown `order` or `kblayout`, empty or non-string custom list, every unit disabled) raises an error prefixed `typr:`.

Disabling a unit removes its lessons but **not** its keys: later units still use them (e.g. with `letters = false`, the Capitals lessons still use lowercase letters).

### 2.3 Lesson IDs

IDs are stable within a curriculum: `<unit>-<n>` (e.g. `letters-3`, `letters-review-1`, `capitals-2`, `symbols-review`). Progress is stored per curriculum key, so switching order or layout keeps separate progress and nothing is lost:

- `layout:<kblayout name>` (`layout:custom` when `kblayout` is a table)
- `frequency:any`
- `custom:<keys joined with ",">` for a custom order

Default qwerty curriculum (36 lessons):

```
Home row:    F J · D K · S L · A G H · Review
Top row:     R U · E I · W O · Q P · T Y · Review
Bottom row:  V M · C X · Z B N · Review
Capitals:    Left-hand capitals · Right-hand capitals · Review
Punctuation: . , · ; : · ' " · ? ! - · Review
Numbers:     4 7 · 3 8 · 2 9 · 1 0 · 5 6 · Review
Symbols:     ( ) · [ ] { } · < > = · + * / _ · @ # $ % · ^ & ~ | \ ` · Review
```

### 2.4 Curriculum data shape

`curriculum.build(opts)` / `curriculum.from_config(config)` returns:

```lua
{
  key = "layout:qwerty",
  units = { { id = "letters.home", kind = "letters", title = "Home row", lessons = { ... } }, ... },
  lessons = { ... },  -- flat list in play order
  by_id = { ["letters-1"] = lesson, ... },
}
-- lesson:
{
  id = "letters-2", index = 2, title = "D K",
  unit = "letters.home", unit_title = "Home row", kind = "letters",
  new_keys = { "d", "k" },
  allowed = { "f", "j", "d", "k" }, allowed_set = { f = true, ... },  -- cumulative, includes new_keys
  review = false, review_keys = nil,  -- review lessons: new_keys = {}, review_keys = keys of the unit
  steps = { "drill", "combos", "words", "test" },  -- reviews: { "words", "test" }
}
```

`curriculum.next(curriculum, id)` returns the following lesson (or `nil` at the end).

## 3. Lesson steps & text generation

Each (non-review) lesson has 4 steps. Each step is a normal typr test (same diffing, timing and `on_finish` path), with its own line count.

| Step | Default lines | Content |
|---|---|---|
| 1. Drill | 1 | Only the new keys: repeated groups of 3–5 chars, e.g. `fff jjj fjf jfj` |
| 2. Combos | 2 | Groups of 2–5 chars from the allowed set, each containing ≥1 new key |
| 3. Words | 2 | Real words built only from allowed chars, biased toward words containing new keys |
| 4. Test | 3 | Sentence-like text from allowed words (and filtered `phrases.lua` once enough keys are known) |

**Invariant:** generated text only ever contains allowed characters plus space. A helper `textgen.is_allowed(str, set)` enforces this, and every generator output passes through it.

### 3.1 Word sources

- `lua/typr/constants/words.lua` (existing, ~1.4k lowercase words).
- **New** `lua/typr/constants/lesson_words.lua`: ~2.7k common English words of 1–7 letters, many of them short home-row words (`sad`, `lad`, `ask`, `flask`, `salad`, …), so early lessons have real words. Also `proper` (120 capitalised names, places, days, months) for the Capitals unit and `contractions` (`don't`, `it's`, `I'm`, …) for the apostrophe lesson. Merged with `words.lua` and de-duplicated at runtime.
- **New** `lua/typr/constants/code_snippets.lua`: ~130 code-like tokens without spaces for the Symbols unit (`foo()`, `arr[i]`, `{x:1}`, `a<=b`, `my_var`, `#tag`, `$HOME`, `x->y`, …).
- `lua/typr/constants/phrases.lua` (existing): whole phrases, used only in the Test step of **review** lessons, and only phrases made of allowed characters that contain at least one key of the unit.

Generated once and committed; the plugin never fetches anything at runtime.

### 3.2 Fallbacks

If fewer than `min_word_pool` (default 15) distinct words match the allowed set, words are mixed with **pseudo-words** in proportion (`#pool / min_word_pool` real words): random 2–6 char strings over the allowed letters, weighted (see 3.3), with at least one new key and never 3 identical keys in a row. Lessons whose letters form almost no words (e.g. qwerty `F J`, `D K`, `S L`) therefore use pseudo-words for Words/Test.

### 3.3 Weighting

When picking characters (Drill/Combos/pseudo-words) and words (Words/Test), each allowed key has a weight:

- new keys of this lesson: ×3 (review lessons: the unit's keys ×2), always on
- adaptive (`lessons.adaptive`, default on):
  - keys missed in the user's previous attempt at this lesson (`key_misses` in progress): ×2, so a retry focuses on mistakes
  - keys with global `char_accuracy < 90` in typrstats: ×1.5
- everything else: ×1

Words are scored `1 + Σ (weight − 1)` over their distinct letters and sampled proportionally. Measured on qwerty `R U`: ~70% of words contain a new key; marking `g` as missed raises its share from ~32% to ~40%.

### 3.4 Per-step, per-unit content

| Unit | Drill | Combos | Words | Test |
|---|---|---|---|---|
| Letters | `fff`, groups of 3–5 new keys | groups of 2–5 allowed letters, ≥1 new key | real words / pseudo-words | same as Words (no capitals or punctuation unlocked yet) |
| Capitals | new capital + 1–3 letters (`Fjd`) | short real word starting with an unlocked capital | words, capitalised 80% when starting with a new capital (35% otherwise), 15% proper names | sentences (see below) |
| Punctuation | short letter group + new mark (`dsl,`, `"ab"`, contraction) | short word + unit mark | words, 40% with a unit mark, 10% contractions | sentences |
| Numbers | groups of 2–4 new digits | groups of 2–4 unit digits, ≥1 new | words + 35% numbers of 1–4 digits (10% decimals once `.` is known) | sentences |
| Symbols | groups of new symbols (`()`) or a word wrapped/joined with one (`(ab)`, `ab_cd`) | short word + unit symbol | 35% snippets (×3 if they contain a new symbol), 45% words with a symbol, rest words | sentences |

Marks are attached the way they are typed: `.,;:?!%` after a word, `@#$~` before, brackets/quotes around (closing bracket only when it is unlocked), `'` as a contraction or `word's`, and `- = + * / _ & | ^ \` joining two words.

**Sentences** (Test step, every unit after Letters): 4–9 tokens from the unit's Words generator; first word capitalised when its capital is unlocked; 12% chance of `,` after a token when unlocked; ends with `.`/`?`/`!` when unlocked (`.` most often, new marks ×3). Review lessons replace 25% of sentences with a whole phrase (3.1).

### 3.5 Lines

`textgen.generate(lesson, step, opts)` returns `opts.lines` lines of at most `opts.width` (default 76 = `state.w_with_pad`) characters, single spaces between tokens, a trailing space on every line but the last (as `utils.words_to_lines` does). Every token is checked against the allowed set; one that fails is dropped and counted in `textgen.rejected` (must stay 0). Options: `lines`, `width`, `rng` (defaults to `math.random`), `adaptive`, `key_misses`, `char_accuracy`, `min_word_pool`.

## 4. Scoring, passing and stars

The lesson result is the **aggregate over all steps**: WPM = correct chars / 5 / total seconds × 60; accuracy = correct chars / total chars. Per-step results are also shown.

- **Pass (1★)**: `accuracy ≥ min_accuracy` and `wpm ≥ min_wpm`
- **2★ / 3★**: meet the `stars[1]` / `stars[2]` thresholds
- Thresholds can be overridden per unit (e.g. symbols are slower).

Pass → the next lesson in the curriculum is unlocked. Fail → nothing unlocks; the retry regenerates text weighted toward the keys missed in that attempt. The **current** lesson is always the first lesson (in curriculum order) not passed yet, or the last lesson once everything is passed; it is recomputed after every result, so replaying an old lesson never moves it backwards. Replaying a passed lesson and failing does not un-pass it.

**Best** result: highest stars, then highest WPM, then highest accuracy. Failed attempts are kept as best (0★) until a pass replaces them. With `lock = false`, every lesson is selectable regardless of progress. The first lesson is always unlocked.

Implemented in `lua/typr/lessons/progress.lua`:

| Function | Purpose |
|---|---|
| `load(path) -> data, warning` | read `typrlessons`; missing → fresh; unreadable → moved to `<path>.corrupt`, fresh data + warning |
| `save(path, data)` | write JSON to `<path>.tmp` then rename (never leaves a half-written file); creates the directory |
| `get(data, curriculum) -> cs` | progress of one curriculum (by `curriculum.key`), created on first use, `current` recomputed |
| `reset(data, curriculum)` | forget one curriculum's progress |
| `is_unlocked(cs, curriculum, id, lock)` | lock rules above |
| `current(cs, curriculum)` | first lesson not passed |
| `thresholds(cfg, kind)` / `stars(result, cfg, kind)` | pass bar with per-unit overrides; 0–3 stars |
| `aggregate(steps)` | step results `{ correct, total, secs, misses }` → `{ wpm, accuracy, secs, key_misses }` |
| `record(cs, curriculum, id, result, cfg)` | store an attempt; returns `{ stars, passed, new_best, unlocked, current }` |
| `best_stars(cs, id)` | for the lesson picker |

## 5. User interface

> **Superseded by the unified window** (`docs/unified-window.md`): lessons now have their own tab with a lesson map (replacing lessons mode in the typing window, the `l` toggle and the `vim.ui.select` picker), `L` / `<BS>` go back to the map, and progress is shown in Stats → Lessons. The lesson typing view below (header, keys row, results, hints, `<CR>` / `<C-r>`) is unchanged.

### 5.1 Entry points

- `:Typr`: new header button **Lessons** (key `l`) toggles `config.mode = "lessons"`, like `p` for Phrases. Entering lessons mode turns off symbols/numbers/random and ignores the Lines buttons (steps set their own line count).
- `:TyprLessons`: opens the Typr window directly in lessons mode on the current lesson (first unpassed unlocked lesson).
- `L` (in lessons mode): lesson picker via `vim.ui.select` (works with any picker plugin). Entries: `▶` current, `✓` passed, `🔒` locked, best stars, number and title, e.g. `✓  ★★☆  2. Home row · D K`. Choosing a locked lesson (with `lock = true`) shows a warning and changes nothing.

### 5.2 Lessons-mode window

```
┌──────────────────────────────────────────────────────────────────────────┐
│ 󰌌  Lesson 1/36  Home row · F J  ★★★                        Step 4/4 Test │   header: lesson, best stars, step
└──────────────────────────────────────────────────────────────────────────┘

ffjfjf fjffjj fj jjff fjfjf jfj jj jfjf fjjf jjf jf jjfj jjfjjf jfjfjf jjfj    text of the step (1–3 lines)

Keys  f j                                                  ■ new  ■ weak      keys row
┌──────────────────────────────────────────────────────────────────────────┐
│ Lesson:  32 WPM   Accuracy 98%   41s                ★★☆  Passed  New best │   results
└──────────────────────────────────────────────────────────────────────────┘
 Enter  Next: D K   L  Lessons   q  Quit                                         hints
```

- **Keys row** (new layout section `lessonkeys`, after the text so `words_row` is unchanged; no lines outside lessons mode): the current unit's keys learned so far, in the order they were introduced, new keys (review: the unit's keys) green, keys with overall accuracy < 90% red. Earlier units are summarised (`a-z A-Z . , ; …`).
- **Results**: after a step, the normal results box labelled `Step n/4:`; after the last step it is replaced by the lesson box (aggregate WPM, accuracy, time, stars, Passed / Not passed, New best) with the same height.
- In words mode the header gets a `󰌌 Lessons` button; to fit, every header button now has one space after its icon instead of two.

### 5.3 Between steps / end of lesson

- After a step: the existing `stats` section shows that step's WPM/accuracy; the bottom row shows `Enter - Next step   CTRL R - Retry step   q - Quit`.
- After the last step: `Enter - Next: <next lesson>` when passed, `Needs 94% & 15 WPM  Enter - Retry` otherwise.
- While typing: `i - Start   CTRL R - New text   L - Lessons   l - Leave   q - Quit`. All hint rows fit the 76-column text width.

### 5.4 Mappings (normal mode, buffer-local)

| Key | Lessons mode | Other modes |
|---|---|---|
| `l` | leave lessons (back to the previous mode and line count) | enter lessons at the current lesson |
| `<CR>` | after a step: next step; after a lesson: next lesson if passed, the same lesson again if failed. Enters insert mode | default `<CR>` |
| `<C-r>` | while typing: new text for the step; after a step: retry it (its result is dropped); after a lesson: retry the whole lesson | unchanged |
| `p` | leave lessons straight into phrases | unchanged |
| `s` `n` `r` `3` `6` `9` | ignored (steps set their own text and line count) | unchanged |
| `L` | lesson picker | — |

Closing the window drops an unfinished attempt (per-key stats of finished steps are already saved); the next open starts the current lesson from step 1. `:TyprLessons` opens the window in lessons mode, or switches an open window to it. Lessons mode persists for the session like phrases does: `:Typr` afterwards opens in lessons mode until `l` is pressed.

### 5.5 Implementation notes (phase 5)

- `api.reset_test()` starts a new test in the open window: `reset_vars`, new text, `initialize_volt`, then **reads the window height back from volt** (`volt.state[buf].h` is the sum of the layout sections' line counts) instead of adding/removing rows by hand, so it is right after a finished test and when the line count changes.
- `utils.on_finish` calls `lessons.on_step_finish()` in lessons mode **before** the redraw (so results are drawn) and skips `stats.utils.save()`; `utils.char_accuracy` now also stores `stats.char_misses` (wrong count per expected char), which becomes the lesson's `key_misses`.
- `lessons.gen_lines()` (= `utils.mode_funcs.lessons`) sets `state.linecount` from `config.lessons.lines[step]` before generating.
- `utils.set_emptylines` now also clears typr's extmark namespace. Replacing all buffer lines moved the extmarks of rows that no longer exist onto the last row, where they were drawn over the new bottom row whenever the window shrank (already the case on `<C-r>` in normal tests, invisible there because the old and new rows were identical). Every caller redraws all sections right after.
- Testing: headless end-to-end test drives an embedded nvim over RPC with `nvim_input`, **one key per round-trip**. Neovim inserts queued keys as a single change, so typing a whole line at once never triggers typr's end-of-line detection (which runs per keystroke); a real keyboard is fine.

## 6. Persistence

### 6.1 Progress file (new)

`config.lessons.filepath` (default `stdpath("data") .. "/typrlessons"`), plain JSON via `vim.json` + `io` (no bytecode wrapping), with a `version` field for future migrations. Missing or corrupt file → fresh progress (first lesson of each curriculum unlocked).

```lua
{
  version = 1,
  curricula = {
    ["layout:qwerty"] = {
      current = "letters-3",
      lessons = {
        ["letters-1"] = {
          unlocked = true,
          passed = true,
          attempts = 3,
          last_played = 1765000000,           -- os.time()
          best = { wpm = 24, accuracy = 97, stars = 2 },
          key_misses = { f = 1, j = 3 },      -- from last attempt, feeds adaptive weighting
        },
      },
    },
  },
}
```

`current` is stored for convenience but always recomputed on load. Progress for lessons no longer in the curriculum (a unit disabled) is kept and reappears when the unit is enabled again. Saved after each lesson completion (not per step). An API function `require("typr.lessons").reset_progress()` clears the current curriculum after a `vim.fn.confirm`.

### 6.2 Feeding typrstats (per-key only)

Lesson steps update **only** `char_accuracy`, `char_times` and `char_stats` in `typrstats`, so the Keystrokes heatmap reflects lesson practice. They do **not** touch `times`, `wpm`, `rawpm`, `accuracy`, `*_hist`, `test_history`, `word_stats`, `total_secs` or `activity` (drills would skew them).

Required refactor of `lua/typr/stats/utils.lua`:

- Split `save()` into `save_key_stats(stats)` (per-char) and `save_test_stats(stats)` (everything else). Normal tests call both; lessons call only `save_key_stats` after each step.
- Fix the per-key averaging, which today is weighted by the global test count (`times`). Lessons make that worse, and `char_times` currently computes `(old + new) / times`, which is incorrect. Add `char_accuracy_counts[char]` and `char_times_counts[char]` (number of saved results that included that char; two tables because the two maps cover different chars) and use them as weights. `char_accuracy` is now rounded instead of floored, so a key can climb back to 100%.
- Make `restore_stats()` merge defaults into the decoded data (`vim.tbl_deep_extend("keep", decoded, gen_default_stats())`) so new fields work for existing users' files. Migration when the counts are missing: accuracy counts = `data.times` (the old weighting); times counts = 1, since the old `char_times` values were miscalculated and should be corrected quickly by new results.
- Fix `utils.char_accuracy()`: keys that were never typed correctly in a test were not recorded at all (and showed as 100% in the heatmap). They are now recorded with their real accuracy (0%).

✅ Phase 1 is implemented.

## 7. Configuration

Added under `state.config` (merged by `setup()`):

```lua
lessons = {
  order = "layout",          -- "layout" | "frequency" | { "fj", "dk", ... }
  units = { letters = true, capitals = true, punctuation = true, numbers = true, symbols = true },
  min_accuracy = 94,
  min_wpm = 15,
  stars = {                  -- thresholds for 2★ and 3★
    { accuracy = 97, wpm = 25 },
    { accuracy = 99, wpm = 35 },
  },
  thresholds = {             -- per-unit overrides of min_accuracy / min_wpm
    symbols = { min_wpm = 10 },
  },
  lines = { drill = 1, combos = 2, words = 2, test = 3 },
  adaptive = true,
  lock = true,               -- false = all lessons selectable
  min_word_pool = 15,
  filepath = vim.fn.stdpath "data" .. "/typrlessons",
},
```

`config.mode` accepts `"lessons"` in addition to `"words"` / `"phrases"`.

## 8. Code structure

### New modules

| File | Responsibility |
|---|---|
| `lua/typr/lessons/init.lua` | Session controller: `open()` (for `:TyprLessons`), `start(lesson_id)`, `gen_lines()` (registered in `utils.mode_funcs.lessons`), `on_step_finish()`, `next()`, `retry_step()`, `pick()`, `reset_progress()` |
| `lua/typr/lessons/curriculum.lua` | `build(config) -> { key, units = { { id, title, lessons = { { id, title, new_keys, allowed, kind, steps } } } } }`, pure and deterministic |
| `lua/typr/lessons/textgen.lua` | Step generators (drill/combos/words/test × unit kind), weighting, pseudo-words, `is_allowed` |
| `lua/typr/lessons/progress.lua` | Load/save `typrlessons`, unlock logic, stars, best-result merge |
| `lua/typr/lessons/ui.lua` | Lesson header lines, step/lesson result lines, picker entries |
| `lua/typr/constants/lesson_words.lua` | Bundled word + proper-noun lists |
| `lua/typr/constants/code_snippets.lua` | Symbol-unit tokens |

### Changes to existing files

- `plugin/typr.lua`: add `:TyprLessons`.
- `state.lua`: `config.lessons` defaults; runtime `state.lesson = { id, step_i, step_results = {}, curriculum }`; `reset_vars()` leaves `state.lesson` alone (only test vars reset).
- `utils.lua`: `mode_funcs.lessons`; generalise line filling to accept a token generator; `on_finish` branches on `config.mode == "lessons"` to call `lessons.on_step_finish()` (computes the same stats, then `save_key_stats` instead of `save`).
- `api.lua`: `toggle_lessons()`. Add a shared `reset_test({ linecount })` that combines the height handling from `restart()` (undo the +2 from `on_finish`) and `set_linecount()` (resize + `initialize_volt` + redraw), used between steps since line counts differ per step.
- `ui/init.lua`: `headerbtns` gets a **Lessons** button and renders `lessons.ui.header()` in lessons mode; `stats` renders step/lesson results in lessons mode; `mappings` shows lesson hints.
- `mappings.lua`: `l`, `L`, `<CR>` (normal mode, lessons mode only). The existing insert-mode `<cr>` no-op stays.
- `stats/utils.lua`: refactor described in 6.2.
- `README.md`: document `:TyprLessons`, mappings, config, and recommend disabling autopairs in the `typr` filetype for the Symbols unit (via `on_attach`).

## 9. Implementation phases

1. ✅ **Stats refactor**: split `save()`, add `char_counts`, fix averaging, default-merge on restore. Check that normal tests behave the same and an old `typrstats` file loads.
2. ✅ **Curriculum builder** (+ `config.lessons` defaults in `state.lua`): `curriculum.build` for layout/frequency/custom across all built-in layouts. Check headless: `nvim --headless -u NONE --cmd "set rtp+=." -c "lua print(vim.inspect(require('typr.lessons.curriculum').build({order='layout', kblayout='qwerty', units={...}})))" -c q` (needs a config stub, since `typr.state` is not loaded here).
3. ✅ **Word lists + textgen**: generate and commit `lesson_words.lua` / `code_snippets.lua`; implement generators. Check headless that the allowed-set invariant holds for every lesson × step over many samples.
4. ✅ **Progress**: `progress.lua` load/save/unlock/stars, round-trip tested headless.
5. ✅ **Session controller + integration**: lessons mode in `:Typr`, step flow, `reset_test`, `:TyprLessons`.
6. ✅ **UI**: header, results, picker, mappings.
7. ✅ **Docs**: README + config docs; update `CLAUDE.md` architecture notes.

## 10. Edge cases

- Lesson 1 has only 2 letters → Words/Test use pseudo-words (3.2).
- Custom `kblayout` table missing letters → appended in frequency order (2.2).
- Closing the window mid-lesson discards that attempt (no progress write); per-key stats from finished steps are already saved.
- Changing `order`/`kblayout` switches to a separate curriculum progress record (2.3).
- Autopair plugins break symbol typing → README note (`on_attach`).
- Window too narrow: lines use `state.w_with_pad` as today; no change.

## 11. Out of scope (v1)

- Lesson progress panel in `:TyprStats`.
- Placement test / skipping ahead automatically.
- Non-English word lists or layout-specific numbers/symbols (e.g. AZERTY's shifted number row).
- Timed or game-style lessons.
