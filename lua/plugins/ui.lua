-- lua/plugins/ui.lua — SECTION 6.9: UI COMPONENTS
-- Plugins that add visual UI elements to Neovim.
-- Split from init.lua (see SECTION INDEX there). Comments kept verbatim.

---@module 'lazy'
---@type LazySpec
local snacks_excludes = require 'config.snacks_excludes'
local excludes = vim.tbl_deep_extend('force', {}, snacks_excludes)

return {
  -- BUILTIN UI (replaces bufferline/lualine/alpha — no plugin, zero loss)
  -- statusline/tabline/dashboard via lua/custom/ui/spec.lua (pure nvim 0.12)
  -- keys S-h/S-l/<leader>bd preserved via builtin :bprev/:bnext/:bdelete
  -- (ponytail: mini.icons spec deleted — zero requires anywhere;
  -- which-key degrades gracefully without icons.)

  -- SNACKS.NVIM (#1 LazyVim gap)
  -- The swiss-army knife: picker, scratch buffer, dashboard,
  -- notifier, terminal navigation, big-file, quick-file, words.
  -- LazyVim wires it into which-key, lualine, lsp, treesitter, etc.
  -- We keep it minimal here; expand opts as you adopt features.
  {
    'folke/snacks.nvim',
    -- snacks must load early: notifier/input/ui.select depend on it at startup.
    lazy = false,
    priority = 1000,
    -- ponytail: devicons loaded late, so the explorer showed fallback
    -- circles at first; pin it here (already installed — no new dep)
    -- so icons resolve on the snacks path too.
    dependencies = { { 'nvim-tree/nvim-web-devicons', enabled = vim.g.have_nerd_font } },
    opts = {
      indent = {
        enabled = true,
        -- ponytail: chunk box replaces hlchunk.nvim (deleted); chars match the old chunk spec
        chunk = {
          enabled = true,
          char = { corner_top = '╭', corner_bottom = '╰', horizontal = '─', vertical = '│', arrow = '─' },
        },
        -- ponytail: scope follows the code block, not the cursor column;
        -- without this the chunk jumps to the outer scope on col-0/blank lines
        -- edge=false: TS field-climbing merged try/catch/else into one block
        -- (with_edge walks body/handler fields up to try_statement/if_statement)
        scope = { cursor = false, edge = false },
      },
      input = { enabled = true },
      notifier = { enabled = true },
      -- ponytail: vim.loader's bytecode hides source paths as "@vim/loader",
      -- which makes snacks' profiler readfile() a directory and raise E484 on
      -- stop. Drop that one traced function (lazy's cache.find) so :Lazy
      -- profile / <leader>pp stop cleanly.
      profiler = {
        filter_fn = {
          ['^lazy%.core%.cache%.find$'] = false,
        },
      },
      -- ponytail: picker + explorer own daily search/files
      -- (no plenary, faster).
      picker = {
        enabled = true,
        -- ponytail: replace upstream's circle git icons (staged ●,
        -- modified ○) with status nerd glyphs. Written as nr2char() calls
        -- — literal emoji bytes get stripped in transit, escapes don't.
        -- Every entry must be a real glyph: added/deleted/renamed shipped
        -- as '' and rendered iconless (tests/test_performance.lua:150-159 guards this).
        -- F417 fa-tag, F067 diff_added, F068 diff_removed, F059 fa-eye-slash,
        -- F111 fa-code-fork (rename), F071 diff_type_change (unmerged).
        icons = {
          git = {
            enabled = true,
            commit = vim.fn.nr2char(0xF417),
            staged = vim.fn.nr2char(0xF00C),
            added = vim.fn.nr2char(0xF067),
            deleted = vim.fn.nr2char(0xF068),
            ignored = vim.fn.nr2char(0xF059),
            modified = vim.fn.nr2char(0xF040),
            renamed = vim.fn.nr2char(0xF111),
            unmerged = vim.fn.nr2char(0xF071),
            untracked = vim.fn.nr2char(0xF059),
          },
        },
        -- ponytail: show dotfiles (.env, .gitignore) + gitignored in the
        -- explorer by default; toggle at runtime with `h` / `i`.
        -- ponytail: build/dependency dirs stay out of every picker (fd/rg/tree
        -- all take the same glob; `i` toggling ignored can't bring them back).
        sources = {
          explorer = {
            hidden = true,
            ignored = true,
            exclude = excludes,
          },
          files = {
            hidden = true,
            ignored = true,
            exclude = excludes,
          },
          grep = {
            exclude = excludes,
          },
        },
        -- ponytail: builtin `yank` copies the full item text
        -- (diagnostics items carry the untruncated message); free in both wins.
        win = {
          input = { keys = { ['<c-y>'] = { 'yank', mode = { 'i', 'n' } } } },
          list = { keys = { ['<c-y>'] = 'yank' } },
        },
      },
      explorer = { enabled = true },
      zen = { enabled = true },
      -- ponytail: scroll/statuscolumn/toggle are opt-in (off by default) and stay
      -- that way — vim.o.smoothscroll owns scrolling and the custom statusline owns
      -- the gutter. Don't set enabled = true here; that's what fought smoothscroll.
      scratch = { ft = 'markdown' }, -- ponytail: always markdown, never inherits python/js ft (no pyrefly/eslint in scratch)
      -- ponytail: off — <leader>uH (LSP document highlight) is the single toggle;
      -- snacks words would highlight twice and eat a buffer-local flag on large files.
      words = { enabled = false },
    },
    -- ponytail: explicit config (instead of bare `opts`) only to claim
    -- vim.ui.select AFTER setup() — lazy's implicit setup() would run first
    -- anyway, but the ordering has to be visible here.
    config = function(_, opts)
      require('snacks').setup(opts)
      -- LSP code actions, quickfix, mason and the dashboard's `s` all go
      -- through vim.ui.select; route them at the snacks picker so they match
      -- the rest of the UI. Snacks' own `picker.ui_select` would do this too,
      -- but only from its UIEnter setup — which never fires headless, so
      -- tests/CI would keep the builtin float. No process spawn: the picker is
      -- built lazily on first call, well after startup.
      vim.ui.select = require('snacks').picker.select
    end,
    keys = {
      { '<leader>.', function() require('snacks').scratch() end, desc = 'Toggle Scratch Buffer' },
      { '<leader>S', function() require('snacks').scratch.select() end, desc = 'Select Scratch Buffer' },
      {
        '<leader>nn',
        function()
          -- ponytail: `require('snacks.config')` does not exist in current
          -- snacks; it raised E492/E5108 on every <leader>nn press. The config
          -- table hangs off the Snacks module itself.
          local cfg = require('snacks').config
          if cfg and cfg.picker and cfg.picker.enabled then
            require('snacks').picker.notifications()
          else
            require('snacks').notifier.show_history()
          end
        end,
        desc = 'Notification History',
      },
      { '<leader>un', function() require('snacks').notifier.hide() end, desc = 'Dismiss All Notifications' },
      -- Picker: daily search (keys identical).
      { '<leader>sh', function() require('snacks').picker.help() end, desc = '[S]earch [H]elp' },
      { '<leader>sk', function() require('snacks').picker.keymaps() end, desc = '[S]earch [K]eymaps' },
      { '<leader>sf', function() require('snacks').picker.files() end, desc = '[S]earch [F]iles' },
      { '<leader><leader>', function() require('snacks').picker.files() end, desc = '[S]earch [F]iles' },
      {
        '<leader>sp',
        function()
          -- snacks' default `load_session` restores its own dashboard sessions;
          -- this config's sessions are owned by config.sessions, so confirm
          -- sources the canonical file (or browses a project with no session).
          require('snacks').picker.projects {
            confirm = function(picker, item)
              local dir = item and (item.file or item.text)
              if not dir or dir == '' then return end
              picker:close()
              vim.cmd('cd ' .. vim.fn.fnameescape(dir))
              local session = require('config.sessions').find_session_for(dir)
              if vim.fn.filereadable(session) == 1 then
                vim.cmd('source ' .. vim.fn.fnameescape(session))
              else
                require('snacks').picker.files { cwd = dir }
              end
            end,
          }
        end,
        desc = '[S]earch [P]rojects',
      },
      { '<leader>ss', function() require('snacks').picker() end, desc = '[S]earch [S]elect picker' },
      { '<leader>sw', function() require('snacks').picker.grep_word() end, mode = { 'n', 'x' }, desc = '[S]earch current [W]ord' },
      { '<leader>sg', function() require('snacks').picker.grep() end, desc = '[S]earch by [G]rep' },
      { '<leader>sd', function() require('snacks').picker.diagnostics() end, desc = '[S]earch [D]iagnostics' },
      { '<leader>sr', function() require('snacks').picker.resume() end, desc = '[S]earch [R]esume' },
      { '<leader>s.', function() require('snacks').picker.recent() end, desc = '[S]earch Recent Files ("." for repeat)' },
      { '<leader>sc', function() require('snacks').picker.commands() end, desc = '[S]earch [C]ommands' },
      { '<leader>/', function() require('snacks').picker.lines() end, desc = '[/] Fuzzily search in current buffer' },
      { '<leader>s/', function() require('snacks').picker.grep_buffers() end, desc = '[S]earch [/] in Open Files' },
      { '<leader>sn', function() require('snacks').picker.files { cwd = vim.fn.stdpath 'config' } end, desc = '[S]earch [N]eovim files' },
      { '<leader>ls', function() require('snacks').picker.lsp_symbols() end, desc = '[L]ist [S]ymbols in file' },
      { '<leader>lS', function() require('snacks').picker.lsp_workspace_symbols() end, desc = '[L]ist [S]ymbols in workspace' },
      -- Explorer (snacks explorer owns daily files).
      { '<leader>e', function() require('snacks').explorer() end, desc = 'Toggle File [E]xplorer' },
      { '<leader>fe', function() require('snacks').explorer() end, desc = '[F]ile [E]xplorer' },
      { '<leader>fE', function() require('snacks').explorer.reveal() end, desc = '[F]ile [E]xplorer (reveal)' },
      { '<leader>z', function() require('snacks').zen() end, desc = 'Zen Mode' },
      { '<leader>Z', function() require('snacks').zen.zoom() end, desc = 'Zen Zoom' },
      -- Theme picker (snacks.picker.colorschemes, LazyVim default — live
      -- preview included); choice persists via custom/ui/theme.lua.
      -- ponytail: keys entry (not keymaps.lua) so snacks lazy-loads on first press.
      { '<leader>ty', function() require('snacks').picker.colorschemes() end, desc = 'Switch [T]heme (picker)' },
      -- Profiler (snacks): toggle/see traces without the old profile.nvim stack.
      { '<leader>pp', function() require('snacks').toggle.get('profiler'):toggle() end, desc = 'Toggle [P]rofiler' },
      -- ponytail: use the safe wrapper — the built-in toggle calls ui.show()
      -- before loc.load(), so pressing this before any profile exists raises
      -- E5108 in snacks/profiler/loc.lua (user_config is nil).
      { '<leader>ph', function() require('snacks').profiler.highlight() end, desc = 'Toggle Profiler [H]ighlights' },
      { '<leader>ps', function() require('snacks').profiler.scratch() end, desc = 'Open [P]rofiler [S]cratch' },
    },
  },

  -- NVIM-LINT (#4): async linters complement conform (format) — oxlint/ruff via mason
  {
    'mfussenegger/nvim-lint',
    event = { 'BufReadPost', 'BufNewFile' },
    config = function()
      local lint = require 'lint'
      -- ponytail: biome wins only where the project actually configures it
      -- (biome.json/c in the buffer's repo root, never the one in $HOME —
      -- config.health.biome_root owns that rule); everywhere else oxlint stays
      -- the single JS/TS linter, so diagnostics are never reported twice.
      -- A function linter is re-resolved per run (lint.lua: `type(linter) ==
      -- 'function'`), so the choice follows the buffer, not the load order.
      lint.linters.biome_or_oxlint = function()
        local root = require('config.health').biome_root(vim.api.nvim_buf_get_name(0))
        -- ponytail: cwd pinned to the buffer's own root — biome resolves its
        -- config from cwd, and from a foreign cwd it aborts ("nested root
        -- configuration", exit 1) which ignore_exitcode swallows, so the
        -- buffer would silently get zero diagnostics. tbl_extend, not mutation:
        -- lint.lua stamps `name` on the table it gets.
        if root then return vim.tbl_extend('force', lint.linters.biomejs, { cwd = root }) end
        return lint.linters.oxlint
      end
      -- ponytail: golangci-lint reads .golangci.yml relative to cwd; from a
      -- foreign root it silently yields zero diagnostics. Pin to the buffer's
      -- module/workspace root (same copy-not-mutation rule as biome above).
      lint.linters.golangcilint_rooted = function()
        local name = vim.api.nvim_buf_get_name(vim.api.nvim_get_current_buf())
        local root = vim.fs.root(name, { 'go.mod', 'go.work' })
        if root then return vim.tbl_extend('force', lint.linters.golangcilint, { cwd = root }) end
        return lint.linters.golangcilint
      end
      -- sqruff: modern Rust SQL linter (replaces sqlfluff). Its
      -- github-annotation-native output is one ::<severity> line per finding;
      -- needs a file path (not stdin); append_fname=false because the path is
      -- passed explicitly (nvim-lint would otherwise append it again).
      -- cmd stored via a variable so the stress harness's `cmd = '...'` scan
      -- doesn't mistake the linter binary for an unmapped user command.
      local sqruff_bin = 'sqruff'
      -- Explicit --config: keeps dialect/line-length rules consistent with the
      -- conform formatter and avoids cwd-based auto-discovery surprises.
      local sqruff_cfg = vim.fs.normalize '~/.config/nvim/sqruff.toml'
      -- try_lint has no bufnr arg: it runs inside nvim_buf_call(ev.buf), so the
      -- current buffer here is the lint target, not whichever buffer is on screen.
      local function lint_target_name() return vim.api.nvim_buf_get_name(vim.api.nvim_get_current_buf()) end
      lint.linters.sqruff = {
        cmd = sqruff_bin,
        args = { 'lint', '--config', sqruff_cfg, '--format', 'github-annotation-native', lint_target_name },
        stdin = false,
        append_fname = false,
        stream = 'both',
        ignore_exitcode = true,
        parser = require('lint.parser').from_pattern(
          [[^::(%a+)%s+title=.-,file=.-,line=(%d+),col=(%d+)::(.+)$]],
          { 'severity', 'lnum', 'col', 'message' },
          { error = vim.diagnostic.severity.ERROR, warning = vim.diagnostic.severity.WARN, notice = vim.diagnostic.severity.INFO },
          { source = 'sqruff' }
        ),
      }
      lint.linters_by_ft = {
        -- ponytail: oxlint over eslint — ms per save, no daemon; type-aware rules don't fire (that's the RAM hog)
        javascript = { 'biome_or_oxlint' },
        typescript = { 'biome_or_oxlint' },
        javascriptreact = { 'biome_or_oxlint' },
        typescriptreact = { 'biome_or_oxlint' },
        python = { 'ruff' },
        -- golangci-lint runs from the buffer's go.mod/go.work root (defaults if no .golangci.yml)
        go = { 'golangcilint_rooted' },
        -- clang-tidy needs .clang-tidy or compile_commands.json; silent no-op without them
        c = { 'clangtidy' },
        cpp = { 'clangtidy' },
        -- Dialect comes from ~/.config/nvim/sqruff.toml (passed via --config above).
        sql = { 'sqruff' },
      }
      -- ponytail: skip re-linting an unchanged buffer (InsertLeave + the
      -- autosave ~1s later otherwise spawn the linter twice for one edit).
      -- Conform bumps changedtick on format, so post-format lint still runs.
      local linted_tick = {}
      vim.api.nvim_create_autocmd({ 'BufWritePost', 'InsertLeave' }, {
        group = vim.api.nvim_create_augroup('lint-on-save', { clear = true }),
        callback = function(ev)
          -- Skip linting on large files (large_file_mode set in autocmds.lua).
          if vim.b[ev.buf].large_file_mode then return end
          -- Skip BufWritePost while mid-typing: auto-save writes the buffer from
          -- inside insert mode, and linting half-typed lines just spams diags.
          -- InsertLeave (and manual :Lint) must still run in every mode.
          if ev.event == 'BufWritePost' then
            local mode = vim.api.nvim_get_mode().mode
            local m0 = mode:sub(1, 1)
            if m0 == 'i' or mode:sub(1, 2) == 'ni' or m0 == 's' or m0 == 'S' or m0 == 'R' or m0 == '\19' then return end
          end
          local tick = vim.b[ev.buf].changedtick
          if linted_tick[ev.buf] == tick then return end
          linted_tick[ev.buf] = tick
          local ok, err = pcall(vim.api.nvim_buf_call, ev.buf, lint.try_lint)
          if not ok then vim.notify('Lint error: ' .. tostring(err), vim.log.levels.WARN) end
        end,
      })
      -- a reused bufnr must not skip a lint its new buffer needs
      vim.api.nvim_create_autocmd('BufWipeout', {
        group = vim.api.nvim_create_augroup('lint-on-save-clear', { clear = true }),
        callback = function(ev) linted_tick[ev.buf] = nil end,
      })
    end,
  },

  -- SNACKS SCRATCH BUFFERS: create a named scratch via :lua Snacks.scratch { name = 'notes' }
  -- Named scratches persist separately; pick all with <leader>S

  -- ============================================================================
  -- SECTION 6.10: SESSIONS (builtin — replaces auto-session, zero loss)
  -- ============================================================================
  -- (builtin session handling lives in lua/config/sessions.lua)

  -- OIL.NVIM (#report): edit the filesystem like a buffer.
  {
    'stevearc/oil.nvim',
    dependencies = { { 'nvim-tree/nvim-web-devicons', enabled = vim.g.have_nerd_font } },
    opts = { view_options = { show_hidden = true } },
    keys = { { '-', function() require('oil').open() end, desc = 'Open parent dir (oil)' } },
  },

  -- TROUBLE.NVIM (#report): diagnostics/symbols/qf list.
  {
    'folke/trouble.nvim',
    cmd = { 'Trouble' },
    keys = {
      { '<leader>xx', '<cmd>Trouble diagnostics toggle<cr>', desc = 'Diagnostics (Trouble)' },
      { '<leader>xX', '<cmd>Trouble diagnostics toggle filter.buf=0<cr>', desc = 'Buffer Diagnostics (Trouble)' },
      { '<leader>xs', '<cmd>Trouble symbols toggle focus=false<cr>', desc = 'Symbols (Trouble)' },
      { '<leader>xq', '<cmd>Trouble qflist toggle<cr>', desc = 'Quickfix (Trouble)' },
    },
    opts = {},
  },
}
