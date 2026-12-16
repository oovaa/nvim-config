-- lua/plugins/treesitter.lua — SECTION 6.8: SYNTAX HIGHLIGHTING
-- Plugins that provide syntax highlighting and code parsing.
-- Split from init.lua (see SECTION INDEX there). Comments kept verbatim.

---@module 'lazy'
---@type LazySpec
return {
  -- TREESITTER
  -- WHAT: Provides accurate, incremental syntax highlighting and text objects
  -- TO CHANGE: Install more parsers with `:TSInstall <language>`
  -- EFFECT: Better syntax highlighting than traditional regex-based highlighting
  --         Enables features like incremental selection, text objects
  -- LOADING: BufReadPost = loads when you open a file
  {
    'nvim-treesitter/nvim-treesitter',
    branch = 'main',
    event = { 'BufReadPost', 'BufNewFile' },
    config = function()
      -- main branch setup only takes install_dir; highlighting comes from
      -- vim.treesitter.start below; indent comes from runtime ftplugins
      -- (vim.treesitter has no indent API).
      require('nvim-treesitter').setup {}

      local function parser_path(lang) return vim.fs.joinpath(vim.fn.stdpath 'data', 'site', 'parser', lang .. '.so') end

      -- Bootstrap the parsers for the filetypes this config is actually used
      -- with, so the FileType autocmd below usually finds them already built.
      -- Scheduled after startup so opening one of these languages never
      -- blocks on a compile; a language OUTSIDE the list still compiles
      -- synchronously on first open via the FileType fallback below. pcall'd so
      -- a missing toolchain is a debug line and not an error, and attempted at
      -- most once per session (vim.g survives <leader>ur; the table only ever gains
      -- one key per language, so it cannot grow per reload).
      -- ponytail: no executable detection here — nvim-treesitter compiles every
      -- grammar with the tree-sitter CLI, and TSInstall's pcall covers its
      -- absence; :checkhealth config reports a missing CLI.
      -- shortcut: one flat install attempt per language per session, with no
      -- toolchain probe — check `tree-sitter` per language when you need
      -- preconditions. Headless is skipped: nothing to highlight to save time.
      vim.g.treesitter_bootstrap = vim.g.treesitter_bootstrap or {}
      vim.defer_fn(function()
        if #vim.api.nvim_list_uis() == 0 then return end
        -- Skip the whole bootstrap when the tree-sitter CLI is missing: every
        -- TSInstall would just spawn-fail and waste startup work.
        if vim.fn.executable 'tree-sitter' == 0 then return end
        local marks, todo = vim.g.treesitter_bootstrap or {}, {}
        for _, lang in ipairs {
          'lua',
          'vim',
          'javascript',
          'typescript',
          'tsx',
          'html',
          'css',
          'python',
          'json',
          'yaml',
          'markdown',
          'markdown_inline',
          'dockerfile',
          'nginx',
          'vue',
          'bash',
          'c',
          'cpp',
          'rust',
          'go',
          'gomod',
          'gosum',
          'gowork',
          'java',
          'toml',
          'xml',
          'sql',
        } do
          if not marks[lang] and vim.uv.fs_stat(parser_path(lang)) == nil then
            marks[lang] = true -- at most one attempt per session
            table.insert(todo, lang)
          end
        end
        -- vim.g hands out a copy of a dict global, so assign the marks back as
        -- a whole table: `vim.g.treesitter_bootstrap[lang] = true` is a no-op.
        vim.g.treesitter_bootstrap = marks
        if #todo > 0 then pcall(vim.cmd, 'TSInstall ' .. table.concat(todo, ' ')) end
      end, 250)

      -- Enable treesitter highlighting via Neovim built-in APIs (main branch doesn't support old config)
      local function start(bufnr)
        -- ponytail: plugin/scratch buffers (snacks_notif, qf, help...) have
        -- filetypes with no parser; skip them so TSInstall never warns.
        if vim.bo[bufnr].buftype ~= '' then return end
        -- ponytail: skip treesitter on minified bundles / huge files (>200KB);
        -- the parser chokes on them. Legacy regex highlighting covers it.
        -- Raise/lower the size cap here if you want treesitter everywhere.
        local name = vim.api.nvim_buf_get_name(bufnr)
        local ok_stat, stat = pcall(vim.uv.fs_stat, name)
        if ok_stat and stat and stat.size > 200 * 1024 then
          vim.treesitter.stop(bufnr)
          return
        end
        if name:match '%.min%.' then return end
        local ft = vim.bo[bufnr].filetype
        if ft and ft ~= '' then
          -- ponytail: compound fts (yaml.docker-compose) have no own parser;
          -- TSInstall would error, so install/check the base language. Same
          -- for react compound filetypes — `typescriptreact` resolves to the
          -- `tsx` parser (javascriptreact likewise), never to the literal ft.
          local ft_map = { typescriptreact = 'tsx', javascriptreact = 'javascript', typescriptjsx = 'tsx', sh = 'bash', jsonc = 'json' }
          local lang = ft_map[ft] or ft:match '^[^.]+'
          -- same once-per-session state as the bootstrap above, so a language
          -- whose build failed is not retried on every buffer of that type
          local marks = vim.g.treesitter_bootstrap or {}
          if #vim.api.nvim_list_uis() > 0 and vim.fn.executable 'tree-sitter' == 1 and not marks[lang] and vim.uv.fs_stat(parser_path(lang)) == nil then
            marks[lang] = true
            vim.g.treesitter_bootstrap = marks -- whole table, see the note above
            pcall(vim.cmd, 'TSInstall ' .. lang)
          end
        end
        -- ponytail: schedule the start so a slow parser build doesn't block
        -- first paint of the startup file (measured 380-610ms on TS files).
        vim.schedule(function()
          if not vim.api.nvim_buf_is_valid(bufnr) then return end
          local ok_ts = pcall(vim.treesitter.start, bufnr)
          -- ponytail: treesitter-backed folding only where a parser actually
          -- attached; manual folding stays the fallback (and large-file mode).
          if ok_ts then
            for _, win in ipairs(vim.api.nvim_list_wins()) do
              if vim.api.nvim_win_get_buf(win) == bufnr then
                vim.wo[win].foldmethod = 'expr'
                vim.wo[win].foldexpr = 'v:lua.vim.treesitter.foldexpr()'
                vim.wo[win].foldlevel = 99
              end
            end
          end
        end)
      end

      vim.api.nvim_create_autocmd('FileType', {
        group = vim.api.nvim_create_augroup('treesitter-start', { clear = true }),
        callback = function(args) start(args.buf) end,
      })
      -- The startup file's FileType event can precede lazy loading this spec.
      for _, buf in ipairs(vim.api.nvim_list_bufs()) do
        if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].buftype == '' then start(buf) end
      end
    end,
  },

  {
    'windwp/nvim-ts-autotag',
    ft = { 'html', 'javascriptreact', 'typescriptreact', 'svelte', 'vue', 'xml' },
    config = function() require('nvim-ts-autotag').setup {} end,
  },

  -- Treesitter textobjects (main-branch API; API-sensitive — pin if unstable).
  -- ponytail: minimal guarded config; legacy `nvim-treesitter.configs` module is gone on main.
  {
    'nvim-treesitter/nvim-treesitter-textobjects',
    branch = 'main',
    event = { 'BufReadPost', 'BufNewFile' },
    dependencies = { 'nvim-treesitter/nvim-treesitter' },
    config = function()
      local ok, ts_to = pcall(require, 'nvim-treesitter-textobjects')
      if not ok then return end
      pcall(ts_to.setup, {
        select = { lookahead = true },
        move = { set_jumps = true },
      })

      local function sel(query)
        return function()
          local bufnr = vim.api.nvim_get_current_buf()
          if not vim.treesitter.get_parser(bufnr, nil, { error = false }) then return end
          local s = require 'nvim-treesitter-textobjects.select'
          if s.select_textobject then return s.select_textobject(query, 'textobjects') end
        end
      end
      local function mv(fn, query)
        return function()
          local bufnr = vim.api.nvim_get_current_buf()
          if not vim.treesitter.get_parser(bufnr, nil, { error = false }) then return end
          local m = require 'nvim-treesitter-textobjects.move'
          if m[fn] then return m[fn](query, 'textobjects') end
        end
      end
      local function sw(fn, query)
        return function()
          local bufnr = vim.api.nvim_get_current_buf()
          if not vim.treesitter.get_parser(bufnr, nil, { error = false }) then return end
          local s = require 'nvim-treesitter-textobjects.swap'
          if s[fn] then return s[fn](query) end
        end
      end
      local xo = { 'x', 'o' }
      -- aa/ia avoided: mini.ai remaps around_next/inside_next to aa/ii.
      -- ]c/[c avoided: git hunk navigation in keymaps.lua.
      for _, m in ipairs {
        { xo, 'af', sel '@function.outer', 'TS function outer' },
        { xo, 'if', sel '@function.inner', 'TS function inner' },
        { xo, 'ac', sel '@class.outer', 'TS class outer' },
        { xo, 'ic', sel '@class.inner', 'TS class inner' },
        { xo, 'aP', sel '@parameter.outer', 'TS parameter outer' },
        { xo, 'iP', sel '@parameter.inner', 'TS parameter inner' },
        { 'n', ']m', mv('goto_next_start', '@function.outer'), 'Next function start' },
        { 'n', '[m', mv('goto_previous_start', '@function.outer'), 'Prev function start' },
        { 'n', ']M', mv('goto_next_end', '@function.outer'), 'Next function end' },
        { 'n', '[M', mv('goto_previous_end', '@function.outer'), 'Prev function end' },
        { 'n', ']C', mv('goto_next_start', '@class.outer'), 'Next class start' },
        { 'n', '[C', mv('goto_previous_start', '@class.outer'), 'Prev class start' },
        { 'n', ']a', sw('swap_next', '@parameter.inner'), 'Swap next parameter' },
        { 'n', '[a', sw('swap_previous', '@parameter.inner'), 'Swap prev parameter' },
      } do
        pcall(vim.keymap.set, m[1], m[2], m[3], { desc = m[4] })
      end
    end,
  },
}
