---@module 'config.terminal'
-- BUILTIN TERMINAL (replaces toggleterm.nvim + lazygit.nvim, zero loss via :terminal)
-- Split from init.lua. Required after lazy.nvim setup (see init.lua).
-- ponytail: :terminal + TermOpen autocmd (lua/config/autocmds.lua) already handles jk/C-hjkl
local M = {}
-- ponytail: single reusable buf per kind; hide/show = close win, keep buf (no new split each time)
-- Survive <leader>ur reloads: keep the state table in _G so open terminals aren't orphaned.
local _state = _G._builtin_terminal_state
if type(_state) ~= 'table' then
  _state = { horiz = { buf = nil, win = nil }, float = { buf = nil, win = nil, cmd = nil, job = nil }, last = 'horiz' }
  _G._builtin_terminal_state = _state
end
local horiz, float = _state.horiz, _state.float
local function is_win_valid(w) return w and vim.api.nvim_win_is_valid(w) end
local function is_buf_valid(b) return b and vim.api.nvim_buf_is_valid(b) end
local function toggle_horiz(cmd)
  _state.last = 'horiz'
  if is_win_valid(horiz.win) then
    if vim.api.nvim_win_get_buf(horiz.win) == horiz.buf then
      -- ponytail: pcall — hiding the last window errors E444; leave it visible
      if pcall(vim.api.nvim_win_close, horiz.win, true) then horiz.win = nil end
      return
    end
    horiz.win = nil -- stale: window survived (:bd) showing another buffer; fall through to re-show
  end
  -- also handle case win was closed manually (buf still valid)
  if is_buf_valid(horiz.buf) then
    for _, w in ipairs(vim.api.nvim_list_wins()) do
      if vim.api.nvim_win_get_buf(w) == horiz.buf then
        vim.api.nvim_set_current_win(w)
        vim.cmd.startinsert()
        horiz.win = w
        return
      end
    end
    vim.cmd 'botright split'
    vim.cmd 'resize 15'
    vim.api.nvim_win_set_buf(0, horiz.buf)
    horiz.win = vim.api.nvim_get_current_win()
    vim.cmd.startinsert()
  else
    vim.cmd('botright split | terminal ' .. cmd)
    vim.cmd 'resize 15'
    horiz.buf = vim.api.nvim_get_current_buf()
    horiz.win = vim.api.nvim_get_current_win()
    vim.cmd.startinsert()
  end
end
local function toggle_float(cmd)
  _state.last = 'float'
  -- One float slot serves shell / lazygit / tmux. If a different command is
  -- requested, the old buffer's job is still running in it — stop it and drop
  -- the buffer so the new command gets a fresh terminal instead of silently
  -- reopening the old one (e.g. <leader>tf then <leader>fg gave a shell).
  if is_buf_valid(float.buf) and float.cmd ~= cmd then
    if float.job and vim.fn.jobwait({ float.job }, 0)[1] == -1 then
      local choice = vim.fn.confirm(('Stop job in terminal (%s) and switch to %s?'):format(float.cmd, cmd), '&Keep\n&Stop', 1)
      -- only Stop (2) proceeds; Keep (1) or a dismissed dialog (0) aborts the switch
      if choice ~= 2 then return end
    end
    if is_win_valid(float.win) and vim.api.nvim_win_get_buf(float.win) == float.buf then pcall(vim.api.nvim_win_close, float.win, true) end
    if float.job then pcall(vim.fn.jobstop, float.job) end
    pcall(vim.api.nvim_buf_delete, float.buf, { force = true })
    float.buf, float.win, float.job, float.cmd = nil, nil, nil, nil
  end
  if is_win_valid(float.win) then
    if vim.api.nvim_win_get_buf(float.win) == float.buf then
      -- ponytail: pcall — hiding the last window errors E444; leave state on failure
      if pcall(vim.api.nvim_win_close, float.win, true) then float.win = nil end
      return
    end
    float.win = nil -- stale window; fall through to re-show
  end
  local width = math.floor(vim.o.columns * 0.85)
  local height = math.floor(vim.o.lines * 0.85)
  local row = math.floor((vim.o.lines - height) / 2)
  local col = math.floor((vim.o.columns - width) / 2)
  if is_buf_valid(float.buf) then
    float.win = vim.api.nvim_open_win(
      float.buf,
      true,
      { relative = 'editor', width = width, height = height, row = row, col = col, style = 'minimal', border = 'rounded' }
    )
    vim.cmd.startinsert()
  else
    float.buf = vim.api.nvim_create_buf(false, true)
    float.win = vim.api.nvim_open_win(
      float.buf,
      true,
      { relative = 'editor', width = width, height = height, row = row, col = col, style = 'minimal', border = 'rounded' }
    )
    float.job = vim.fn.jobstart(cmd, {
      term = true,
      -- A finished job leaves a dead terminal buffer: drop the slot (and the
      -- float if still open) so a same-command toggle spawns a fresh shell.
      on_exit = function(id)
        if float.job ~= id then return end
        if is_win_valid(float.win) and vim.api.nvim_win_get_buf(float.win) == float.buf then pcall(vim.api.nvim_win_close, float.win, true) end
        float.buf, float.win, float.job, float.cmd = nil, nil, nil, nil
      end,
    })
    float.cmd = cmd
    if float.job <= 0 then -- jobstart failed; no on_exit will fire
      if is_win_valid(float.win) then pcall(vim.api.nvim_win_close, float.win, true) end
      float.buf, float.win, float.job, float.cmd = nil, nil, nil, nil
    end
    vim.cmd.startinsert()
  end
end
local function new_horiz(cmd)
  vim.cmd('botright split | terminal ' .. cmd)
  vim.cmd 'resize 15'
  vim.cmd.startinsert()
end
local function new_vert(cmd)
  vim.cmd('vsplit | terminal ' .. cmd)
  vim.cmd 'vertical resize 40'
  vim.cmd.startinsert()
end
-- ponytail: same 0.85-of-editor geometry as toggle_float; unlike toggle_float
-- this always opens a fresh window+shell (t1/t2/t3 are "new", tt/tf are "toggle")
local function new_float(cmd)
  local width = math.floor(vim.o.columns * 0.85)
  local height = math.floor(vim.o.lines * 0.85)
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = 'wipe'
  vim.api.nvim_open_win(buf, true, {
    relative = 'editor',
    width = width,
    height = height,
    row = math.floor((vim.o.lines - height) / 2),
    col = math.floor((vim.o.columns - width) / 2),
    style = 'minimal',
    border = 'rounded',
  })
  vim.fn.jobstart(cmd, { term = true })
  vim.cmd.startinsert()
end
vim.keymap.set('n', '<leader>tt', function() toggle_horiz(vim.o.shell) end, { desc = '[T]oggle [T]erminal' })
vim.keymap.set('n', '<leader>tf', function() toggle_float(vim.o.shell) end, { desc = '[T]erminal [F]loat' })
vim.keymap.set('n', '<leader>fg', function() toggle_float 'lazygit' end, { desc = '[F]ind Lazy[G]it' })
vim.keymap.set('n', '<leader>tm', function() toggle_float 'tmux new -s float 2>/dev/null || tmux attach -t float' end, { desc = '[T]erminal t[M]ux' })
-- herdr float removed: <leader>ht sat in which-key's [H]TTP group (herdr is a
-- tunnel tool, not a group you'd find under H) and <leader>tf already spawns a
-- float terminal: <leader>tf `herdr` does the same thing on demand.
vim.keymap.set('n', '<leader>t1', function() new_horiz(vim.o.shell) end, { desc = '[T]erminal [1] horizontal' })
vim.keymap.set('n', '<leader>t2', function() new_vert(vim.o.shell) end, { desc = '[T]erminal [2] vertical' })
vim.keymap.set('n', '<leader>t3', function() new_float(vim.o.shell) end, { desc = '[T]erminal [3] floating' })
vim.keymap.set('n', '<leader>tn', function() new_horiz(vim.o.shell) end, { desc = '[T]erminal [N]ew' })
-- VSCode-style "split terminal": split the CURRENT window and open a fresh
-- shell in the new half (old shell stays visible beside it). From any other
-- window it just opens a shell next to your code.
-- ponytail: one path, no buftype branch — `split | terminal` keeps the old
-- term visible either way; no resize, splits stay 50/50 like VSCode. Splitting
-- from a float is safe: :split targets the underlying layout, float untouched.
local function split_horiz(cmd)
  vim.cmd('split | terminal ' .. cmd)
  vim.cmd.startinsert()
end
local function split_vert(cmd)
  vim.cmd('vsplit | terminal ' .. cmd)
  vim.cmd.startinsert()
end
vim.keymap.set('n', '<leader>t-', function() split_horiz(vim.o.shell) end, { desc = '[T]erminal split below' })
vim.keymap.set('n', '<leader>tv', function() split_vert(vim.o.shell) end, { desc = '[T]erminal split [V]ertical' })
local function toggle_last()
  -- ponytail: C-\ mirrors toggleterm — if any terminal visible, hide it; else reopen last kind
  -- ponytail: every close is pcall — closing the last window errors (E444)
  local seen = false
  local function hide(win, buf)
    if not is_win_valid(win) then return false end
    -- ponytail: stale win (:bd swapped in another buffer) must not be closed
    if buf ~= nil and vim.api.nvim_win_get_buf(win) ~= buf then return false end
    seen = true
    return pcall(vim.api.nvim_win_close, win, true)
  end
  if hide(float.win, float.buf) then
    float.win = nil
    return
  end
  if hide(horiz.win, horiz.buf) then
    horiz.win = nil
    return
  end
  -- also hunt for manually-opened wins still showing our bufs
  for _, w in ipairs(vim.api.nvim_list_wins()) do
    local b = vim.api.nvim_win_get_buf(w)
    if b == float.buf and hide(w, float.buf) then return end
    if b == horiz.buf and hide(w, horiz.buf) then
      horiz.win = nil
      return
    end
  end
  if seen then return end -- terminal visible but unclosable (last window) — leave it
  if _state.last == 'float' then
    -- Restore the SAME command. Passing vim.o.shell here would kill a hidden
    -- lazygit/tmux float (toggle_float stops the job when cmd differs).
    toggle_float(float.cmd or vim.o.shell)
  else
    toggle_horiz(vim.o.shell)
  end
end
vim.keymap.set({ 'n', 't' }, '<c-\\>', toggle_last, { desc = 'Toggle Terminal' })

-- module exports (see plan U-2/Q-3): allow other modules (dashboard) to reuse
-- the configured float instead of shelling out to :terminal.
M.toggle_horiz = toggle_horiz
M.toggle_float = toggle_float
M.toggle_last = toggle_last
M.new_horiz = new_horiz
M.new_vert = new_vert
M.new_float = new_float
M.split_horiz = split_horiz
M.split_vert = split_vert

return M
