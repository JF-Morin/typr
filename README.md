# Typr

A Neovim plugin for practice typing with a very beautiful dashboard.

![typr](https://github.com/user-attachments/assets/4426d1c4-c4d3-4da7-987a-3b4c4395a4b5)
![typrstats](https://github.com/user-attachments/assets/b1653de3-05f3-4b90-b35e-9341eed8bf3e)
![typrstats vertical](https://github.com/user-attachments/assets/1ca824a0-5227-48c4-991c-f793cf62074a)

# Install

- Users which used typr before, delete your previous typrstats file.

```lua
{
    "nvzone/typr",
    dependencies = "nvzone/volt",
    opts = {},
    cmd = { "Typr", "TyprStats", "TyprLessons" },
}
```

- Note: Activity UI is still WIP so dont expect it to work.

# Window

Typr opens one window with three tabs: **Typing** (free practice), **Lessons** and **Stats**.
Switch tabs with `<Tab>` / `<S-Tab>` (or click them). A test left unfinished in a tab is kept and
its timer paused until you type again.

- `:Typr` opens the tab you used last (`default_tab`), `:TyprLessons` the Lessons tab, `:TyprStats`
  the Stats tab. Running one while the window is open switches tab.
- The window has a fixed size (80 columns, as tall as Stats, smaller on short terminals where Stats
  and the lesson map scroll).

# Config

https://github.com/nvzone/typr/blob/main/lua/typr/state.lua#L18

```lua
opts = {
    default_tab = "last", -- tab :Typr opens on: "last" | "typing" | "lessons" | "stats"
}
```

- `winlayout` was removed: Stats is always one panel at a time (sub-tabs), there is no wide two-panel layout.
- The activity months toggle in Stats moved from `<Tab>` to `m`.

## Disable completion

The typr buffer has the filetype set to `typr`. Refer to your completion plugins documentation on
how to disable it for that filetype which you can read using the buffer-scoped option
`vim.bo.filetype`.

## Disable autopairs

Plugins that insert closing brackets and quotes get in the way of typing them. Disable them in the typr
buffer with `on_attach`, e.g. for mini.pairs:

```lua
opts = {
    on_attach = function()
        vim.b.minipairs_disable = true
    end,
}
```

# Lessons

The Lessons tab (`:TyprLessons`) teaches the keys a few at a time, from the home row outward,
through letters, capitals, punctuation, numbers and symbols.

- It opens on the lesson map: every lesson with its status, best stars and result. Pick one with
  `j` / `k` and start it with `Enter`; locked lessons open once the previous ones are passed.
- Each lesson has 4 steps: new keys drill, combos, words and a short test. Review lessons end each unit.
- Pass a lesson (default: 94% accuracy and 15 WPM over all its steps) to unlock the next one and earn
  up to 3 stars. A retry focuses on the keys you missed.
- The text only ever uses keys you have learned, with new keys and your weakest keys more often.
- Progress is saved in `stdpath("data")/typrlessons`, separately for each layout and key order, and
  shown in Stats → Lessons. Lessons update the per key stats (Keystrokes), not the WPM history.

```lua
opts = {
    kblayout = "qwerty", -- also used for the lesson order
    lessons = {
        order = "layout", -- "layout": home row first | "frequency": e t a o i n ... | { "fj", "dk", ... }
        units = { letters = true, capitals = true, punctuation = true, numbers = true, symbols = true },
        min_accuracy = 94,
        min_wpm = 15,
        stars = { { accuracy = 97, wpm = 25 }, { accuracy = 99, wpm = 35 } }, -- 2 and 3 stars
        thresholds = { symbols = { min_wpm = 10 } }, -- per unit overrides
        lines = { drill = 1, combos = 2, words = 2, test = 3 },
        adaptive = true, -- more of the keys you miss
        lock = true, -- false: every lesson can be picked
    },
}
```

Reset the progress of the current layout and order with `:lua require("typr.lessons").reset_progress()`.

# Mappings

Every tab

- Tab / Shift-Tab = next / previous tab
- q or ESC = close

Typing tab: whatever buttons you see, the mapping starts from their first letter i.e

- i = start (or continue a test in progress)
- CTRL R = new test
- s = toggle symbols
- n = toggle numbers
- r = toggle random
- p = toggle phrases
- 3 = set 3 lines , and so on!

Lessons tab

- map: j / k = select a lesson, gg / G = first / last, Enter = start it
- lesson: i = start, Enter = next step / next lesson (or retry a failed lesson),
  CTRL R = new text, or retry the step / lesson just finished, L or Backspace = back to the map

Stats tab

- D = dashboard
- K = Keystrokes
- H = history
- L = lessons
- m = activity months
