---@module 'config.options'
-- Editor options, leader key, provider disables, diagnostics config.
-- Loaded from init.lua before lazy.nvim so <leader> and vim.o apply early.

-- LAUNCH-PATH SELF-HEAL
-- WHAT: GUI launchers/keybinds often start nvim without the toolchain on PATH,
--        so node-based servers (jsonls, Mason-installed vtsls) die with exit
--        127 (`env: 'node'`).
--        biome has the same problem: its launcher is `#!/usr/bin/env node`, so
--        it silently exits 127 and conform/lint just skip it.
-- TO CHANGE: Add your prefix if the toolchain lives elsewhere.
-- EFFECT: Prepends the first prefix containing node, plus ~/.bun/bin when biome
--         (or a legacy bun-installed vtsls) lives there, once, and only when
--         something is unresolvable. vtsls itself is Mason-managed now.
--         Terminal launches (node already visible) skip the node half.
if (vim.fn.exepath 'node' == '' or vim.fn.exepath 'biome' == '') and not vim.g._path_self_healed then
  local bun = vim.fn.expand '~/.bun/bin'
  -- NOTE: explicit parens are required. `vim.fn.glob 'x', false, true` parses as
  -- three statements (the string-call sugar only takes one argument), so it
  -- returns a newline-joined string instead of a list.
  local node_dirs = vim.fn.glob('~/.local/share/pi-node/*/bin', false, true)
  local prefixes = {
    bun,
    vim.env.HOMEBREW_PREFIX and vim.env.HOMEBREW_PREFIX .. '/bin',
    '/home/linuxbrew/.linuxbrew/bin', -- Linuxbrew default
    '/opt/homebrew/bin', -- Apple Silicon
    '/usr/local/bin', -- Intel Mac / manual installs
  }
  -- biome's launcher needs node, so node wins the race for the PATH head.
  if node_dirs[1] and vim.fn.executable(node_dirs[1] .. '/node') == 1 then vim.env.PATH = node_dirs[1] .. ':' .. vim.env.PATH end
  for _, dir in ipairs(prefixes) do
    if dir and vim.fn.executable(dir .. '/node') == 1 then
      vim.env.PATH = dir .. ':' .. vim.env.PATH
      break
    end
  end
  -- Kept as a legacy fallback for hosts with vtsls in bun; Mason installs it.
  if vim.fn.executable(bun .. '/biome') == 1 or vim.fn.executable(bun .. '/vtsls') == 1 then vim.env.PATH = bun .. ':' .. vim.env.PATH end
  vim.g._path_self_healed = true
end

-- uv tool / pip --user binaries (xmlformat, etc.)
do
  local local_bin = vim.fn.expand '~/.local/bin'
  if not (vim.env.PATH or ''):find(local_bin, 1, true) then vim.env.PATH = local_bin .. ':' .. (vim.env.PATH or '') end
end

-- ============================================================================
-- PROVIDER DISABLES
-- ============================================================================
-- WHAT: Neovim can connect to external language tools (Python, Ruby, Perl,
--        Node.js) called "providers". Each adds startup time even if unused.
--        Disabling them speeds up startup by ~5-10ms each.
--
-- TO CHANGE:
--   - If you use a Python plugin that needs it (pynvim enabled), keep it unset
--   - If you use Ruby plugins, remove the ruby line
--   - If you use Perl plugins, remove the perl line
--   - Check active providers: `:checkhealth provider`
--
-- EFFECT:
--   Setting a provider to 0 = disabled (faster startup, but plugins needing it break)
--   Removing the line = provider enabled (slower startup, but plugins can use it)
-- ============================================================================
vim.g.loaded_perl_provider = 0 -- Disable Perl provider (not used)
vim.g.loaded_ruby_provider = 0 -- Disable Ruby provider (not used)
vim.g.loaded_node_provider = 0 -- Disable Node provider (no :Node remote plugins used)
-- NOTE: python3 provider is intentionally NOT set here. `= 1` is a mistake
-- (healthcheck errors on it); leaving it unset lets nvim auto-detect pynvim
-- (required for molten-nvim). To disable, set to 0.
local nvim_venv_python = vim.fn.stdpath 'data' .. '/venv/bin/python'
if vim.fn.executable(nvim_venv_python) == 1 then vim.g.python3_host_prog = nvim_venv_python end

-- ============================================================================
-- BUILT-IN PLUGIN DISABLES
-- ============================================================================
-- WHAT: Neovim ships legacy Vimscript plugins that load on their trigger.
--        snacks explorer replaces netrw; the rest are unused. Skipping them saves
--        a few ms and avoids netrw/snacks explorer conflicts.
-- TO CHANGE: Remove any line if you want that built-in back.
-- EFFECT: 0 = never sourced. Check with `:checkhealth vim` or :scriptnames.
-- ============================================================================
vim.g.loaded_netrw = 1 -- File explorer (replaced by snacks explorer)
vim.g.loaded_netrwPlugin = 1 -- netrw remote reading (curl/wget wrappers)
vim.g.loaded_2html_plugin = 1 -- :TOhtml export
vim.g.loaded_gzip = 1 -- Transparent .gz editing
vim.g.loaded_tarPlugin = 1 -- Transparent .tar browsing
vim.g.loaded_zipPlugin = 1 -- Transparent .zip browsing
vim.g.loaded_tutor_mode_plugin = 1 -- :Tutor
vim.g.loaded_matchit = 1 -- Extended % matching (replaced by mini.ai)
-- NOTE: source of truth for built-in disables; the lazy.nvim
-- `disabled_plugins` list in init.lua mirrors this (naming differs:
-- tarPlugin/zipPlugin/tutor_mode_plugin/tohtml vs lazy's basenames).

-- ============================================================================
-- LEADER KEY
-- ============================================================================
-- MUST be set before plugins load: plugin specs define <leader> keymaps.
vim.g.mapleader = ' '

-- NERD FONT SUPPORT
-- WHAT: Enables special icons in the UI (file explorer, statusline, etc.)
-- TO CHANGE: Set to false if you don't have a Nerd Font installed
-- EFFECT: false = no icons in plugin UI (visual.lua/ui.lua); NOTE: the custom
--         statusline/tabline/dashboard still emit Nerd Font glyphs today, so
--         set this only after those modules are gated (plan U-3).
--         true = icons everywhere (requires a Nerd Font like JetBrainsMono Nerd Font)
vim.g.have_nerd_font = true

-- LINE NUMBERS
-- WHAT: Shows line numbers in the left gutter
-- TO CHANGE: Uncomment relative line numbers for a different experience
-- EFFECT: true = absolute numbers (1, 2, 3, 4, 5...)
--         relative = relative numbers (cursor line shows absolute, others show distance)
vim.o.number = true
vim.o.relativenumber = true

-- MOUSE SUPPORT
-- WHAT: Allows using the mouse in Neovim
-- TO CHANGE: Set to '' to disable mouse completely
-- EFFECT: 'a' = all modes (normal, insert, visual, command)
--         'n' = normal mode only
--         '' = no mouse support
vim.o.mouse = 'a'

-- SHOW MODE
-- WHAT: Shows current mode (INSERT, NORMAL, VISUAL) in the command line
-- TO CHANGE: Set to true if you want to see the mode indicator
-- EFFECT: false = cleaner command line (mode shown in statusline instead)
--         true = mode shown in command line bottom-left
vim.o.showmode = false
vim.opt.shortmess:append 'Ic'

-- CLIPBOARD
-- WHAT: Syncs Neovim's clipboard with your system clipboard
-- TO CHANGE: Set to 'unnamed' for primary selection (Linux) or 'unnamedplus' for clipboard
-- EFFECT: You can paste system clipboard with p and copy to system clipboard with y
-- Skipped over SSH (no forwarding): every yank would hit a missing clipboard.
local ssh_session = vim.env.SSH_CONNECTION ~= nil or vim.env.SSH_TTY ~= nil or vim.env.SSH_CLIENT ~= nil
if not ssh_session then vim.o.clipboard = 'unnamedplus' end

-- BREAK INDENT
-- WHAT: Indents wrapped lines to match the first line's indent
-- TO CHANGE: Set to false to disable
-- EFFECT: true = wrapped lines align with the start of the visual line
vim.o.breakindent = true

-- UNDO FILE
-- WHAT: Saves undo history to a file, so you can undo even after closing
-- TO CHANGE: Set to false if you don't want persistent undo
-- EFFECT: true = undo history survives Neovim restart
vim.o.undofile = true

-- SEARCH SETTINGS
-- WHAT: Controls how search behaves (case sensitivity)
-- TO CHANGE: Set ignorecase to false for case-sensitive search by default
-- EFFECT: ignorecase + smartcase = case-insensitive unless you type uppercase
--         Example: "foo" matches "FOO", "Foo", "foo"
--                  "Foo" matches "Foo" but not "foo" or "FOO"
vim.o.ignorecase = true
vim.o.smartcase = true
vim.o.completeopt = 'menu,menuone,noselect,preview'
-- Keep 0.12 native autocomplete off: its PUM sets pumvisible(), which makes
-- blink.cmp hide its preselected menu, so Tab stopped applying the first item.
-- Blink owns insert completion; the literal `vim.o.complete` source string
-- (`.,w,b,u,t`) stays populated for explicit <C-x> completion.
vim.o.autocomplete = false
-- GREP: use ripgrep for :grep/:lgrep (faster than GNU grep, respects .gitignore)
vim.o.grepprg = 'rg --vimgrep --smart-case --hidden'
vim.o.grepformat = '%f:%l:%c:%m'

-- CMdLINE COMPLETION
-- WHAT: popup menu for : command/file/option completion, auto-shown as you
--        type (CmdlineChanged -> wildtrigger in autocmds.lua) instead of the
--        one-item-at-a-time press-<Tab> loop
-- TO CHANGE: remove 'noselect:' prefix if auto-selecting the first match is wanted
-- EFFECT: completion menu auto-suggests as you type (wildtrigger in autocmds.lua)
--         but does NOT auto-select the first match, so typed text stays untouched
--         until <Tab>/<CR> confirms; arrows/<C-n>/<C-p> move, <C-e> aborts
vim.o.wildmode = 'noselect:full,full'
vim.o.wildoptions = 'pum'

-- FORMATTING (gq / gwgq)
-- WHAT: routes `gq` through conform instead of nvim's internal formatter, so
--        manual reflow uses the same formatters as format-on-save
-- TO CHANGE: set to '' to fall back to internal formatting
-- EFFECT: v:lua defers the require to first use, so conform stays lazy-loaded
vim.o.formatexpr = "v:lua.require('conform').formatexpr()"

-- TRUE COLOR
-- WHAT: enables 24-bit color (GUI/highlight-gui colors instead of 256)
-- TO CHANGE: set to false if your terminal only supports 256 colors
-- EFFECT: themes set this on load; explicit here covers custom/hl-only themes
vim.o.termguicolors = true

-- WHICHWRAP (arrow/hl across line boundaries)
-- WHAT: Left/<BS>/h at column 0 move to the end of the previous line;
--        Right/Space/l past EOL move to the start of the next line
-- TO CHANGE: remove h,l to keep h/l confined (or drop [,] to confine insert)
-- EFFECT: one option covers normal+visual (<,>,h,l), insert ([,]) and
--         <BS>/Space (b,s) — no keymaps needed, motions just cross lines
vim.o.whichwrap = 'b,s,<,>,[,],h,l'

-- SIGN COLUMN
-- WHAT: The column left of line numbers where git signs and diagnostics appear
-- TO CHANGE: Set to 'auto' to only show when there are signs
-- EFFECT: 'yes' = always visible (prevents layout shifting)
vim.o.signcolumn = 'yes'

-- UPDATE TIME
-- WHAT: How often Neovim checks for changes (in milliseconds)
-- TO CHANGE: Lower = more responsive but higher CPU
-- EFFECT: Affects CursorHold timing, swap file writes, and some plugin behaviors
vim.o.updatetime = 350
vim.o.pumheight = 10
vim.o.pummaxwidth = 80 -- keep completion popups from spanning the whole screen

-- TIMEOUT LENGTH
-- WHAT: How long to wait for a key sequence to complete (in milliseconds)
-- TO CHANGE: Lower = faster timeout for multi-key sequences
-- EFFECT: Affects which-key display timing and key sequence completion
vim.o.timeoutlen = 300
vim.o.ttimeoutlen = 10

-- REDRAW BEHAVIOR
-- WHAT: Defers intermediate screen redraws while running macros/scripts
-- TO CHANGE: Set to false if you want every intermediate visual update
-- EFFECT: true = smoother/faster macros and large multi-step edits
-- Enabled: defers redraws during macros/scripts (snacks notifier+input own the cmdline).
vim.o.lazyredraw = true

-- SYNTAX COLUMN LIMIT
-- WHAT: Stops regex syntax highlighting after this many columns on a line
-- TO CHANGE: Increase for full long-line highlighting, decrease for more speed
-- EFFECT: Improves responsiveness on minified/very long lines
vim.o.synmaxcol = 300

-- LARGE FILE THRESHOLD
-- WHAT: Shared size cap (bytes) for "large file mode" safeguards in autocmds/plugins
-- TO CHANGE: Raise/lower based on your machine and file mix
-- EFFECT: Files above this size get less expensive runtime features
vim.g.large_file_size = 1024 * 1024 -- 1 MiB
-- LSP documentHighlight at rest is opt-in (default off) to cut idle LSP traffic;
-- toggle at runtime with <leader>uH. See lua/plugins/lsp.lua LspAttach handler.
vim.g.lsp_document_highlight = false

-- SPLIT BEHAVIOR
-- WHAT: Controls where new windows open
-- TO CHANGE: Set to false for opposite behavior (traditional Vim)
-- EFFECT: splitright = true: vertical splits open to the right
--         splitbelow = true: horizontal splits open below
vim.o.splitright = true
vim.o.splitbelow = true

-- WHITESPACE DISPLAY
-- WHAT: Shows invisible characters (tabs, trailing spaces, etc.)
-- TO CHANGE: Set list = false to hide all, or modify listchars
-- EFFECT: Shows tabs as », trailing spaces as ·, nbsp as ␣
vim.o.list = true
vim.opt.listchars = { tab = '» ', trail = '·', nbsp = '␣' }
vim.opt.fillchars:append { eob = ' ' }

-- LIVE SUBSTITUTION PREVIEW
-- WHAT: Shows a split preview when using :substitute (:%s/old/new/g)
-- TO CHANGE: Set to 'nosplit' for inline preview, or 'false' to disable
-- EFFECT: 'split' = shows preview in a split window below
vim.o.inccommand = 'split'

-- VIRTUAL EDIT (block mode)
-- WHAT: lets a visual-block selection extend past the end of short lines
-- TO CHANGE: set to '' for strict end-of-line, or 'all' to also move freely in insert
-- EFFECT: `v` block selections pad short lines with spaces instead of stopping
--         at their EOL — the classic multi-line edit across ragged lines works
vim.o.virtualedit = 'block'

-- CASE-INSENSITIVE FILE COMPLETION on the command line (:e README.md vs readme.md)
-- WHAT: :e/:cd/:split path completion ignores case
-- TO CHANGE: remove for case-sensitive completion
-- EFFECT: less retyping on case-mismatched filesystems (macOS, Windows mounts)
vim.o.wildignorecase = true

-- CURSOR LINE
-- WHAT: Highlights the line where your cursor is
-- TO CHANGE: Set to false to disable
-- EFFECT: true = current line has a subtle highlight (helps find cursor)
vim.o.cursorline = true

-- SCROLL OFFSET
-- WHAT: Keeps this many lines visible above/below cursor when scrolling
-- TO CHANGE: Increase for more context, decrease for less
-- EFFECT: Higher values = more context visible (cursor stays centered-ish)
vim.o.scrolloff = 10
-- Horizontal context when nowrap is on (<leader>uw) and long lines scroll sideways.
vim.o.sidescrolloff = 8

-- Jump back/forward: 'view' restores folds and cursor screen position, not
-- just the line. 'clean' is Neovim's default; keep both.
vim.o.jumpoptions = 'clean,view'

-- FOLDING defaults: start fully unfolded; treesitter foldexpr is wired per-buffer
-- in lua/plugins/treesitter.lua when a parser is available. foldcolumn stays 0
-- because foldlevel 99 leaves every fold open and a reserved column would be blank.
vim.o.foldlevel = 99
vim.o.foldlevelstart = 99
vim.o.spelllang = 'en_us'
vim.o.foldcolumn = '0'

-- WINDOW TITLE: terminal/tmux tab shows Neovim's default file (dir) - Nvim.
vim.o.title = true

-- SMOOTH SCROLL (replaces neoscroll.nvim — builtin line-wise smooth scroll)
vim.o.smoothscroll = true

-- FLOAT BORDER (builtin, replaces dressing.nvim — borders on cmdline, quickfix,
-- help peek, incsearch split preview, terminal float, etc.)
-- Plugins that set their own borders (blink, snacks) are unaffected.
vim.o.winborder = 'rounded'
-- 'winborder' deliberately does not cover popupmenu, hence the separate option.
-- The one popupmenu this config actually shows is cmdline completion:
-- wildmode = 'noselect:full,full' + the CmdlineChanged wildtrigger() autocmd.
-- (blink's menu and vim.ui.select are unaffected — blink draws its own float, and
-- snacks.picker's ui_select = true routes vim.ui.select there, not the pum.)
vim.o.pumborder = 'rounded'
-- Keep `:messages` usable during long operations (LSP progress, builds) without
-- "Press ENTER" interruptions; the default already includes progress:c.
vim.o.messagesopt = 'hit-enter,history:500,progress:c'

-- CONFIRM DIALOG
-- WHAT: Shows a confirmation when trying to quit with unsaved changes
-- TO CHANGE: Set to false for classic behavior (error message instead)
-- EFFECT: true = asks "Save changes?" dialog instead of error
vim.o.confirm = true

-- DIFF ALGORITHM (smarter diffs: indent heuristic on top of the default
-- linematch). Joins hunks whose gaps are only re-indented/moved lines.
vim.opt.diffopt:append { 'indent-heuristic', 'linematch:60', 'inline:word' }

-- SPLIT KEEP (opening/closing a split keeps the topline stable)
-- Without it the whole window scrolls when a horizontal split opens.
vim.o.splitkeep = 'screen'

-- ============================================================================
-- DIAGNOSTIC CONFIGURATION
-- ============================================================================
-- WHAT: Configures how Neovim shows errors, warnings, and hints
-- TO CHANGE: Set virtual_text = false to hide inline error text
--          Use virtual_text = { current_line = true } to only show on current line
-- EFFECT: Controls appearance of LSP/linter diagnostics
vim.diagnostic.config {
  update_in_insert = false, -- Don't update diagnostics while typing
  severity_sort = true, -- Sort by severity (errors first)
  float = { border = 'rounded', source = 'if_many' }, -- Floating window style
  underline = { severity = { min = vim.diagnostic.severity.WARN } }, -- Underline warnings+
  virtual_text = false, -- diag_float owns the message (inline can't wrap)
  -- No jump.on_jump here: it must be a function, not a boolean (E5108 on any
  -- vim.diagnostic.jump() that doesn't pass float/on_jump itself). diag_float
  -- already opens the float on CursorMoved, and [d/]d pass on_jump.
}

-- ui2 (experimental 0.12 messages/cmdline UI) disabled: causes "cmdline_show
-- Invalid window id" errors in cmdline.lua during / and : (reproduced with
-- snacks.input + CmdlineChanged wildtrigger). Re-enable only when stable.
-- pcall(function() require('vim._core.ui2').enable() end)
