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

# Config

https://github.com/nvzone/typr/blob/main/lua/typr/state.lua#L18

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

`:TyprLessons` (or `l` in the Typr window) starts key by key lessons: keys are introduced a few at a
time, from the home row outward, through letters, capitals, punctuation, numbers and symbols.

- Each lesson has 4 steps: new keys drill, combos, words and a short test. Review lessons end each unit.
- Pass a lesson (default: 94% accuracy and 15 WPM over all its steps) to unlock the next one and earn
  up to 3 stars. A retry focuses on the keys you missed.
- The text only ever uses keys you have learned, with new keys and your weakest keys more often.
- Progress is saved in `stdpath("data")/typrlessons`, separately for each layout and key order.
  Lessons update the per key stats (Keystrokes in TyprStats), not the WPM history.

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

Whatever buttons you see, the mapping starts from their first letter i.e

In Typr window

- s = toggle symbols
- n = toggle numbers
- r = toggle random
- p = toggle phrases
- l = toggle lessons
- 3 = set 3 lines , and so on!

In lessons

- Enter = next step / next lesson (or retry a failed lesson)
- CTRL R = new text, or retry the step / lesson just finished
- L = pick a lesson

In Typrstats vertical window

- D = dashboard
- H = history
- K = Keystrokes
