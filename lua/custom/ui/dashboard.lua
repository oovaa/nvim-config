---@module 'custom.ui.dashboard'
local M = {}
local function nf(code) return vim.g.have_nerd_font and vim.fn.nr2char(code) or '*' end

-- $HOME is shortened only on a whole path component: /home/omar2 is a sibling,
-- not ~/2, so a bare prefix gsub would rewrite it into ~2.
local function short(path)
  local home = vim.fn.expand '~'
  if path == home then return '~' end
  local prefix = home .. '/'
  if path:sub(1, #prefix) == prefix then return '~/' .. path:sub(#prefix + 1) end
  return path
end

-- display-only truncation; never feed the result into an action or extmark.
local function clip_tail(s, max)
  if vim.fn.strdisplaywidth(s) <= max then return s end
  return '…' .. vim.fn.strcharpart(s, vim.fn.strchars(s) - max + 1)
end

-- buttons keep their leading label ("Resume: …") rather than the tail; a
-- recent file keeps its tail, where the distinguishing basename lives.
local function clip_head(s, max)
  if vim.fn.strdisplaywidth(s) <= max then return s end
  return vim.fn.strcharpart(s, 0, max - 1) .. '…'
end

-- a session without a `badd` line has no buffers to restore — the picker's
-- historical gate, shared by the conditional Resume row
local function restorable(path)
  if vim.fn.filereadable(path) ~= 1 then return false end
  for _, l in ipairs(vim.fn.readfile(path)) do
    if l:match '^badd' then return true end
  end
  return false
end

-- the conditional first row: a button when `find()` yields a restorable session
-- for the current cwd, nil otherwise. `find` returns a session path or nil;
-- `readable(path)` gates it. The label is the session's own `cd` line,
-- shortened exactly like the `s` picker items.
function M.get_resume_for(find, readable)
  local path = find and find() or nil
  if not path or not (readable and readable(path)) then return nil end
  local label
  for _, l in ipairs(vim.fn.readfile(path)) do
    local cd = l:match '^cd%s+(.+)$'
    if cd then
      label = vim.fn.fnamemodify(vim.fn.expand(cd), ':p'):gsub('/+$', '')
      break
    end
  end
  if not label then return nil end
  label = short(label)
  return {
    key = 'S',
    icon = nf(0xf017),
    label = 'Resume: ' .. label,
    action = function()
      -- same in-place restore as the `s` picker: drop the dashboard, then source
      if vim.bo.filetype == 'dashboard' then pcall(vim.cmd, 'bwipeout!') end
      vim.cmd('source ' .. vim.fn.fnameescape(path))
    end,
  }
end

-- sessions dir the dashboard reads (the one config.sessions writes to)
function M.sessions_dir() return vim.fn.stdpath 'data' .. '/sessions' end

-- builtin dashboard (replaces alpha-nvim) — same header/buttons/recent as before
function M.setup_starter()
  local header = {
    '   _                ',
    '  (_) ___ __ _ _ __  ',
    "  | |/ __/ _` | '_ \\ ",
    '  | | (_| (_| | | | |',
    ' _/ |\\___\\__,_|_| |_|',
    '|__/                ',
  }
  -- nerd glyphs written as codepoints: a literal PUA char is invisible in source and
  -- an unpatched font renders tofu. Codepoints keep the diff readable either way.
  -- canonical sessions module, resolved at call time; the _G aliases cover
  -- reload/legacy callers (AGENTS trap 10)
  local function builtin_sessions()
    local ok, m = pcall(require, 'config.sessions')
    if ok and type(m) == 'table' then return m end
  end
  -- suppression lives in ONE place; both the Resume row and the `s` choices go
  -- through it (no local copy of the exact/temp rules).
  local function is_suppressed(cwd)
    local sess_mod = builtin_sessions()
    if not (sess_mod and sess_mod.is_suppressed) then return false end
    return sess_mod.is_suppressed(cwd) == true
  end
  local buttons = {
    { key = 'e', icon = nf(0xf15b), label = 'New File', action = '<cmd>ene<CR>' },
    { key = 'f', icon = nf(0xf002), label = 'Find File', action = function() require('snacks').picker.files() end },
    { key = 'r', icon = nf(0xf115), label = 'File Explorer', action = function() require('snacks').explorer() end },
    { key = 'g', icon = nf(0xf126), label = 'Git (LazyGit)', action = function() require('config.terminal').toggle_float 'lazygit' end },
    {
      key = 's',
      icon = nf(0xf017),
      label = 'Recent Projects',
      action = function()
        -- recency-ordered list owned by config.sessions (one scanner, zero
        -- duplication); _G fallback for reload/legacy callers. Picking restores
        -- in place: the session's own `cd` line moves nvim.
        local sess_mod = builtin_sessions()
        local list_fn = (sess_mod and sess_mod.list_projects) or _G._builtin_list_projects
        local projects = list_fn and list_fn(M.sessions_dir()) or {}
        projects = vim.tbl_filter(function(e) return not is_suppressed(e.label) end, projects)
        -- `short()` clips labels: two long projects can render identically.
        -- vim.ui.select passes the chosen index, so key paths by index and
        -- keep the clipped label display-only.
        local items, paths = {}, {}
        for i, e in ipairs(projects) do
          items[i] = short(e.label)
          paths[i] = e.path
        end
        if #items == 0 then
          vim.notify(
            'No session for ' .. (vim.uv.cwd() or vim.fn.getcwd()) .. ' — sessions are saved on quit (suppressed: ~, ~/Downloads, /etc, whole temp tree)',
            vim.log.levels.INFO
          )
          return
        end
        local function do_pick(choice, idx)
          if not idx then -- label-only caller: resolve by position
            for i, disp in ipairs(items) do
              if disp == choice then
                idx = i
                break
              end
            end
          end
          if idx and paths[idx] then
            if vim.bo.filetype == 'dashboard' then pcall(vim.cmd, 'bwipeout!') end
            vim.cmd('source ' .. vim.fn.fnameescape(paths[idx]))
          end
        end
        vim.ui.select(items, { prompt = 'Select session:' }, function(choice, idx) do_pick(choice, idx) end)
      end,
    },
    {
      key = 'u',
      icon = nf(0xf021),
      label = 'Update Plugins',
      action = function()
        if vim.fn.confirm('Update plugins with Lazy sync?', '&No\n&Yes', 1) ~= 2 then return end
        vim.cmd 'Lazy sync'
      end,
    },
    { key = 'q', icon = nf(0xf011), label = 'Quit', action = '<cmd>qa<CR>' },
  }
  local config_dir = vim.fn.stdpath 'config'
  local function collect_recent(max_disp)
    local out, seen = {}, {}
    for _, f in ipairs(vim.v.oldfiles or {}) do
      if #out >= 9 then break end
      if f:find(config_dir, 1, true) then goto continue end
      if vim.fn.filereadable(f) == 0 then goto continue end
      local key = vim.fn.fnamemodify(f, ':.')
      if not seen[key] then
        seen[key] = true
        -- one long path must not push the block past the window; keep the tail
        local disp = clip_tail(vim.fn.fnamemodify(f, ':~:.'), max_disp)
        out[#out + 1] = { path = f, disp = disp }
      end
      ::continue::
    end
    return out
  end

  vim.api.nvim_create_autocmd('VimEnter', {
    group = vim.api.nvim_create_augroup('BuiltinDashboard', { clear = true }),
    once = true,
    callback = function()
      if vim.fn.argc() > 0 or vim.api.nvim_buf_get_name(0) ~= '' then return end
      if vim.bo.filetype ~= '' then return end
      local buf = vim.api.nvim_get_current_buf()
      -- conditional Resume row: an ordinary first button, inserted before any
      -- offset math so label_w/highlights/recents all derive from #buttons
      local resume
      if not is_suppressed() then
        local sess_mod = builtin_sessions()
        local find_fn = (sess_mod and (sess_mod.find_session_for or sess_mod.find_session)) or _G._builtin_find_session
        resume = M.get_resume_for(function() return find_fn and find_fn(nil) or nil end, restorable)
      end
      local btns = vim.list_extend({}, buttons)
      if resume then table.insert(btns, 1, resume) end
      local win = vim.api.nvim_get_current_win()
      local win_w = vim.api.nvim_win_get_width(win)
      -- 4-cell minimum margin + 5 cells of index gutter for recents
      local recent = collect_recent(math.max(8, win_w - 9))
      local raw = {}
      vim.list_extend(raw, { '', '' })
      vim.list_extend(raw, header)
      raw[#raw + 1] = ''
      -- straight table: pad labels to fixed width so columns line up. Only the
      -- display copy is clipped (4-cell margin + 8-cell key/icon gutter); the
      -- button's own label and action still carry the full path.
      local function pad_disp(s, w)
        local d = vim.fn.strdisplaywidth(s)
        if d >= w then return s end
        return s .. string.rep(' ', w - d)
      end
      local label_max = math.max(8, win_w - 12)
      local button_disp, label_w = {}, 0
      for i, b in ipairs(btns) do
        button_disp[i] = clip_head(b.label, label_max)
        label_w = math.max(label_w, vim.fn.strdisplaywidth(button_disp[i]))
      end
      for i, b in ipairs(btns) do
        raw[#raw + 1] = string.format('  %s  %s  %s', b.key, b.icon, pad_disp(button_disp[i], label_w))
      end
      raw[#raw + 1] = ''
      -- track the raw index of the first recent row so <CR> can map without
      -- recomputing from magic offsets (see U-1)
      local recent_first_raw = #raw + 1
      if #recent == 0 then
        raw[#raw + 1] = '  -  No recent files'
      else
        for i, r in ipairs(recent) do
          raw[#raw + 1] = string.format('  %d  %s', i, r.disp)
        end
      end
      raw[#raw + 1] = ''
      raw[#raw + 1] = 'nvim-config · ' .. vim.version().major .. '.' .. vim.version().minor .. '.' .. vim.version().patch

      -- center as a block (like alpha margin 4) — not per-line, so left edge is straight
      local win_h = vim.api.nvim_win_get_height(win)
      local max_w = 0
      for _, l in ipairs(raw) do
        max_w = math.max(max_w, vim.fn.strdisplaywidth(l))
      end
      local block_pad = math.max(4, math.floor((win_w - max_w) / 2))
      local pad_top = math.max(0, math.floor((win_h - #raw) / 2) - 2)
      local recent_start_row = pad_top + recent_first_raw
      local lines = {}
      for _ = 1, pad_top do
        lines[#lines + 1] = ''
      end
      for _, l in ipairs(raw) do
        if l == '' then
          lines[#lines + 1] = ''
        else
          lines[#lines + 1] = string.rep(' ', block_pad) .. l
        end
      end

      vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
      local ns = vim.api.nvim_create_namespace 'builtin-dashboard'
      -- highlight like alpha: header Include, footer subtle (account for pad_top)
      local hdr_start = pad_top + 3
      for i = hdr_start, hdr_start + 5 do
        pcall(vim.hl.range, buf, ns, 'Include', { i - 1, block_pad }, { i - 1, -1 })
      end
      pcall(vim.hl.range, buf, ns, 'Comment', { #lines - 1, block_pad }, { #lines - 1, -1 })
      -- button rows: key char Special, icon Title, label Function
      local btn_start = pad_top + 1 + 1 + #header + 1 -- pad_top + 2 blanks + header lines + 1 blank
      for i, b in ipairs(btns) do
        local row = btn_start + i - 1
        -- ponytail: extmark columns are BYTE offsets, so the icon advance must be
        -- #icon, not strdisplaywidth(icon) — a nerd glyph is 3 utf-8 bytes but 1
        -- display cell, which put the label highlight 2 columns to its left.
        local icon_end = block_pad + 5 + #b.icon
        pcall(vim.hl.range, buf, ns, 'Special', { row, block_pad + 2 }, { row, block_pad + 3 })
        pcall(vim.hl.range, buf, ns, 'Title', { row, block_pad + 5 }, { row, icon_end })
        pcall(vim.hl.range, buf, ns, 'Function', { row, icon_end + 2 }, { row, -1 })
      end
      -- recent file rows: Number on the index, Directory on the rest.
      -- The blank separator after the buttons is raw index 9+#buttons, so the
      -- first recent is +#buttons from btn_start — the extra +1 here shifted
      -- every recent highlight one line down (measured: the first recent got
      -- nothing and the blank above the footer got Directory).
      if #recent == 0 then
        local row = btn_start + #btns + 1
        pcall(vim.hl.range, buf, ns, 'Number', { row, block_pad + 2 }, { row, block_pad + 3 })
        pcall(vim.hl.range, buf, ns, 'Comment', { row, block_pad + 5 }, { row, -1 })
      else
        for i, r in ipairs(recent) do
          local row = btn_start + #btns + i
          pcall(vim.hl.range, buf, ns, 'Number', { row, block_pad + 2 }, { row, block_pad + 3 })
          pcall(vim.hl.range, buf, ns, 'Directory', { row, block_pad + 5 }, { row, -1 })
        end
      end
      vim.bo[buf].modifiable = false
      vim.bo[buf].modified = false
      vim.bo[buf].filetype = 'dashboard'
      vim.bo[buf].buflisted = false
      vim.bo[buf].bufhidden = 'wipe'
      vim.wo.wrap = false
      vim.wo.cursorline = false

      for _, b in ipairs(btns) do
        vim.keymap.set('n', b.key, b.action, { buf = buf, silent = true, desc = b.label })
      end
      for i, r in ipairs(recent) do
        local path = r.path
        vim.keymap.set(
          'n',
          tostring(i),
          function() vim.cmd('edit ' .. vim.fn.fnameescape(path)) end,
          { buf = buf, silent = true, desc = 'Open recent file ' .. i }
        )
      end
      -- also allow <CR> on recent line to open
      vim.keymap.set('n', '<CR>', function()
        local row = vim.api.nvim_win_get_cursor(0)[1]
        local first_recent = recent_start_row
        local idx = row - first_recent + 1
        if idx >= 1 and idx <= #recent then vim.cmd('edit ' .. vim.fn.fnameescape(recent[idx].path)) end
      end, { buf = buf, desc = 'Open recent file on cursor line' })
    end,
  })
end

-- aliases for modular entry points
M.setup = M.setup_starter
-- dashboard entry (VimEnter handler registered by setup_starter)
_G._builtin_start = function() M.setup_starter() end

return M
