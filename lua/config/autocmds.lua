---@module 'config.autocmds'
-- Global autocommands. Plugin-scoped autocmds (LspAttach, styling tweaks)
-- live with their plugin specs in init.lua.

local large_file_size = tonumber(vim.g.large_file_size) or (1024 * 1024)

-- Highlight yanked (copied) text briefly
vim.api.nvim_create_autocmd('TextYankPost', {
  desc = 'Highlight when yanking (copying) text',
  group = vim.api.nvim_create_augroup('kickstart-highlight-yank', { clear = true }),
  callback = function() (vim.hl.hl_op or vim.hl.on_yank)() end, -- hl_op is 0.13+; on_yank deprecated there
})

-- Spell checking for prose filetypes (opt-in elsewhere via <leader>us).
vim.api.nvim_create_autocmd('FileType', {
  desc = 'Enable spell checking for prose filetypes',
  group = vim.api.nvim_create_augroup('spell-prose', { clear = true }),
  pattern = { 'markdown' },
  callback = function(args)
    -- FileType can fire for a non-current buffer; spell is window-local.
    for _, win in ipairs(vim.fn.win_findbuf(args.buf)) do
      vim.wo[win].spell = true
    end
  end,
})

-- Restore cursor to last edit position when reopening a file.
-- Skips gitcommit/diff greps (position marks mislead there) and files
-- where the mark sits past EOF.
vim.api.nvim_create_autocmd('BufReadPost', {
  desc = 'Restore cursor to last position on file open',
  group = vim.api.nvim_create_augroup('restore-cursor', { clear = true }),
  callback = function(args)
    local ft = vim.bo[args.buf].filetype
    if ft == 'gitcommit' or ft == 'gitrebase' then return end
    local mark = vim.api.nvim_buf_get_mark(args.buf, '"')
    local lines = vim.api.nvim_buf_line_count(args.buf)
    if mark[1] > 0 and mark[1] <= lines then
      -- bufload() makes the hidden buffer temporarily current during this event;
      -- defer until the real window layout settles so we don't move another file's cursor.
      vim.schedule(function()
        for _, win in ipairs(vim.fn.win_findbuf(args.buf)) do
          pcall(vim.api.nvim_win_set_cursor, win, mark)
        end
      end)
    end
  end,
})

-- Show user marks (a-z/A-Z) in the sign column without a plugin. MarkSet also
-- fires on deletion with line == 0, so a cleared mark never leaves a stale sign.
do
  local ns = vim.api.nvim_create_namespace 'user-marks'
  local ids = {} -- [buf][name] = extmark id
  local grp = vim.api.nvim_create_augroup('user-mark-signs', { clear = true })
  vim.api.nvim_create_autocmd('MarkSet', {
    group = grp,
    callback = function(ev)
      local data = ev.data or {}
      local name, line = data.name, data.line
      if not name then return end
      ids[ev.buf] = ids[ev.buf] or {}
      local old = ids[ev.buf][name]
      if old then
        pcall(vim.api.nvim_buf_del_extmark, ev.buf, ns, old)
        ids[ev.buf][name] = nil
      end
      if line and line > 0 then
        local ok, id = pcall(vim.api.nvim_buf_set_extmark, ev.buf, ns, line - 1, 0, {
          sign_text = name,
          sign_hl_group = 'Special',
        })
        if ok then ids[ev.buf][name] = id end
      end
    end,
  })
  vim.api.nvim_create_autocmd({ 'BufDelete', 'BufWipeout' }, {
    group = grp,
    callback = function(ev) ids[ev.buf] = nil end,
  })
end

-- Indent-guide colors follow the active theme via links (old hlchunk look:
-- dim guides, accented current chunk). Re-applied on ColorScheme because
-- :colorscheme wipes custom highlights — the previous hardcoded hexes
-- (#4a4560/#806d9c) stayed tokyonight-purple on every other theme.
-- (Matches snacks' own defaults: SnacksIndent → NonText, Scope → Special.)
local function indent_colors()
  vim.api.nvim_set_hl(0, 'SnacksIndent', { link = 'NonText' })
  vim.api.nvim_set_hl(0, 'SnacksIndentScope', { link = 'Special' })
  vim.api.nvim_set_hl(0, 'SnacksIndentChunk', { link = 'Special' })
end
vim.api.nvim_create_autocmd('ColorScheme', {
  desc = 'Keep theme-following indent colors across theme switches',
  group = vim.api.nvim_create_augroup('indent-colors', { clear = true }),
  callback = indent_colors,
})
indent_colors()

-- Idle upkeep: external-change check only (diagnostic float lives in
-- config.diag_float, option A).
vim.api.nvim_create_autocmd('CursorHold', {
  desc = 'Idle upkeep: checktime',
  group = vim.api.nvim_create_augroup('idle-upkeep', { clear = true }),
  callback = function()
    -- Classic kickstart pattern: :checktime on idle prompts Vim to reload
    -- buffers changed on disk (vim loses track after external edits).
    pcall(vim.cmd, 'silent! checktime')
  end,
})
require('config.diag_float').setup()

-- Large file mode: protect editing responsiveness for very large files by
-- disabling expensive per-buffer features that are less useful in that context.
vim.api.nvim_create_autocmd('BufReadPre', {
  group = vim.api.nvim_create_augroup('large-file-detect', { clear = true }),
  callback = function(args)
    local name = vim.api.nvim_buf_get_name(args.buf)
    if name == '' then return end
    local ok, stat = pcall(vim.uv.fs_stat, name)
    if ok and stat and stat.size > large_file_size then vim.b[args.buf].large_file_mode = true end
  end,
})

vim.api.nvim_create_autocmd('BufReadPost', {
  group = vim.api.nvim_create_augroup('large-file-optimize', { clear = true }),
  callback = function(args)
    if not vim.b[args.buf].large_file_mode then return end
    local bo = vim.bo[args.buf]
    bo.swapfile = false
    bo.undofile = false
    bo.synmaxcol = 200
    -- 'foldmethod' is window-local since 0.11, so `bo.foldmethod = ...` raises
    -- E5555 here and aborted the rest of this callback (synmaxcol above and
    -- diagnostic disable below never ran). Set it per window instead.
    for _, win in ipairs(vim.fn.win_findbuf(args.buf)) do
      vim.wo[win].foldmethod = 'manual'
    end
    pcall(vim.diagnostic.enable, false, { bufnr = args.buf })
    -- Guard snacks indent/scope/words on large files (buffer-local flags
    -- honored by snacks' filter predicates).
    vim.b[args.buf].snacks_indent = false
    vim.b[args.buf].snacks_scope = false
    vim.b[args.buf].snacks_words = false
    -- Built-in ftplugins (lua, markdown, help, query) call vim.treesitter.start()
    -- unconditionally, bypassing the size guard. Disable it for large files.
    -- Deferred via vim.schedule so it runs after ftplugin treesitter.start().
    vim.schedule(function()
      if vim.api.nvim_buf_is_valid(args.buf) and vim.b[args.buf].large_file_mode then pcall(vim.treesitter.stop, args.buf) end
    end)
    -- Detach any LSP clients that attached despite large_file_mode (vtsls,
    -- rustaceanvim, jdtls use their own ft triggers, bypassing lsp.lua guards).
    vim.schedule(function()
      if not (vim.api.nvim_buf_is_valid(args.buf) and vim.b[args.buf].large_file_mode) then return end
      for _, client in ipairs(vim.lsp.get_clients { bufnr = args.buf }) do
        pcall(vim.lsp.buf_detach_client, args.buf, client.id)
      end
    end)
    -- Reset foldexpr that built-in ftplugins may have set (overrides manual).
    for _, win in ipairs(vim.fn.win_findbuf(args.buf)) do
      vim.wo[win].foldexpr = ''
      vim.wo[win].foldmethod = 'manual'
    end
  end,
})

-- Detach LSP clients from large files (vtsls/rustaceanvim/jdtls bypass guards).
vim.api.nvim_create_autocmd('LspAttach', {
  group = vim.api.nvim_create_augroup('large-file-lsp-detach', { clear = true }),
  callback = function(args)
    if vim.b[args.buf].large_file_mode then
      for _, client in ipairs(vim.lsp.get_clients { bufnr = args.buf }) do
        if client.id == args.data.client_id then pcall(vim.lsp.buf_detach_client, args.buf, client.id) end
      end
    end
  end,
})
-- Ctrl+W passes through to window commands.
vim.api.nvim_create_autocmd('TermOpen', {
  group = vim.api.nvim_create_augroup('terminal-keymaps', { clear = true }),
  callback = function(args)
    local function tmap(lhs, rhs, desc) vim.keymap.set('t', lhs, rhs, { buf = args.buf, desc = desc }) end
    tmap('jk', [[<C-\><C-n>]], 'Terminal: exit to normal mode')
    tmap('<C-h>', [[<Cmd>wincmd h<CR>]], 'Terminal: window left')
    tmap('<C-j>', [[<Cmd>wincmd j<CR>]], 'Terminal: window down')
    tmap('<C-k>', [[<Cmd>wincmd k<CR>]], 'Terminal: window up')
    tmap('<C-l>', [[<Cmd>wincmd l<CR>]], 'Terminal: window right')
    tmap('<C-w>', [[<C-\><C-n><C-w>]], 'Terminal: window command prefix')
  end,
})

-- Bun shebang detection: files with #!/usr/bin/env bun are TypeScript, so the
-- TS LSP and formatting work correctly.
vim.api.nvim_create_autocmd({ 'BufReadPost', 'BufNewFile' }, {
  group = vim.api.nvim_create_augroup('bun-shebang-detection', { clear = true }),
  callback = function(args)
    local first_line = vim.api.nvim_buf_get_lines(args.buf, 0, 1, false)[1] or ''
    if first_line:match '^#!.*bin.*[ /]bun%s*$' or first_line:match '^#!.*bin.*[ /]bun ' then
      -- ponytail: setting filetype fires FileType by itself; the manual
      -- exec_autocmds used to double-fire the whole FileType cascade (measured).
      vim.bo[args.buf].filetype = 'typescript'
    end
  end,
})

-- Auto-reload files when changed on disk on focus (idle is covered by
-- the idle-upkeep CursorHold handler above).
vim.api.nvim_create_autocmd('FocusGained', {
  group = vim.api.nvim_create_augroup('auto-checktime', { clear = true }),
  callback = function() pcall(vim.cmd, 'silent! checktime') end,
})

-- Auto-create missing parent dirs on save (e.g. editing a:new/file/that
-- doesn't exist yet). Skips remote/terminal buffers.
vim.api.nvim_create_autocmd('BufWritePre', {
  desc = 'mkdir -p the parent dir before writing a new file',
  group = vim.api.nvim_create_augroup('auto-mkdir', { clear = true }),
  callback = function(args)
    local dir = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(args.buf), ':p:h')
    if dir ~= '' and vim.fn.isdirectory(dir) == 0 and not dir:match '^%w+://' then pcall(vim.fn.mkdir, dir, 'p') end
  end,
})

-- :SudoWrite — write the current buffer as root via sudo. Classic QOL for
-- editing system files (/etc/hosts, nginx config, etc.) without leaving nvim.
-- (ponytail: sudo://% needs suda.vim, which isn't installed — sudo tee is.)
vim.api.nvim_create_user_command('SudoWrite', function(args)
  local name = vim.api.nvim_buf_get_name(0)
  if name == '' then
    vim.notify('SudoWrite: unnamed buffer, save normally first', vim.log.levels.ERROR)
    return
  end
  -- :w !cmd never clears 'modified'; only force-reload on confirmed success,
  -- otherwise a denied sudo would silently discard the unsaved edits.
  local ok = pcall(vim.cmd, ('write%s !sudo tee %s >/dev/null'):format(args.bang and '!' or '', vim.fn.shellescape(name)))
  if ok and vim.v.shell_error == 0 then
    vim.cmd 'edit!'
  else
    vim.notify('SudoWrite: failed — buffer left unsaved', vim.log.levels.ERROR)
  end
end, { desc = 'Write current buffer via sudo', bang = true })

-- :DiffOrig — side-by-side diff of the buffer against the file on disk.
-- Classic vim QoL for "what have I changed since :w?" (gitsigns covers git,
-- this covers unsaved edits anywhere).
vim.api.nvim_create_user_command('DiffOrig', function()
  -- capture before `vert new` swaps in the scratch buffer (and its own alternate)
  local name = vim.api.nvim_buf_get_name(0)
  if name == '' then
    vim.notify('DiffOrig: current buffer has no file', vim.log.levels.ERROR)
    return
  end
  vim.cmd('vert new | set buftype=nofile | read ++edit ' .. vim.fn.fnameescape(name) .. ' | 0d_ | diffthis | wincmd p | diffthis')
end, { desc = 'Diff buffer against saved file' })

-- HTTP buffer mapping: <leader>hr lives ONLY in http buffers (buffer-local).
-- A lazy.nvim `keys` entry would register a global load-shim instead.
vim.api.nvim_create_autocmd('FileType', {
  pattern = 'http',
  desc = 'HTTP buffer mappings',
  group = vim.api.nvim_create_augroup('http-keymaps', { clear = true }),
  callback = function(args) vim.keymap.set('n', '<leader>hr', '<cmd>Rest run<cr>', { buf = args.buf, desc = 'HTTP Request' }) end,
})

-- docker-compose files get the docker-compose LSP (docker_compose_language_service).
-- Moved from init.lua (Section 5: Theme & Filetypes).
vim.filetype.add {
  pattern = {
    -- NOTE: vim.filetype.add anchors patterns as ^pat$ itself, so no $ here.
    -- Bare `compose` is exact-matched (else composer.yaml etc. would hit);
    -- docker-compose keeps .* for .override.yml variants.
    ['docker%-compose.*%.ya?ml'] = 'yaml.docker-compose',
    ['compose%.ya?ml'] = 'yaml.docker-compose',
    ['compose%.override%.ya?ml'] = 'yaml.docker-compose',
  },
}

require('config.markdown').setup()

-- which-key hides hints while recording/playing macros (upstream hard-code in
-- state.lua/triggers.lua via util.in_macro(), no config knob). Force it on —
-- popup is display-only, recorded keys are unaffected.
-- ponytail: monkey-patch; re-check after which-key updates (grep in_macro).
vim.api.nvim_create_autocmd('RecordingEnter', {
  desc = 'Keep which-key hints visible while recording macros',
  group = vim.api.nvim_create_augroup('which-key-in-macro', { clear = true }),
  callback = function()
    local ok, util = pcall(require, 'which-key.util')
    if ok then util.in_macro = function() return false end end
  end,
})

-- Cmdline autocompletion (:h cmdline-autocompletion): pop the pum automatically
-- as you type instead of waiting for <Tab>. Wildmode uses full,full so the
-- first match is NOT auto-selected (noselect in options.lua); arrows/<C-n>/<C-p> move, <C-e> aborts.
-- ponytail: '[?]' — bare ? in autocmd patterns means "any char", which would
-- also fire on input()/expression-register prompts.
vim.api.nvim_create_autocmd('CmdlineChanged', {
  desc = 'Auto-show cmdline completion menu while typing',
  group = vim.api.nvim_create_augroup('cmdline-autocomplete', { clear = true }),
  pattern = { ':', '/', '[?]' },
  callback = function() vim.fn.wildtrigger() end,
})

-- Clean up statusline search cache on window close to prevent stale/unbounded growth.
vim.api.nvim_create_autocmd('WinClosed', {
  group = vim.api.nvim_create_augroup('statusline-search-cleanup', { clear = true }),
  callback = function(args)
    local ok, sl = pcall(require, 'custom.ui.statusline')
    if ok and type(sl) == 'table' and type(sl._search) == 'table' then sl._search[tonumber(args.match)] = nil end
  end,
})

-- Line-width guide matching the repo's formatter configs: prettier 100,
-- stylua 160, sqruff 180. Window-local, so BufWinEnter re-applies it per split.
local colorcolumns = {
  javascript = 100,
  javascriptreact = 100,
  typescript = 100,
  typescriptreact = 100,
  vue = 100,
  json = 100,
  jsonc = 100,
  html = 100,
  css = 100,
  scss = 100,
  less = 100,
  markdown = 100,
  yaml = 100,
  graphql = 100,
  lua = 160,
  sql = 180,
}
vim.api.nvim_create_autocmd({ 'FileType', 'BufWinEnter' }, {
  desc = 'Set colorcolumn from filetype formatter line width',
  group = vim.api.nvim_create_augroup('colorcolumn-by-ft', { clear = true }),
  callback = function(args)
    local width = colorcolumns[vim.bo[args.buf].filetype]
    local col = width and tostring(width) or ''
    for _, win in ipairs(vim.fn.win_findbuf(args.buf)) do
      vim.wo[win].colorcolumn = col
    end
  end,
})
