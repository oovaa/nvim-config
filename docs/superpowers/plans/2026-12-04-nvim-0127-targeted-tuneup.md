# Neovim 0.12.7 Targeted Tune-up Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Apply the approved narrow performance and UI/QoL tune-up to the existing Neovim 0.12.7 config without changing its plugin set, visual identity, or deliberate workflows.

**Architecture:** Each change stays in the module that already owns the behavior: `config.markdown` for list renumbering, `custom.ui.theme` for mode highlights, `custom.ui.tabline` for buffer labels, `config.keymaps` for `z=`, and `custom.ui.dashboard` for the starter screen. Verification uses temporary assert-based headless checks plus a clean boot and targeted Stylua checks; no repository test or stress suite is run.

**Tech Stack:** Neovim 0.12.7 / LuaJIT, lazy.nvim, Snacks-backed `vim.ui.select`, builtin `custom/ui` modules, Stylua.

**Spec:** `docs/superpowers/specs/2026-12-03-nvim-0127-targeted-tuneup-design.md`

## Global Constraints

- Neovim 0.12.7 is the current pinned version; only current references are updated. Historical reports, old plans, and old specs that describe 0.12.6 work stay untouched.
- Follow `AGENTS.md`: named autocmd groups with `clear = true`, Stylua style (`call_parentheses = "None"`, `collapse_simple_statement = "Always"`, `column_width = 160`), byte-offset highlight columns, no `prettierd`, no plugin updates/installs, no lockfile changes.
- Preserve the existing user edits in `lua/config/health.lua`; do not revert, restyle, or include them in this change.
- No commits, pushes, test suite, stress harness, broad formatter run, or new plugins/dependencies.
- Verification is limited to simple headless assertion checks, one ordinary headless boot, and `stylua --check` on touched Lua files. Interactive appearance is not verifiable headlessly.

## Review Focus

- A non-list line after a numbered list must not be rewritten or even included in the bounded `nvim_buf_set_lines` range when renumbering stops — Task 1 pins the end range and the untouched line.
- Changing colorscheme while in insert/visual mode must reapply the active mode color, not leave the old theme's highlight — Task 2 fires `ColorScheme` after a mode change.
- Duplicate basenames with `%` in a path must render as unique escaped tab labels while unique basenames stay unchanged — Task 3 asserts both suffix expansion and `%%` escaping.
- The `z=` picker must apply a two-digit choice and do nothing on cancellation — Task 4 invokes the captured callback with index 12 and with no index.
- Dashboard `u` must default to No, and an empty recent list must render a non-actionable row — Task 5 stubs confirmation and opens the dashboard with `oldfiles = {}`.

---

### Task 1: Bound Markdown renumbering to the scanned suffix

**Files:**
- Modify: `lua/config/markdown.lua:35-54`

**Interfaces:**
- Consumes: the existing local `item(l) -> indent, number, delimiter, tail | nil` in the `FileType` callback.
- Produces: no exported API; the existing `<CR>`, `o`, and `O` buffer mappings keep their signatures and behavior.

- [ ] **Step 1: Write the temporary failing headless check**

Create `/tmp/opencode/check-markdown-bound.lua`:

```lua
require('config.markdown').setup()

local buf = vim.api.nvim_create_buf(true, false)
vim.api.nvim_buf_set_lines(buf, 0, -1, false, { '1. one', '5. two', '9. three', 'plain tail' })
vim.api.nvim_set_current_buf(buf)
vim.api.nvim_buf_set_option(buf, 'filetype', 'markdown')
vim.api.nvim_win_set_cursor(0, { 1, 0 })

local set_lines = vim.api.nvim_buf_set_lines
local last_end
vim.api.nvim_buf_set_lines = function(b, start, finish, strict, lines)
  last_end = finish
  return set_lines(b, start, finish, strict, lines)
end

vim.api.nvim_feedkeys('o', 'x', true)
vim.api.nvim_feedkeys('<Esc>', 'x', true)
vim.wait(200, function() return last_end ~= nil end)
vim.api.nvim_buf_set_lines = set_lines

assert(last_end ~= nil, 'renumber_below never called nvim_buf_set_lines')
assert(last_end < vim.api.nvim_buf_line_count(buf), 'renumber wrote past the scanned list suffix')
local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
assert(lines[4] == 'plain tail', 'non-list line after the list was changed')
```

- [ ] **Step 2: Run the check to verify it fails**

Run: `nvim --headless -c 'luafile /tmp/opencode/check-markdown-bound.lua' -c 'qa!'`

Expected: FAIL because the current code passes `-1` as the replacement end.

- [ ] **Step 3: Implement the bounded replacement**

In `renumber_below`, add `local scanned = 0` before the loop, set `scanned = i` at the top of each iteration, and replace the dirty write with:

```lua
if dirty then
  for j = scanned + 1, #lines do lines[j] = nil end
  vim.api.nvim_buf_set_lines(buf, start0, start0 + scanned, false, lines)
end
```

Keep the nested-list skip, shallower-item stop, and `vim.api.nvim_buf_is_valid(buf)` guard unchanged.

- [ ] **Step 4: Run the check to verify it passes**

Run: `nvim --headless -c 'luafile /tmp/opencode/check-markdown-bound.lua' -c 'qa!'`

Expected: no output and exit 0.

- [ ] **Step 5: Targeted style check**

Run with `export PATH="$HOME/.local/share/nvim/mason/bin:$PATH"`: `stylua --check lua/config/markdown.lua`

Expected: PASS. If it fails, run `stylua lua/config/markdown.lua` only, then recheck.

### Task 2: Suppress redundant mode highlight writes

**Files:**
- Modify: `lua/custom/ui/theme.lua:82-92,117-159`

**Interfaces:**
- Consumes: `live_fg(name) -> hex | nil`, `mode_colors`, `defaults.LineNr`, `defaults.CursorLineNr`.
- Produces: no exported API; `M.setup_mode_line_colors()` keeps its signature and autocmd group.

- [ ] **Step 1: Write the temporary failing headless check**

Create `/tmp/opencode/check-theme-cache.lua`:

```lua
local calls = 0
local set_hl = vim.api.nvim_set_hl
vim.api.nvim_set_hl = function(...) calls = calls + 1; return set_hl(...) end

local mode = 'n'
local fn_mode = vim.fn.mode
vim.fn.mode = function() return mode end

require('custom.ui.theme').setup_mode_line_colors()

local function fire_mode(m)
  mode = m
  vim.api.nvim_exec_autocmds('ModeChanged', { pattern = m .. ':' .. m })
end

fire_mode('i')
fire_mode('i')
assert(calls == 2, 'duplicate insert transitions wrote highlights again: ' .. calls)

fire_mode('v')
assert(calls == 4, 'visual transition did not write once per group: ' .. calls)

vim.api.nvim_exec_autocmds('ColorScheme', {})
assert(calls == 6, 'ColorScheme did not clear cache and reapply: ' .. calls)

vim.fn.mode = fn_mode
vim.api.nvim_set_hl = set_hl
```

- [ ] **Step 2: Run the check to verify it fails**

Run: `nvim --headless -c 'luafile /tmp/opencode/check-theme-cache.lua' -c 'qa!'`

Expected: FAIL on the duplicate-transition assertion (current code writes four times).

- [ ] **Step 3: Implement the cache**

Declare `local swap` before `snapshot()`. Add `local applied = nil`. In `snapshot()`, clear `defaults`, clear `pal_cache`, set `applied = nil`, and call `swap(vim.fn.mode())` if `swap` is non-nil. In `swap(mode)`, after normalizing compound modes, compute `local key = color_name or 'default'` and `if applied == key then return end`; set `applied = key` at the end of both branches. Keep `live_fg`, the tokyonight fallback, and the existing fallback hex values unchanged. Define `swap` by assignment (`swap = function(mode) ... end`) so the forward declaration works.

- [ ] **Step 4: Run the check to verify it passes**

Run: `nvim --headless -c 'luafile /tmp/opencode/check-theme-cache.lua' -c 'qa!'`

Expected: no output and exit 0.

- [ ] **Step 5: Targeted style check**

Run with `export PATH="$HOME/.local/share/nvim/mason/bin:$PATH"`: `stylua --check lua/custom/ui/theme.lua`

Expected: PASS. If it fails, run `stylua lua/custom/ui/theme.lua` only, then recheck.

### Task 3: Disambiguate duplicate tab basenames

**Files:**
- Modify: `lua/custom/ui/tabline.lua:65-95`

**Interfaces:**
- Consumes: `M._bufs` (cached listed buffers), `statusline._diag_counts`/`_count_diags`, `esc(s)`.
- Produces: no exported API; `_G._builtin_tabline()` keeps its signature and tabline format.

- [ ] **Step 1: Write the temporary failing headless check**

Create `/tmp/opencode/check-tabline-names.lua`:

```lua
local root = '/tmp/opencode/tabline-dupes'
vim.fn.mkdir(root .. '/alpha', 'p')
vim.fn.mkdir(root .. '/beta', 'p')
vim.fn.writefile({}, root .. '/alpha/x.lua')
vim.fn.writefile({}, root .. '/beta/x.lua')
vim.fn.writefile({}, root .. '/unique.lua')

vim.cmd('edit ' .. root .. '/alpha/x.lua')
vim.cmd('edit ' .. root .. '/beta/x.lua')
vim.cmd('edit ' .. root .. '/unique.lua')

require('custom.ui.tabline').setup_bufferline()
local s = _G._builtin_tabline()

assert(s:find('alpha/x.lua', 1, true), 'duplicate basename did not gain parent suffix')
assert(s:find('beta/x.lua', 1, true), 'second duplicate basename did not gain parent suffix')
assert(s:find('unique.lua', 1, true) and not s:find('tabline%-dupes/unique.lua', 1, true), 'unique basename was expanded')
```

Add one additional assertion in the same file for `%` escaping after creating `/tmp/opencode/tabline-dupes/100%/code.lua`:

```lua
vim.fn.mkdir(root .. '/100%', 'p')
vim.fn.writefile({}, root .. '/100%/code.lua')
vim.cmd('edit ' .. root .. '/100%/code.lua')
s = _G._builtin_tabline()
assert(s:find('100%%/code.lua', 1, true), 'percent in path was not escaped for tabline rendering')
```

- [ ] **Step 2: Run the check to verify it fails**

Run: `nvim --headless -c 'luafile /tmp/opencode/check-tabline-names.lua' -c 'qa!'`

Expected: FAIL on the first duplicate-basename assertion.

- [ ] **Step 3: Implement shortest unique parent suffixes**

Inside `_G._builtin_tabline`, after building `M._bufs`, build a `paths` array from `vim.api.nvim_buf_get_name(buf)` and a `counts` table keyed by basename (`:t`). For each listed buffer, derive `name`: empty path gives `[No Name]`; basename count of 1 gives the basename. For a duplicate basename, take only the buffers sharing that basename, start each candidate at the basename, and prepend one parent component from its full absolute path (immediate parent first) while any other buffer in that same group has the same candidate. Use path components rather than a naive home-prefix `gsub`. Apply `esc(name)` only after the uniqueness check. Keep all existing highlight, diagnostic, modified-dot, click, and cache-invalidation code unchanged.

- [ ] **Step 4: Run the check to verify it passes**

Run: `nvim --headless -c 'luafile /tmp/opencode/check-tabline-names.lua' -c 'qa!'`

Expected: no output and exit 0.

- [ ] **Step 5: Targeted style check**

Run with `export PATH="$HOME/.local/share/nvim/mason/bin:$PATH"`: `stylua --check lua/custom/ui/tabline.lua`

Expected: PASS. If it fails, run `stylua lua/custom/ui/tabline.lua` only, then recheck.

### Task 4: Replace the `z=` notification/input flow with `vim.ui.select`

**Files:**
- Modify: `lua/config/keymaps.lua:109-141`

**Interfaces:**
- Consumes: `vim.fn.spellsuggest(word, 20)`, the Snacks-installed `vim.ui.select(items, opts, on_choice)`.
- Produces: no exported API; the `z=` normal-mode mapping remains, with a new description.

- [ ] **Step 1: Write the temporary failing headless check**

Create `/tmp/opencode/check-spell-picker.lua`:

```lua
local captured
vim.ui.select = function(items, opts, on_choice)
  captured = { items = items, opts = opts, on_choice = on_choice }
end
vim.fn.expand = function() return 'wrod' end
vim.fn.spellsuggest = function() return { 'word', 'wrote', 'world' } end

local normal = vim.cmd.normal
local applied
vim.cmd.normal = function(opts) applied = opts[1] end

require('config.keymaps')
vim.api.nvim_feedkeys('z=', 'x', true)

assert(captured, 'z= did not call vim.ui.select')
assert(captured.opts.prompt:find('wrod', 1, true), 'picker prompt lost the word under cursor')

captured.on_choice('world', 3)
assert(applied == '3z=', 'multi-digit selection was not applied: ' .. tostring(applied))

applied = nil
captured.on_choice(nil, nil)
assert(applied == nil, 'cancellation applied a correction')

vim.cmd.normal = normal
```

- [ ] **Step 2: Run the check to verify it fails**

Run: `nvim --headless -c 'luafile /tmp/opencode/check-spell-picker.lua' -c 'qa!'`

Expected: FAIL because the current code calls `vim.fn.input` instead of `vim.ui.select`.

- [ ] **Step 3: Implement the picker**

In `spell_fix`, keep the empty-word and empty-suggestion guards unchanged. Replace the numbered-list `lines`/`vim.notify`/`vim.fn.input` block with a single `vim.ui.select(suggestions, { prompt = 'Change "' .. word .. '" to:' }, function(_, idx) if not idx then return end; vim.cmd.normal { idx .. 'z=', bang = true } end)`. Update the leading comment to say the picker is searchable and returns the chosen index, and change the mapping description to `Spell suggestions (searchable picker)`. Leave `[d`/`]d` untouched.

- [ ] **Step 4: Run the check to verify it passes**

Run: `nvim --headless -c 'luafile /tmp/opencode/check-spell-picker.lua' -c 'qa!'`

Expected: no output and exit 0.

- [ ] **Step 5: Targeted style check**

Run with `export PATH="$HOME/.local/share/nvim/mason/bin:$PATH"`: `stylua --check lua/config/keymaps.lua`

Expected: PASS. If it fails, run `stylua lua/config/keymaps.lua` only, then recheck.

### Task 5: Dashboard empty recents and confirmed Lazy sync

**Files:**
- Modify: `lua/custom/ui/dashboard.lua:144,211-215,258-267`

**Interfaces:**
- Consumes: `collect_recent(max_disp)`, `clip_tail`, `M.get_resume_for`, `buttons`, `block_pad`, `btn_start`, `recent_start_row`.
- Produces: no exported API; `M.setup_starter()` keeps its signature and `VimEnter` group.

- [ ] **Step 1: Write the temporary failing headless check**

Create `/tmp/opencode/check-dashboard.lua`:

```lua
local confirmed, ran = nil, {}
vim.fn.confirm = function() return confirmed end
local cmd = vim.cmd
vim.cmd = function(s)
  if type(s) == 'string' then ran[#ran + 1] = s end
  return cmd(s)
end

vim.v.oldfiles = {}
vim.api.nvim_buf_set_option(0, 'filetype', '')
local dashboard = require('custom.ui.dashboard')
dashboard.setup_starter()
vim.api.nvim_exec_autocmds('VimEnter', {})

local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
local found = false
for _, l in ipairs(lines) do
  if l:find('No recent files', 1, true) then found = true end
end
assert(found, 'empty recent list rendered no placeholder row')

confirmed = 1 -- No
vim.api.nvim_feedkeys('u', 'x', true)
for _, s in ipairs(ran) do assert(not s:find('Lazy sync', 1, true), 'Lazy sync ran without confirmation') end

ran = {}
confirmed = 2 -- Yes
vim.api.nvim_feedkeys('u', 'x', true)
local yes = false
for _, s in ipairs(ran) do if s:find('Lazy sync', 1, true) then yes = true end end
assert(yes, 'confirmed Lazy sync did not run')

vim.cmd = cmd
```

- [ ] **Step 2: Run the check to verify it fails**

Run: `nvim --headless -c 'luafile /tmp/opencode/check-dashboard.lua' -c 'qa!'`

Expected: FAIL on the `No recent files` assertion and/or the unconfirmed `Lazy sync` assertion.

- [ ] **Step 3: Implement the dashboard changes**

Replace the `u` button's string action with a function calling `vim.fn.confirm('Update plugins with Lazy sync?', '&No\n&Yes', 1)` and returning early unless the result is `2`; on `2`, run `vim.cmd 'Lazy sync'`. In the recents render block, when `#recent == 0`, append the single row `  -  No recent files` instead of the numbered loop; when nonempty, keep the existing loop byte-for-byte. In the recent highlight loop, add a separate `#recent == 0` branch that highlights `block_pad + 2..block_pad + 3` as `Number` and `block_pad + 5..-1` as `Comment` on that row; keep the nonempty loop unchanged. Do not change the `<CR>` mapping or number-key mappings.

- [ ] **Step 4: Run the check to verify it passes**

Run: `nvim --headless -c 'luafile /tmp/opencode/check-dashboard.lua' -c 'qa!'`

Expected: no output and exit 0.

- [ ] **Step 5: Targeted style check**

Run with `export PATH="$HOME/.local/share/nvim/mason/bin:$PATH"`: `stylua --check lua/custom/ui/dashboard.lua`

Expected: PASS. If it fails, run `stylua lua/custom/ui/dashboard.lua` only, then recheck.

### Task 6: Update current version and cheatsheet references

**Files:**
- Modify: `init.lua:72`
- Modify: `AGENTS.md:91`
- Modify: `.github/workflows/smoke-test.yml:29,134`
- Modify: `CHEATSHEET.md:126`

**Interfaces:**
- Consumes: only literal current-version strings and the `z=` cheatsheet row.
- Produces: no code API.

- [ ] **Step 1: Write the failing static check**

Create `/tmp/opencode/check-version-refs.sh`:

```sh
set -eu
cd /home/omar/.config/nvim
! grep -n 'v\?0\.12\.6' init.lua AGENTS.md .github/workflows/smoke-test.yml
grep -n 'v0\.12\.7' .github/workflows/smoke-test.yml | grep -q '29:'
grep -n 'v0\.12\.7' .github/workflows/smoke-test.yml | grep -q '134:'
grep -n 'Searchable spell picker' CHEATSHEET.md
```

- [ ] **Step 2: Run the check to verify it fails**

Run: `sh /tmp/opencode/check-version-refs.sh`

Expected: FAIL because the current files still say `0.12.6` and `Suggestions (numbered list, multi-digit safe)`.

- [ ] **Step 3: Apply the literal replacements**

Change `0.12.6` to `0.12.7` in `init.lua:72`, `AGENTS.md:91`, and both `.github/workflows/smoke-test.yml` occurrences. Change the CHEATSHEET `z=` description to `Searchable spell picker`. Do not edit `docs/ci-report.md`, any `docs/superpowers/plans/*`, or any older spec.

- [ ] **Step 4: Run the check to verify it passes**

Run: `sh /tmp/opencode/check-version-refs.sh`

Expected: no output and exit 0.

- [ ] **Step 5: Confirm change scope**

Run: `git status --short && git diff --stat`

Expected: modified files are `lua/config/health.lua` (pre-existing user work), the five Lua files from Tasks 1-5, and the four docs/config files in this task. Expected: no `lazy-lock.json`, no new files inside the repo, no plugin directory changes.

### Final verification

- [ ] **One ordinary headless boot**

Run: `nvim --headless --startuptime /tmp/opencode/nvim-0127-tuneup-startup.log -c 'qa!'`

Expected: no output/errors and `--- NVIM STARTED ---` in the log. Do not run any `tests/test_*.lua` suite or `tests/stress.lua`.

- [ ] **Targeted Stylua gate**

Run with `export PATH="$HOME/.local/share/nvim/mason/bin:$PATH"`: `stylua --check init.lua lua/config/markdown.lua lua/custom/ui/theme.lua lua/custom/ui/tabline.lua lua/custom/ui/dashboard.lua lua/config/keymaps.lua`

Expected: PASS. Do not run `stylua --check .` as part of this change; a pre-existing unformatted neighbour would create unrelated noise.

- [ ] **Preserved user work**

Run: `git diff -- lua/config/health.lua`

Expected: the numeric-buffer guard in `M.biome_root` and the `nvim_buf_is_valid` guard in `M.is_large` are still present and unchanged.
