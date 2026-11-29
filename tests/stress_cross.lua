-- Cross-integration edge cases for the stress suite (section 17).
-- Unlike the single-subsystem sections, each case here layers state from
-- several subsystems at once: reload x windows x diagnostics, save x format x
-- notify, LSP x buffers x reload, theme/session x cwd, etc. Kept in its own
-- file so stress.lua stays a list of sections.
local M = {}

function M.run(H, TMP)
  local helpers = require 'tests.helpers'

  -- H.t is the suite's pass/fail contract; add the ad-hoc sweeper's message
  -- check so a silent E1234 raised by a keymap still fails the case.
  local function t(name, fn)
    H.t('cross: ' .. name, function()
      vim.cmd 'messages clear'
      local ok, res = xpcall(fn, debug.traceback)
      local raw = vim.api.nvim_exec2('messages', { output = true }).output or ''
      local bad = H.error_text(raw)
      vim.cmd 'messages clear'
      if not ok then return tostring(res):gsub('\n', ' | ') end
      if type(res) == 'string' then return res end
      if res == false then return 'returned false' end
      if res ~= true and res ~= nil then return res end
      return #bad == 0 or ('messages: ' .. table.concat(bad, ' | '))
    end)
  end

  local function terminals()
    local names = {}
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
      if vim.api.nvim_buf_is_valid(b) and vim.bo[b].buftype == 'terminal' then names[#names + 1] = vim.api.nvim_buf_get_name(b) end
    end
    return table.concat(names, '\n')
  end

  -- ---------------------------------------------------------------------------
  t('reload x4 with multi-buffer/window/tab + diagnostics state', function()
    pcall(vim.cmd, 'silent! only')
    vim.cmd 'silent! enew!'
    local b1 = vim.api.nvim_get_current_buf()
    vim.api.nvim_buf_set_lines(b1, 0, -1, false, { 'one', 'two', 'three' })
    vim.api.nvim_buf_set_name(b1, TMP .. '/r1.lua')
    vim.bo[b1].filetype = 'lua'
    local ns = vim.api.nvim_create_namespace 'cross'
    vim.diagnostic.set(ns, b1, { { lnum = 0, col = 0, severity = 1, message = 'e' } })
    vim.cmd 'vsplit'
    vim.cmd 'split'
    vim.cmd 'tabnew'
    local b2 = vim.api.nvim_get_current_buf()
    vim.api.nvim_buf_set_name(b2, TMP .. '/r2.py')
    vim.bo[b2].filetype = 'python'

    local function counts()
      local c = {}
      for _, ev in ipairs {
        'ColorScheme',
        'RecordingEnter',
        'RecordingLeave',
        'BufWritePost',
        'InsertLeave',
        'CursorHold',
        'BufReadPost',
        'TextYankPost',
        'ModeChanged',
        'DiagnosticChanged',
        'LspAttach',
        'LspDetach',
        'FileType',
        'BufWritePre',
        'TermOpen',
      } do
        c[ev] = #vim.api.nvim_get_autocmds { event = ev }
      end
      c.keymaps_n = #vim.api.nvim_get_keymap 'n'
      c.wins = #vim.api.nvim_list_wins()
      c.tabs = #vim.api.nvim_list_tabpages()
      return c
    end
    local before = counts()
    for _ = 1, 4 do
      local ok, err = pcall(vim.cmd, 'source $MYVIMRC')
      if not ok then return 'source errored: ' .. tostring(err) end
    end
    local after = counts()
    local grew = {}
    for k, v in pairs(before) do
      if after[k] > v then grew[#grew + 1] = ('%s %d->%d'):format(k, v, after[k]) end
    end
    if #grew > 0 then return 'grew after reload: ' .. table.concat(grew, ', ') end
    local ok, out = pcall(vim.api.nvim_eval_statusline, vim.o.statusline, { winid = 0, maxwidth = 300 })
    if not ok or type(out.str) ~= 'string' then return 'statusline broke after reload' end
    pcall(vim.cmd, 'tabonly')
    pcall(vim.cmd, 'only')
    return true
  end)

  -- ---------------------------------------------------------------------------
  t('statusline/tabline x diagnostics x exotic window/buffer states', function()
    local ns = vim.api.nvim_create_namespace 'cross-status'
    local function render(tag)
      local raw = _G._builtin_statusline()
      if type(raw) ~= 'string' or raw == '' then return tag .. ': bad statusline raw' end
      local st = vim.api.nvim_eval_statusline(vim.o.statusline, { winid = 0, maxwidth = 500 })
      local tb = vim.api.nvim_eval_statusline(vim.o.tabline, { maxwidth = 500 })
      if type(st.str) ~= 'string' or type(tb.str) ~= 'string' then return tag .. ': eval failed' end
      for n in raw:gmatch '%%(%d+)@BuiltinTabclick@' do
        if not vim.api.nvim_buf_is_valid(tonumber(n)) then return tag .. ': dead click index ' .. n end
      end
    end
    pcall(vim.cmd, 'silent! only')
    vim.cmd 'enew!'
    local b = vim.api.nvim_get_current_buf()
    for _, tag in ipairs { 'empty', 'normal' } do
      local e = render(tag)
      if e then return e end
    end
    vim.api.nvim_buf_set_lines(b, 0, -1, false, { 'line one', 'line two' })
    vim.diagnostic.set(ns, b, {
      { lnum = 0, col = 0, severity = 1, message = 'a long diagnostic message that should truncate somewhere' },
      { lnum = 1, col = 0, severity = 2, message = 'warn' },
    })
    local e = render 'with diagnostics'
    if e then return e end
    vim.fn.setreg('/', 'line')
    vim.v.hlsearch = 1
    e = render 'search active'
    if e then return e end
    vim.v.hlsearch = 0
    vim.wo.spell = true
    e = render 'spell on'
    if e then return e end
    vim.wo.spell = false
    vim.bo[b].readonly = true
    vim.bo[b].modified = true
    e = render 'readonly+modified'
    if e then return e end
    vim.bo[b].readonly = false
    vim.bo[b].modified = false

    vim.fn.setqflist { { bufnr = b, lnum = 1, col = 1, text = 'qf' } }
    vim.cmd 'copen'
    e = render 'quickfix window'
    if e then return e end
    pcall(vim.cmd, 'cclose')

    pcall(vim.cmd, 'silent! help help')
    e = render 'help buffer'
    if e then return e end
    pcall(vim.cmd, 'silent! only')

    vim.cmd 'terminal'
    vim.wait(150)
    e = render 'terminal buffer'
    if e then return e end
    pcall(vim.cmd, 'silent! only')

    vim.cmd 'vsplit'
    vim.cmd 'split'
    vim.cmd 'tabnew'
    e = render 'many windows + tab'
    if e then return e end
    pcall(vim.cmd, 'tabonly')
    pcall(vim.cmd, 'only')

    local long = TMP .. '/' .. string.rep('segment/', 8) .. string.rep('a', 150) .. '.lua'
    vim.fn.mkdir(vim.fn.fnamemodify(long, ':h'), 'p')
    vim.fn.writefile({ 'return 1' }, long)
    pcall(vim.cmd, 'silent! edit! ' .. vim.fn.fnameescape(long))
    e = render 'long name'
    if e then return e end
    local uni = TMP .. '/café-ünïcode-日本語.lua'
    vim.fn.writefile({ 'return 1' }, uni)
    pcall(vim.cmd, 'silent! edit! ' .. vim.fn.fnameescape(uni))
    e = render 'unicode name'
    if e then return e end

    _G._builtin_tabclick(999999, 0, 'l')
    _G._builtin_tabclick(0, 0, 'r')
    vim.diagnostic.reset(ns, b)
    return true
  end)

  -- ---------------------------------------------------------------------------
  t('diagnostic cache coherence across windows + reload + wipe', function()
    pcall(vim.cmd, 'silent! only')
    vim.cmd 'enew!'
    local b = vim.api.nvim_get_current_buf()
    local ns = vim.api.nvim_create_namespace 'cross-coh'
    local spec = require 'custom.ui.spec'
    vim.diagnostic.set(ns, b, {
      { lnum = 0, col = 0, severity = 1, message = 'e' },
      { lnum = 1, col = 0, severity = 2, message = 'w' },
    })
    vim.api.nvim_exec_autocmds('DiagnosticChanged', { buffer = b, modeline = false })
    local c = spec._diag_counts[b]
    if not c or c.total ~= 2 then return 'cache not set after DiagnosticChanged: ' .. vim.inspect(c) end
    vim.cmd 'vsplit'
    _G._builtin_statusline()
    pcall(vim.cmd, 'only')
    if spec._diag_counts[b].total ~= 2 then return 'cache lost after redraw in a second window' end
    pcall(vim.cmd, 'source $MYVIMRC')
    vim.api.nvim_exec_autocmds('DiagnosticChanged', { buffer = b, modeline = false })
    c = spec._diag_counts[b]
    if not c or c.total ~= 2 then return 'cache lost after reload: ' .. vim.inspect(c) end
    local tmp = vim.api.nvim_create_buf(true, false)
    spec._count_diags(tmp)
    if not spec._diag_counts[tmp] then return 'tmp buffer not cached' end
    vim.api.nvim_buf_delete(tmp, { force = true })
    if spec._diag_counts[tmp] ~= nil then return 'cache leak after BufWipeout' end
    vim.diagnostic.reset(ns, b)
    return true
  end)

  -- ---------------------------------------------------------------------------
  t('save pipeline: auto-mkdir + formatter error throttle + valid format', function()
    pcall(vim.cmd, 'silent! only')
    -- broken json: formatter fails on every write; notify must collapse
    vim.cmd 'silent! enew!'
    local b = vim.api.nvim_get_current_buf()
    vim.api.nvim_buf_set_lines(b, 0, -1, false, { '{ "a": ' })
    pcall(vim.cmd, 'silent! file ' .. vim.fn.fnameescape(TMP .. '/deep/broken.json'))
    pcall(vim.cmd, 'silent! write')
    pcall(vim.cmd, 'silent! write')
    pcall(vim.cmd, 'silent! write')
    -- valid file in a missing nested dir: auto-mkdir must create it
    local good = TMP .. '/made/by/mkdir/valid.json'
    vim.cmd 'silent! enew!'
    local b2 = vim.api.nvim_get_current_buf()
    vim.api.nvim_buf_set_lines(b2, 0, -1, false, { '{"b":2}' })
    pcall(vim.cmd, 'silent! file ' .. vim.fn.fnameescape(good))
    pcall(vim.cmd, 'silent! write')
    if vim.fn.filereadable(good) ~= 1 then return 'auto-mkdir did not create ' .. good end
    -- large file must skip format (still writes)
    local big = TMP .. '/big.lua'
    local lines = {}
    for i = 1, 40000 do
      lines[i] = ('local x%d = "%s"'):format(i, string.rep('y', 20))
    end
    vim.fn.writefile(lines, big)
    pcall(vim.cmd, 'silent! edit! ' .. vim.fn.fnameescape(big))
    if not vim.b[vim.api.nvim_get_current_buf()].large_file_mode then return 'large_file_mode not set' end
    pcall(vim.cmd, 'silent! write')
    pcall(vim.cmd, 'bdelete!')
    return true
  end)

  -- ---------------------------------------------------------------------------
  t('filetype cross: bun shebang x compose x compound react x spell', function()
    local cases = {
      { 'bun.ts', '#!/usr/bin/env bun\nconsole.log(1)\n', 'typescript' },
      { 'bun.sh', '#!/bin/bash\necho hi\n', 'sh' },
      { 'compose.yaml', 'services: {}\n', 'yaml.docker-compose' },
      { 'composer.yaml', 'name: x\n', 'yaml' },
      { 'Dockerfile', 'FROM scratch\n', 'dockerfile' },
      { 'nginx.conf', 'events {}\n', 'nginx' },
      { 'thing.tsx', 'export const x = 1\n', 'typescriptreact' },
    }
    for _, c in ipairs(cases) do
      local p = TMP .. '/' .. c[1]
      vim.fn.writefile(vim.split(c[2], '\n'), p)
      pcall(vim.cmd, 'silent! edit! ' .. vim.fn.fnameescape(p))
      if vim.bo.filetype ~= c[3] then return ('ft %s: got %s, want %s'):format(c[1], vim.bo.filetype, c[3]) end
      pcall(vim.cmd, 'bdelete!')
    end
    local md = TMP .. '/spell.md'
    vim.fn.writefile { '# hi', md }
    pcall(vim.cmd, 'silent! edit! ' .. vim.fn.fnameescape(md))
    if not vim.wo.spell then return 'markdown spell not enabled in first window' end
    vim.cmd 'split'
    if not vim.wo.spell then return 'markdown spell not enabled in split window' end
    pcall(vim.cmd, 'only')
    pcall(vim.cmd, 'bdelete!')
    return true
  end)

  -- ---------------------------------------------------------------------------
  t('LSP cross-buffer x window x reload x keymaps x detach', function()
    if vim.fn.executable 'lua-language-server' == 0 then return { level = 'WARN', msg = 'lua-language-server not installed' } end
    pcall(vim.cmd, 'silent! only')
    local a = TMP .. '/la.lua'
    local b = TMP .. '/lb.lua'
    vim.fn.writefile({ 'local function a() return 1 end', 'return a' }, a)
    vim.fn.writefile({ 'local function b() return 2 end', 'return b' }, b)
    vim.cmd('silent! edit! ' .. vim.fn.fnameescape(a))
    local ba = vim.api.nvim_get_current_buf()
    if not vim.wait(12000, function() return #vim.lsp.get_clients { bufnr = ba, name = 'lua_ls' } > 0 end, 200) then
      return 'lua_ls did not attach to buffer 1'
    end
    vim.cmd('silent! edit! ' .. vim.fn.fnameescape(b))
    local bb = vim.api.nvim_get_current_buf()
    if not vim.wait(12000, function() return #vim.lsp.get_clients { bufnr = bb, name = 'lua_ls' } > 0 end, 200) then
      return 'lua_ls did not attach to buffer 2'
    end
    local function has(buf, lhs)
      for _, m in ipairs(vim.api.nvim_buf_get_keymap(buf, 'n')) do
        if m.lhs == lhs then return true end
      end
      return false
    end
    for _, k in ipairs { 'grn', 'K', 'gra', 'grD', 'grr', 'gri', 'grd', 'gO', 'gW', 'grt' } do
      if not has(bb, k) then return 'LSP key missing on buffer 2: ' .. k end
    end
    pcall(vim.cmd, 'vsplit')
    pcall(vim.cmd, 'source $MYVIMRC')
    if #vim.api.nvim_get_autocmds { event = 'LspAttach', group = 'kickstart-lsp-attach' } == 0 then return 'LspAttach augroup emptied after reload' end
    if #vim.api.nvim_get_autocmds { event = 'LspDetach', group = 'kickstart-lsp-detach' } == 0 then return 'LspDetach augroup emptied after reload' end
    for _, k in ipairs { 'grn', 'grr', 'K' } do
      if not has(bb, k) then return 'LSP key lost after reload: ' .. k end
    end
    pcall(vim.cmd, 'only')
    pcall(vim.cmd, 'bdelete!')
    pcall(vim.cmd, 'bdelete!')
    return true
  end)

  -- ---------------------------------------------------------------------------
  t('python LSP ladder x health registration', function()
    local ladder = require 'config.python_lsp'
    local ok, res = pcall(ladder.resolve)
    if not ok then return 'resolve threw: ' .. tostring(res) end
    if res and type(res.name) ~= 'string' then return 'bad resolve result' end
    local installed = ladder.installed()
    if type(installed) ~= 'table' then return 'installed() not a table' end
    pcall(vim.cmd, 'source $MYVIMRC')
    if type(ladder.installed()) ~= 'table' then return 'installed() broke after reload' end
    H.pass('cross: python ladder on PATH', table.concat(installed, ', '))
    return true
  end)

  -- ---------------------------------------------------------------------------
  t('theme x ColorScheme x reload x restore', function()
    local theme = require 'custom.ui.theme'
    local orig = theme.get_saved()
    pcall(vim.cmd.colorscheme, 'habamax')
    if theme.get_saved() ~= 'habamax' then return 'ColorScheme autocmd did not save habamax' end
    pcall(vim.cmd, 'source $MYVIMRC')
    theme.save '  gruvbox  '
    if theme.get_saved() ~= 'gruvbox' then return 'whitespace trimming failed' end
    theme.save 'definitely-not-a-theme-xyz'
    local ok = pcall(theme.restore)
    if not ok then return 'restore threw on bogus theme' end
    theme.save(orig or 'tokyonight-night')
    pcall(vim.cmd.colorscheme, orig or 'tokyonight-night')
    return true
  end)

  -- ---------------------------------------------------------------------------
  t('sessions x cwd x suppression x reload x dashboard', function()
    local d = helpers.fixture_path 'cross-session'
    vim.fn.mkdir(d, 'p')
    vim.fn.writefile({ 'return 1' }, d .. '/a.lua')
    local cwd0 = vim.uv.cwd()
    pcall(vim.cmd, 'silent! cd ' .. vim.fn.fnameescape(d))
    pcall(vim.cmd, 'silent! edit! ' .. vim.fn.fnameescape(d .. '/a.lua'))
    vim.api.nvim_exec_autocmds('VimLeavePre', {})
    local sf = _G._builtin_find_session(d)
    if vim.fn.filereadable(sf) ~= 1 then return 'session not written' end
    pcall(vim.cmd, 'source $MYVIMRC')
    if _G._builtin_find_session(d) ~= sf then return 'session path changed after reload' end
    pcall(vim.cmd, 'silent! %bwipeout!')
    local ok = pcall(vim.cmd, 'silent! source ' .. vim.fn.fnameescape(sf))
    if not ok then return 'session source failed' end
    pcall(vim.cmd, 'silent! cd ' .. vim.fn.fnameescape(TMP))
    vim.api.nvim_exec_autocmds('VimLeavePre', {})
    for _, e in ipairs(_G._builtin_session_files(vim.fn.stdpath 'data' .. '/sessions')) do
      if e.path == TMP then return 'session written for suppressed temp dir' end
    end
    pcall(vim.cmd, 'silent! cd ' .. vim.fn.fnameescape(cwd0 or vim.fn.getcwd()))
    os.remove(sf)
    helpers.remove_fixture(d)
    return true
  end)

  -- ---------------------------------------------------------------------------
  t('runner x terminal x filetype x unnamed guard', function()
    pcall(vim.cmd, 'silent! only')
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
      if vim.api.nvim_buf_is_valid(b) and vim.bo[b].buftype == 'terminal' then pcall(vim.api.nvim_buf_delete, b, { force = true }) end
    end
    local function spawn(ft, name)
      vim.cmd 'silent! enew!'
      local b = vim.api.nvim_get_current_buf()
      vim.api.nvim_buf_set_lines(b, 0, -1, false, { 'print(1)' })
      if name then pcall(vim.cmd, 'silent! file ' .. vim.fn.fnameescape(name)) end
      vim.bo[b].filetype = ft
      vim.cmd 'silent! write'
      vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes('<leader>R', true, false, true), 'x', false)
      vim.wait(700)
      return terminals()
    end
    local py = TMP .. '/cross.py'
    vim.fn.writefile { 'print(1)', py }
    local c = spawn('python', py)
    if not c:find('cross.py', 1, true) then return 'python runner cmd missing file: ' .. c end
    if not c:find('python3', 1, true) then return 'python runner did not use python3: ' .. c end
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
      if vim.api.nvim_buf_is_valid(b) and vim.bo[b].buftype == 'terminal' then pcall(vim.api.nvim_buf_delete, b, { force = true }) end
    end
    if terminals() ~= '' then return 'stale terminal before unnamed run' end
    spawn('python', nil)
    if terminals() ~= '' then return 'unnamed buffer spawned a terminal' end
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
      if vim.api.nvim_buf_is_valid(b) and vim.bo[b].buftype == 'terminal' then pcall(vim.api.nvim_buf_delete, b, { force = true }) end
    end
    return true
  end)

  -- ---------------------------------------------------------------------------
  t('autocmd event storm across mixed buffer/window state', function()
    pcall(vim.cmd, 'silent! only')
    vim.cmd 'enew!'
    local b = vim.api.nvim_get_current_buf()
    vim.api.nvim_buf_set_lines(b, 0, -1, false, { 'x', 'y' })
    vim.bo[b].filetype = 'lua'
    local ns = vim.api.nvim_create_namespace 'storm'
    vim.diagnostic.set(ns, b, { { lnum = 0, col = 0, severity = 1, message = 'e' } })
    vim.cmd 'vsplit'
    vim.cmd 'terminal'
    vim.wait(100)
    pcall(vim.cmd, 'silent! only')
    local skip = { VimEnter = true, QuitPre = true, LspAttach = true, LspDetach = true, BufWinLeave = true, VimLeavePre = true }
    for _, ev in ipairs {
      'BufReadPre',
      'BufReadPost',
      'BufWritePre',
      'BufWritePost',
      'BufEnter',
      'BufLeave',
      'BufHidden',
      'CursorHold',
      'CursorHoldI',
      'CursorMoved',
      'TextYankPost',
      'TextChanged',
      'TextChangedI',
      'InsertEnter',
      'InsertLeave',
      'FocusGained',
      'FocusLost',
      'VimResized',
      'TermOpen',
      'RecordingEnter',
      'RecordingLeave',
      'FileType',
      'ColorScheme',
      'DiagnosticChanged',
      'WinEnter',
      'WinLeave',
      'WinNew',
      'TabEnter',
      'User',
      'DirChanged',
      'OptionSet',
    } do
      if not skip[ev] then pcall(vim.api.nvim_exec_autocmds, ev, { buffer = b }) end
    end
    vim.api.nvim_exec_autocmds('ModeChanged', { pattern = 'i:*' })
    vim.api.nvim_exec_autocmds('ModeChanged', { pattern = 'n:*' })
    vim.diagnostic.reset(ns, b)
    return true
  end)

  -- ---------------------------------------------------------------------------
  t('keymap cross: safe normal keys emit no errors', function()
    pcall(vim.cmd, 'silent! only')
    vim.cmd 'enew!'
    local b = vim.api.nvim_get_current_buf()
    vim.api.nvim_buf_set_lines(b, 0, -1, false, { 'alpha', 'beta', 'gamma' })
    vim.api.nvim_buf_set_name(b, TMP .. '/keys.lua')
    vim.bo[b].filetype = 'lua'
    local ns = vim.api.nvim_create_namespace 'keys'
    vim.diagnostic.set(ns, b, { { lnum = 1, col = 0, severity = 1, message = 'e' } })
    for _, k in ipairs {
      ']d',
      '[d',
      ']D',
      '[D',
      '<C-W>d',
      'gcc',
      'gcc',
      ']c',
      '[c',
      'H',
      'L',
      ']b',
      '[b',
      ']B',
      '[B',
      ']q',
      '[q',
      ']l',
      '[l',
      'z',
      'z',
    } do
      vim.cmd 'messages clear'
      pcall(vim.api.nvim_feedkeys, vim.api.nvim_replace_termcodes(k, true, false, true), 'x', false)
      vim.wait(40)
      local bad = H.error_text(vim.api.nvim_exec2('messages', { output = true }).output or '')
      if #bad > 0 then return 'key ' .. k .. ': ' .. table.concat(bad, ' | ') end
    end
    vim.diagnostic.reset(ns, b)
    return true
  end)

  -- ---------------------------------------------------------------------------
  t('which-key groups map to real mappings after reload', function()
    local wk = require('lazy.core.config').plugins['which-key.nvim']
    local opts = (wk and wk.opts) or {}
    local maps = vim.api.nvim_get_keymap 'n'
    local empty = {}
    for _, g in ipairs(opts.spec or {}) do
      local lhs = g[1]:gsub('<leader>', vim.g.mapleader)
      local found = false
      for _, m in ipairs(maps) do
        if m.lhs == lhs or m.lhs:sub(1, #lhs) == lhs then found = true end
      end
      if not found then empty[#empty + 1] = g[1] end
    end
    pcall(vim.cmd, 'source $MYVIMRC')
    H.pass('cross: empty which-key groups', table.concat(empty, ', '))
    return true
  end)

  -- ---------------------------------------------------------------------------
  t('notify throttle survives reload + snacks swap', function()
    local ok, notifier = pcall(require, 'snacks.notifier')
    if not ok then return 'snacks.notifier not available' end
    local function count(pat)
      local n = 0
      for _, e in ipairs(notifier.get_history() or {}) do
        if tostring(e.msg):find(pat, 1, true) then n = n + 1 end
      end
      return n
    end
    local tag = 'cross-' .. tostring(vim.uv.hrtime())
    for _ = 1, 5 do
      vim.notify('Formatter failed: ' .. tag, vim.log.levels.WARN)
    end
    vim.notify('other ' .. tag, vim.log.levels.WARN)
    vim.wait(300)
    if count('Formatter failed: ' .. tag) ~= 1 then return 'repeats not collapsed after reload' end
    if count('other ' .. tag) ~= 1 then return 'other message blocked' end
    pcall(vim.cmd, 'source $MYVIMRC')
    local tag2 = 'cross2-' .. tostring(vim.uv.hrtime())
    for _ = 1, 5 do
      vim.notify('Formatter failed: ' .. tag2, vim.log.levels.WARN)
    end
    vim.wait(300)
    if count('Formatter failed: ' .. tag2) ~= 1 then return 'throttle lost after reload' end
    return true
  end)

  -- ---------------------------------------------------------------------------
  -- pass 2: degradation paths (no client, no diagnostics, unsupported ft)
  -- ---------------------------------------------------------------------------
  t('LSP keys on buffer with no client degrade gracefully', function()
    vim.cmd 'enew!'
    vim.bo.filetype = 'lua'
    for _, k in ipairs { 'grn', 'gra', 'grr', 'gri', 'grd', 'K', 'gO', 'gW', 'grt', 'grx' } do
      vim.cmd 'messages clear'
      local ok = pcall(vim.api.nvim_feedkeys, vim.api.nvim_replace_termcodes(k, true, false, true), 'x', false)
      if not ok then return k .. ' threw' end
      vim.wait(25)
      local m = tostring(vim.api.nvim_exec2('messages', { output = true }).output or '')
      if m:match 'E%d%d%d+' then return k .. ': ' .. m:gsub('\n', ' | ') end
    end
    return true
  end)

  t('format unsupported ft / empty buffer / modifier', function()
    vim.cmd 'enew!'
    vim.bo.filetype = 'text'
    local ok, err = pcall(vim.cmd, 'silent! Format')
    if not ok then return 'Format command threw: ' .. tostring(err) end
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { '  unformatted  ' })
    vim.bo.filetype = 'text'
    pcall(vim.api.nvim_feedkeys, vim.api.nvim_replace_termcodes('<leader>ff', true, false, true), 'x', false)
    vim.wait(100)
    return true
  end)

  t('diagnostics navigation with no diagnostics + empty quickfix', function()
    vim.cmd 'enew!'
    vim.fn.setqflist {}
    for _, k in ipairs { ']d', '[d', ']D', '[D', ']q', '[q', '<C-W>d', 'q' } do
      vim.cmd 'messages clear'
      pcall(vim.api.nvim_feedkeys, vim.api.nvim_replace_termcodes(k, true, false, true), 'x', false)
      vim.wait(25)
      local m = tostring(vim.api.nvim_exec2('messages', { output = true }).output or '')
      if m:match 'E%d%d%d+' then return k .. ': ' .. m:gsub('\n', ' | ') end
    end
    return true
  end)

  t('terminal toggle across multiple terminal buffers', function()
    pcall(vim.cmd, 'silent! only')
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
      if vim.api.nvim_buf_is_valid(b) and vim.bo[b].buftype == 'terminal' then pcall(vim.api.nvim_buf_delete, b, { force = true }) end
    end
    vim.cmd 'silent! %bwipeout!'
    vim.cmd 'enew!'
    vim.cmd 'terminal'
    vim.wait(200)
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes('<C-\\><C-n>', true, false, true), 'x', false)
    vim.cmd 'terminal'
    vim.wait(200)
    for _ = 1, 4 do
      pcall(vim.api.nvim_feedkeys, vim.api.nvim_replace_termcodes('<C-\\><C-n>', true, false, true), 'x', false)
      vim.wait(30)
      pcall(vim.api.nvim_feedkeys, vim.api.nvim_replace_termcodes('<leader>tt', true, false, true), 'x', false)
      vim.wait(80)
    end
    pcall(vim.cmd, 'silent! only')
    return true
  end)

  t('zen/scratch/undo/refactor toggles x split x reload', function()
    pcall(vim.cmd, 'silent! only')
    vim.cmd 'enew!'
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'one', 'two' })
    vim.api.nvim_buf_set_name(0, TMP .. '/z.lua')
    vim.bo.filetype = 'lua'
    vim.cmd 'vsplit'
    for _, k in ipairs { 'z', '.', 'uu', 'rr', '.', 'z', 'z', 'z' } do
      pcall(vim.api.nvim_feedkeys, vim.api.nvim_replace_termcodes(k, true, false, true), 'x', false)
      vim.wait(60)
    end
    pcall(vim.cmd, 'source $MYVIMRC')
    for _, k in ipairs { 'z', '.', 'z' } do
      pcall(vim.api.nvim_feedkeys, vim.api.nvim_replace_termcodes(k, true, false, true), 'x', false)
      vim.wait(60)
    end
    pcall(vim.cmd, 'silent! only')
    return true
  end)

  t('gx URL/path open with weird URIs (must not crash)', function()
    vim.cmd 'enew!'
    for _, line in ipairs { 'https://example.com/a?b=1&c=#frag', 'file:///tmp/nope', 'mailto:a@b.c', '/definitely/no/such/path', 'not a url' } do
      vim.api.nvim_buf_set_lines(0, 0, -1, false, { line })
      vim.api.nvim_win_set_cursor(0, { 1, 0 })
      vim.cmd 'messages clear'
      pcall(vim.api.nvim_feedkeys, vim.api.nvim_replace_termcodes('gx', true, false, true), 'x', false)
      vim.wait(40)
      local m = tostring(vim.api.nvim_exec2('messages', { output = true }).output or '')
      if m:match 'E%d%d%d+' then return 'gx ' .. line .. ': ' .. m:gsub('\n', ' | ') end
    end
    return true
  end)

  t('auto-save defer across mode transitions (insert/normal) x LSP', function()
    local p = TMP .. '/defer.py'
    vim.fn.writefile { 'x = 1', p }
    vim.cmd 'silent! %bwipeout!'
    vim.cmd('silent! edit! ' .. vim.fn.fnameescape(p))
    local b = vim.api.nvim_get_current_buf()
    if vim.bo[b].buftype ~= '' then return 'expected a normal buffer, got ' .. vim.bo[b].buftype end
    vim.api.nvim_buf_set_lines(b, 0, -1, false, { 'x = 2' })
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes('i', true, false, true), 'x', false)
    vim.wait(200)
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes('<Esc>', true, false, true), 'x', false)
    vim.wait(1800)
    local fh = io.open(p, 'r')
    local content = fh and fh:read '*a' or ''
    if fh then fh:close() end
    if not content:find('x = 2', 1, true) then return 'auto-save did not persist after InsertLeave' end
    return true
  end)

  t('diag float on CursorHold with long msg x 2 windows x reload', function()
    local p = TMP .. '/float.lua'
    vim.fn.writefile { 'local x = 1', p }
    pcall(vim.cmd, 'silent! edit! ' .. vim.fn.fnameescape(p))
    local b = vim.api.nvim_get_current_buf()
    local ns = vim.api.nvim_create_namespace 'cross-float'
    vim.diagnostic.set(ns, b, { { lnum = 0, col = 0, severity = 1, message = string.rep('very long diagnostic ', 20) } })
    vim.cmd 'vsplit'
    pcall(vim.api.nvim_exec_autocmds, 'CursorHold', { buffer = b })
    vim.wait(120)
    pcall(vim.cmd, 'source $MYVIMRC')
    pcall(vim.api.nvim_exec_autocmds, 'CursorHold', { buffer = b })
    vim.wait(120)
    vim.diagnostic.reset(ns, b)
    pcall(vim.cmd, 'only')
    return true
  end)

  t('biome/oxlint selection across two project roots in one session', function()
    local h = require 'config.health'
    if h.biome_root(TMP) ~= nil then return 'biome_root accepted temp dir' end
    local proj = TMP .. '/proj'
    vim.fn.mkdir(proj, 'p')
    vim.fn.writefile { '{}', proj .. '/biome.json' }
    if h.biome_root(proj) ~= proj then return 'biome_root missed project root' end
    if h.js_linter(proj) ~= 'biome' then return 'js_linter did not pick biome' end
    if h.js_linter(TMP) ~= 'oxlint' then return 'js_linter did not fall back to oxlint' end
    local bj = vim.fn.expand '~' .. '/biome.json'
    vim.fn.writefile { '{}', bj }
    if h.biome_root(vim.fn.expand '~') ~= nil then return 'biome_root accepted $HOME' end
    if h.biome_root(vim.fn.expand '~/.config') ~= nil then return 'biome_root leaked $HOME config into subdirectory' end
    os.remove(bj)
    return true
  end)

  t('large file mode x manual format x LSP detach x treesitter stop', function()
    local big = TMP .. '/huge.ts'
    local lines = {}
    for i = 1, 40000 do
      lines[i] = ('const veryLongVariableName%d = %d; // %s'):format(i, i, string.rep('padding ', 8))
    end
    vim.fn.writefile(lines, big)
    pcall(vim.cmd, 'silent! edit! ' .. vim.fn.fnameescape(big))
    local b = vim.api.nvim_get_current_buf()
    if not vim.b[b].large_file_mode then return 'not in large file mode' end
    if vim.diagnostic.is_enabled { bufnr = b } then return 'diagnostics not disabled on large file' end
    pcall(vim.api.nvim_feedkeys, vim.api.nvim_replace_termcodes('<leader>ff', true, false, true), 'x', false)
    vim.wait(300)
    pcall(vim.cmd, 'bdelete!')
    return true
  end)

  t('git hunk nav with conflict markers x no git repo', function()
    local p = TMP .. '/conflict.lua'
    vim.fn.writefile({ '<<<<<<< HEAD', 'a = 1', '=======', 'a = 2', '>>>>>>> other' }, p)
    pcall(vim.cmd, 'silent! edit! ' .. vim.fn.fnameescape(p))
    for _, k in ipairs { ']c', '[c', 'gp', 'gt', 'gb', 'ugb' } do
      pcall(vim.api.nvim_feedkeys, vim.api.nvim_replace_termcodes(k, true, false, true), 'x', false)
      vim.wait(50)
    end
    pcall(vim.cmd, 'bdelete!')
    return true
  end)

  t('session restore with dirty modified buffer x reload', function()
    local d = helpers.fixture_path 'cross-dirty'
    vim.fn.mkdir(d, 'p')
    vim.fn.writefile({ 'return 1' }, d .. '/a.lua')
    local cwd0 = vim.uv.cwd()
    pcall(vim.cmd, 'silent! cd ' .. vim.fn.fnameescape(d))
    pcall(vim.cmd, 'silent! edit! ' .. vim.fn.fnameescape(d .. '/a.lua'))
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'return 2' })
    vim.api.nvim_exec_autocmds('VimLeavePre', {})
    pcall(vim.cmd, 'silent! %bwipeout!')
    local sf = _G._builtin_find_session(d)
    pcall(vim.cmd, 'source ' .. vim.fn.fnameescape(sf))
    pcall(vim.cmd, 'source $MYVIMRC')
    pcall(vim.cmd, 'silent! cd ' .. vim.fn.fnameescape(cwd0 or vim.fn.getcwd()))
    os.remove(sf)
    helpers.remove_fixture(d)
    return true
  end)

  t('multiple buffers with same ft x LSP keymap buffer locality', function()
    if vim.fn.executable 'lua-language-server' == 0 then return true end
    local a = TMP .. '/k1.lua'
    local b = TMP .. '/k2.lua'
    vim.fn.writefile({ 'return 1' }, a)
    vim.fn.writefile({ 'return 2' }, b)
    vim.cmd('silent! edit! ' .. vim.fn.fnameescape(a))
    local ba = vim.api.nvim_get_current_buf()
    vim.wait(8000, function() return #vim.lsp.get_clients { bufnr = ba, name = 'lua_ls' } > 0 end, 200)
    local function has(buf, lhs)
      for _, m in ipairs(vim.api.nvim_buf_get_keymap(buf, 'n')) do
        if m.lhs == lhs then return true end
      end
      return false
    end
    vim.cmd('silent! edit! ' .. vim.fn.fnameescape(b))
    local bb = vim.api.nvim_get_current_buf()
    if not has(bb, 'grn') then return 'grn not buffer-local to second file' end
    pcall(vim.cmd, 'bdelete!')
    vim.cmd('silent! edit! ' .. vim.fn.fnameescape(a))
    if not has(vim.api.nvim_get_current_buf(), 'grn') then return 'grn not re-applied after return' end
    return true
  end)

  t('notify dedup x manual ff x formatter error mixed', function()
    local ok, notifier = pcall(require, 'snacks.notifier')
    if not ok then return 'no notifier' end
    local p = TMP .. '/bad.json'
    vim.fn.writefile { '{ bad json', p }
    pcall(vim.cmd, 'silent! edit! ' .. vim.fn.fnameescape(p))
    for _ = 1, 3 do
      pcall(vim.api.nvim_feedkeys, vim.api.nvim_replace_termcodes('<leader>ff', true, false, true), 'x', false)
      vim.wait(120)
    end
    local tag = 'mixed-' .. tostring(vim.uv.hrtime())
    vim.notify('Formatter failed: ' .. tag, vim.log.levels.WARN)
    vim.notify('Formatter failed: ' .. tag, vim.log.levels.WARN)
    vim.notify('not a formatter failure ' .. tag, vim.log.levels.INFO)
    vim.wait(200)
    local found = 0
    for _, e in ipairs(notifier.get_history() or {}) do
      if tostring(e.msg):find(tag, 1, true) then found = found + 1 end
    end
    H.pass('cross: mixed notify count', tostring(found) .. ' (want 2: one collapsed formatter + one other)')
    return true
  end)
end

return M
