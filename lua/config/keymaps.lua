---@module 'config.keymaps'
-- Global keymaps. Plugin-scoped mappings live with their plugin specs in
-- init.lua (lazy's `keys = {...}`) so each mapping sits next to its plugin.

-- Clear search highlighting when pressing <Esc>
-- WHAT: Removes the highlight from the last search
-- TO CHANGE: Set to a different key like <C-l> (Ctrl+L)
-- EFFECT: Pressing <Esc> in normal mode clears search highlights
vim.keymap.set('n', '<Esc>', '<cmd>nohlsearch<CR>', { desc = 'Clear search highlighting', silent = true })

-- Delete previous word with Ctrl+Backspace
-- WHAT: Standard editor behavior - delete the word before cursor
-- TO CHANGE: Remove this line if you prefer default behavior
-- EFFECT: insert mode only (normal mode dropped: <C-w> is the window-command
--         prefix there, so as a normal-mode mapping it never deleted anything)
vim.keymap.set('i', '<C-BS>', '<C-w>', { desc = 'Delete previous word' })

-- `vv` in visual mode selects the current line.
-- WHAT: maps `vv` to `V` (linewise) — by default the second `v` just leaves
--       visual mode, so the `vv` idiom selects nothing
-- TO CHANGE: delete this line to get the default back
vim.keymap.set('x', 'vv', 'V', { desc = 'Linewise selection' })

-- Open diagnostic location list (window-local, not the global quickfix list)
-- WHAT: Opens a list of all diagnostics in the current buffer
-- TO CHANGE: Map to a different key like <leader>xx (Trouble)
vim.keymap.set('n', '<leader>q', vim.diagnostic.setloclist, { desc = 'Open diagnostic [L]ocation list' })

-- Jump between errors/warnings (e.g. jsonls flags in a json file)
vim.keymap.set('n', '[d', function()
  vim.diagnostic.jump { count = -1, on_jump = function(_, bufnr) vim.diagnostic.open_float { bufnr = bufnr, scope = 'cursor', focus = false } end }
end, { desc = 'Previous [D]iagnostic' })
vim.keymap.set('n', ']d', function()
  vim.diagnostic.jump { count = 1, on_jump = function(_, bufnr) vim.diagnostic.open_float { bufnr = bufnr, scope = 'cursor', focus = false } end }
end, { desc = 'Next [D]iagnostic' })

-- 0.13 changed Q to add multicursors instead of replaying the last recorded
-- macro; restore the pre-0.13 behavior (news.txt recipe). Linewise visual
-- replays over whole lines via :normal!; charwise visual keeps native Q.
-- Guarded: reg_recorded() is 0.13-only and 0.12's native Q already replays.
if vim.fn.exists '*reg_recorded' == 1 then
  vim.keymap.set({ 'n', 'x' }, 'Q', function()
    local reg = vim.fn.reg_recorded()
    if vim.fn.mode() == 'V' then return reg ~= '' and ':normal! @' .. reg .. '<CR>' or 'Q' end
    return reg ~= '' and '@' .. reg or ''
  end, { expr = true, desc = 'Replay last recorded macro' })
end

-- ponytail: '+' needs a clipboard provider; the config leaves 'clipboard'
-- unset over SSH (options.lua), where '+' is a dead end — fall back to the
-- default register. (has('clipboard') is always 1 in nvim, so check the option.)
-- Shared by yank_diagnostics and <leader>fy, which both hardcoded '+'.
local function yank_reg() return vim.o.clipboard ~= '' and '+' or '"' end

-- Copy diagnostic message(s) on the current line to the system clipboard.
-- `all` = every message on the line joined by newline; otherwise the one
-- nearest to the cursor. Shared by `gy` (nearest) and `<leader>yd` (all).
local function yank_diagnostics(all)
  local cur = vim.api.nvim_win_get_cursor(0)
  local lnum, col = cur[1] - 1, cur[2] -- col already 0-based
  local diag = vim.diagnostic.get(0, { lnum = lnum })
  if #diag == 0 then
    vim.notify('No diagnostic on this line', vim.log.levels.INFO)
    return
  end
  local msg
  if all then
    local parts = {}
    for _, d in ipairs(diag) do
      parts[#parts + 1] = d.message
    end
    msg = table.concat(parts, '\n')
  else
    table.sort(diag, function(a, b) return math.abs(a.col - col) < math.abs(b.col - col) end)
    msg = diag[1].message
  end
  vim.fn.setreg(yank_reg(), msg)
  -- ponytail: `gy` yanks the nearest message, so report that one; the all-line
  -- yank yanks several, so report the count alongside the messages.
  if all then
    vim.notify('Yanked ' .. #diag .. ' diagnostics: ' .. msg:gsub('\n', ' '):sub(1, 60), vim.log.levels.INFO)
  else
    vim.notify('Yanked diagnostic: ' .. msg:gsub('\n', ' '):sub(1, 60), vim.log.levels.INFO)
  end
end

-- Copy the full diagnostic message under the cursor to the clipboard
-- WHAT: Yanks the LSP/linter message at the cursor so you can paste it elsewhere
-- TO CHANGE: swap yank_reg() for '"' to always use the default register
vim.keymap.set('n', 'gy', function() yank_diagnostics(false) end, { desc = '[G]et diagnostic [Y]ank to clipboard' })

-- Yank ALL diagnostic messages on the current line (e.g. ruff + pyrefly
-- complaining about the same line) to the system clipboard.
vim.keymap.set('n', '<leader>yd', function() yank_diagnostics(true) end, { desc = '[Y]ank line [D]iagnostics' })

-- Toggle inline color previews (colorizer plugin)
vim.keymap.set('n', '<leader>uc', '<cmd>ColorizerToggle<cr>', { desc = '[U]I [C]olorizer toggle' })

-- Yank the current file's path (relative à la statusline) to the clipboard.
-- With a count (e.g. 2<leader>fy) yanks the absolute path instead.
vim.keymap.set('n', '<leader>fy', function()
  local path = vim.fn.expand(vim.v.count > 0 and '%:p' or '%:~:.')
  if path == '' then
    vim.notify('No file to yank', vim.log.levels.WARN)
    return
  end
  vim.fn.setreg(yank_reg(), path)
  vim.notify('Yanked path: ' .. path, vim.log.levels.INFO)
end, { desc = '[F]ile [Y]ank path' })

-- Toggle spell checking for the current buffer (off by default; markdown
-- buffers could enable it via ftplugin, this is the manual switch).
vim.keymap.set('n', '<leader>us', function()
  vim.wo.spell = not vim.wo.spell
  vim.notify('Spell ' .. (vim.wo.spell and 'on' or 'off'), vim.log.levels.INFO)
end, { desc = '[U]I [S]pell toggle' })

-- Toggle LSP reference highlighting at rest (documentHighlight). Off by default
-- to cut idle LSP traffic; on-demand. See lua/plugins/lsp.lua LspAttach.
vim.keymap.set('n', '<leader>uH', function()
  vim.g.lsp_document_highlight = not vim.g.lsp_document_highlight
  vim.notify('LSP document highlight ' .. (vim.g.lsp_document_highlight and 'on' or 'off'), vim.log.levels.INFO)
end, { desc = '[U]I LSP [H]ighlight toggle' })

-- Spell fix instead of z='s number prompt: the built-in prompt applies a
-- single digit immediately, so multi-digit choices (10+) were applied as
-- their first digit. This uses the searchable picker, which returns the
-- chosen index so multi-digit choices work.
local function spell_fix()
  local word = vim.fn.expand '<cword>'
  if word == '' then
    vim.notify('No word under cursor', vim.log.levels.WARN)
    return
  end
  local suggestions = vim.fn.spellsuggest(word, 20)
  if type(suggestions) ~= 'table' or #suggestions == 0 then
    vim.notify('No spell suggestions for ' .. word, vim.log.levels.INFO)
    return
  end
  -- Replace the cword span directly: `idxz=` indexes z='s internal menu, which
  -- reorders/capitalizes at sentence start, so the applied word differed from
  -- the picked suggestion. Direct replacement applies exactly what was picked.
  local row = vim.api.nvim_win_get_cursor(0)[1] - 1
  local col = vim.fn.col '.'
  local line = vim.api.nvim_get_current_line()
  local s = vim.fn.match(line:sub(1, col), [[\k\+$]])
  local e = s >= 0 and vim.fn.matchend(line, [[\k\+]], s) or -1
  vim.ui.select(suggestions, { prompt = 'Change "' .. word .. '" to:' }, function(_, idx)
    if not idx then return end
    if s >= 0 and e > s then
      vim.api.nvim_buf_set_text(0, row, s, row, e, { suggestions[idx] })
    else
      vim.cmd.normal { idx .. 'z=', bang = true } -- cursor not on a keyword char: fall back to z=
    end
  end)
end
vim.keymap.set('n', 'z=', spell_fix, { desc = 'Spell suggestions (searchable picker)' })

-- Undo tree (builtin 0.12 opt plugin): visual undo history browser.
-- packadd is required because nvim.undotree ships under pack/dist/opt.
vim.keymap.set('n', '<leader>uu', function()
  pcall(vim.cmd, 'packadd nvim.undotree')
  vim.cmd 'Undotree'
end, { desc = '[U]ndo [U]ndo tree' })

-- DiffTool (builtin 0.12 opt plugin): side-by-side file/directory diff.
-- packadd is required because nvim.difftool ships under pack/dist/opt.
-- DiffTool needs two paths; drop into the command line so the user can
-- type them (feeding keys avoids hanging on input() in headless/automated use).
vim.keymap.set('n', '<leader>gD', function()
  pcall(vim.cmd, 'packadd nvim.difftool')
  vim.api.nvim_feedkeys(':DiffTool ', 'n', false)
end, { desc = '[G]it [D]iffTool (two paths)' })

-- Toggle line wrapping (off by default, so long lines scroll horizontally)
vim.keymap.set('n', '<leader>uw', function()
  vim.wo.wrap = not vim.wo.wrap
  vim.notify('Wrap ' .. (vim.wo.wrap and 'on' or 'off'), vim.log.levels.INFO)
end, { desc = '[U]I [W]rap toggle' })

-- Reload the config without restarting.
-- WHAT: drops the cached `require` entries for lua/config + lua/custom modules,
--        then sources init.lua so they re-register from scratch
-- TO CHANGE: a new top-level lua/<dir>/ module would need its prefix added here
-- EFFECT: a REAL reload now: plain `source $MYVIMRC` only re-ran init.lua's body,
--         and everything behind `require` (autocmds, keymaps, terminal, ui) stayed
--         cached. Re-registration is safe: every augroup is `clear = true` and
--         lazy/keymaps are idempotent (AGENTS.md trap 2).
vim.keymap.set('n', '<leader>ur', function()
  local mods = {}
  for mod in pairs(package.loaded) do
    if mod:match '^config%.' or mod:match '^custom%.' then mods[#mods + 1] = mod end
  end
  for _, mod in ipairs(mods) do
    package.loaded[mod] = nil
  end
  vim.cmd 'source $MYVIMRC'
  vim.notify('Config reloaded', vim.log.levels.INFO)
end, { desc = '[U]I [R]eload config' })

-- Flip dark/light background (most themes ship both variants)
vim.keymap.set('n', '<leader>tb', function() vim.o.background = vim.o.background == 'dark' and 'light' or 'dark' end, { desc = '[T]oggle [B]ackground' })

-- Gitsigns diff preview (gitsigns.nvim already in init.lua, no keys bound by default)
vim.keymap.set('n', '<leader>gp', function()
  require('lazy').load { plugins = { 'gitsigns.nvim' } }
  vim.cmd 'Gitsigns preview_hunk'
end, { desc = '[G]it [P]review hunk' })
vim.keymap.set('n', '<leader>gt', function()
  require('lazy').load { plugins = { 'gitsigns.nvim' } }
  vim.cmd 'Gitsigns toggle_deleted'
end, { desc = '[G]it [T]oggle deleted' })
vim.keymap.set('n', ']c', function()
  require('lazy').load { plugins = { 'gitsigns.nvim' } }
  require('gitsigns').nav_hunk 'next'
end, { desc = 'Next git hunk' })
vim.keymap.set('n', '[c', function()
  require('lazy').load { plugins = { 'gitsigns.nvim' } }
  require('gitsigns').nav_hunk 'prev'
end, { desc = 'Prev git hunk' })

-- Terminal mode: exit with double <Esc>
vim.keymap.set('t', '<Esc><Esc>', '<C-\\><C-n>', { desc = 'Exit terminal mode' })

-- Window navigation: switch splits with Ctrl+{h,j,k,l}
vim.keymap.set('n', '<C-h>', '<C-w><C-h>', { desc = 'Move focus to the left window' })
vim.keymap.set('n', '<C-l>', '<C-w><C-l>', { desc = 'Move focus to the right window' })
vim.keymap.set('n', '<C-j>', '<C-w><C-j>', { desc = 'Move focus to the lower window' })
vim.keymap.set('n', '<C-k>', '<C-w><C-k>', { desc = 'Move focus to the upper window' })

-- Restart the LSP servers attached to this buffer.
-- 0.12's `:lsp restart` replaced the `:LspRestart`/client-restart keymap dance;
-- bare `:lsp` errors (it's a family: enable/disable/restart/stop).
vim.keymap.set('n', '<leader>lr', '<cmd>lsp restart<cr>', { desc = '[L]SP [R]estart servers' })

-- Buffer navigation (builtin :bprev/:bnext/:bdelete — replaces bufferline keys;
-- moved from init.lua bottom, which now only wires lua/custom/ui/init.lua).
vim.keymap.set('n', '<S-h>', '<cmd>bprev<cr>', { desc = 'Prev Buffer' })
vim.keymap.set('n', '<S-l>', '<cmd>bnext<cr>', { desc = 'Next Buffer' })
vim.keymap.set('n', '<leader>bd', '<cmd>bdelete<cr>', { desc = '[B]uffer [D]elete' })
-- Pin = the buffer drops out of the :bnext/:bprev cycle and :ls listing but
-- stays open; jump back by name (:b) or picker. Deleting still works while it
-- is the current buffer.
vim.keymap.set('n', '<leader>bp', function()
  vim.bo.buflisted = not vim.bo.buflisted
  vim.notify('Buffer ' .. (vim.bo.buflisted and 'unpinned' or 'pinned'), vim.log.levels.INFO)
end, { desc = '[B]uffer [P]in toggle' })

-- Cmdline pum: keep <Up>/<Down> as history navigation. With auto-shown
-- completion (:h cmdline-autocompletion) they would otherwise select matches;
-- <C-n>/<C-p>/<Left>/<Right>/<Tab> still move through the menu.
vim.keymap.set('c', '<Up>', function() return vim.fn.wildmenumode() == 1 and '<C-E><Up>' or '<Up>' end, { expr = true, desc = 'Cmdline history (older)' })
vim.keymap.set('c', '<Down>', function() return vim.fn.wildmenumode() == 1 and '<C-E><Down>' or '<Down>' end, { expr = true, desc = 'Cmdline history (newer)' })
