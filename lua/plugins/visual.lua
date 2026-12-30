-- lua/plugins/visual.lua — SECTION 6.1: UI & VISUAL ENHANCEMENTS
-- Plugins that change how Neovim looks and feels.
-- Split from init.lua (see SECTION INDEX there). Comments kept verbatim.

---@module 'lazy'
---@type LazySpec
return {
  -- GUESS INDENT
  -- WHAT: Automatically detects indentation settings (tabs vs spaces, width)
  -- TO CHANGE: Remove this plugin if you prefer manual settings
  -- EFFECT: When you open a file, it detects if it uses 2-space, 4-space, or tabs
  --         and sets your indent settings accordingly. Very small, safe to keep.
  -- BufReadPre (not Post): the plugin registers its own BufReadPost worker on
  -- setup, and autocmds registered during an event don't run for that event.
  { 'NMAC427/guess-indent.nvim', event = 'BufReadPre', opts = {} },

  -- GITSIGNS
  -- WHAT: Shows git change indicators in the left gutter (next to line numbers)
  -- TO CHANGE: Modify the sign characters in opts.signs, or set enabled = false
  -- EFFECT: + = added line, ~ = changed line, _ = deleted line
  --         Also provides git hunk navigation and staging
  -- LOADING: BufReadPost = loads when you open a file (not at startup)
  -- PERFORMANCE: Saves ~20-60ms by deferring load
  {
    'lewis6991/gitsigns.nvim',
    event = { 'BufReadPost', 'BufNewFile' },
    ---@module 'gitsigns'
    ---@type Gitsigns.Config
    ---@diagnostic disable-next-line: missing-fields
    opts = {
      signs = {
        add = { text = '+' }, ---@diagnostic disable-line: missing-fields
        change = { text = '~' }, ---@diagnostic disable-line: missing-fields
        delete = { text = '_' }, ---@diagnostic disable-line: missing-fields
        topdelete = { text = '‾' }, ---@diagnostic disable-line: missing-fields
        changedelete = { text = '~' }, ---@diagnostic disable-line: missing-fields
      },
      -- Skip attaching on large files (large_file_mode set in autocmds.lua).
      on_attach = function(bufnr)
        if vim.b[bufnr].large_file_mode then return false end
      end,
    },
  },

  -- WHICH-KEY
  -- WHAT: Shows a popup with available keybindings after you press a key
  -- TO CHANGE: Add more groups in opts.spec, or change delay
  -- EFFECT: After pressing <leader>, you'll see a list of available keys
  --         and what they do. Helps discover and remember keybindings.
  -- LOADING: VeryLazy = loads after UI is ready
  -- PERFORMANCE: 200ms delay balances responsiveness with performance
  {
    'folke/which-key.nvim',
    event = 'VeryLazy',
    ---@module 'which-key'
    ---@type wk.Opts
    ---@diagnostic disable-next-line: missing-fields
    opts = {
      delay = 200, -- Delay before showing which-key (ms)
      icons = { mappings = vim.g.have_nerd_font },

      -- Document existing key chains (groups of related keymaps)
      -- Add your own groups here for better organization
      spec = {
        { '<leader>s', group = '[S]earch', mode = { 'n', 'v' } },
        { '<leader>t', group = '[T]erminal / [T]oggles / [T]est / [T]heme' },
        { '<leader>m', group = '[M]olten', mode = { 'n', 'v' } },
        { '<leader>d', group = '[D]ebug', mode = { 'n', 'v' } },
        { '<leader>f', group = '[F]ile / [F]ind / [F]ormat' },
        { '<leader>r', group = '[R]un / [R]efactor', mode = { 'n', 'v' } },
        { '<leader>p', group = '[P]rofiler' },
        { '<leader>g', group = '[G]it' },
        { '<leader>u', group = '[U]I' },
        { '<leader>ug', group = '[G]it [B]lame' },
        { '<leader>y', group = '[Y]ank' },
        { '<leader>h', group = '[H]ost preview / [H]TTP' },
        { '<leader>l', group = '[L]SP' },
        -- report-pick namespaces (bd/bp, xx..xq, va/vv) had no group label,
        -- so which-key showed them as bare keys under an unlabeled prefix
        { '<leader>b', group = '[B]uffer' },
        { '<leader>x', group = '[X] Trouble / Diagnostics' },
        { '<leader>v', group = '[V]isits (mini.visits)' },
        -- <leader>n is a group only: a direct action there would shadow <leader>nt*
        { '<leader>n', group = '[N]otifications / [N]eovim tips' },
        { '<leader>nt', group = '[N]eovim [T]ips' },
        { 'gr', group = 'LSP Actions', mode = { 'n', 'v' } },
        { 'gs', group = 'Surround', mode = { 'n', 'v', 'o' } },
      },
    },
  },

  -- NOTE: Plugins can specify dependencies.
  --
  -- The dependencies are proper plugin specifications as well - anything
  -- you do for a plugin at the top level, you can do for a dependency.
  --
  -- Use the `dependencies` key to specify the dependencies of a particular plugin
  -- NEOGIT (#report): magit-like git UI.
  {
    'NeogitOrg/neogit',
    cmd = 'Neogit',
    keys = { { '<leader>gn', '<cmd>Neogit<cr>', desc = '[G]it [N]eogit' } },
    dependencies = { 'nvim-lua/plenary.nvim' },
    opts = {},
  },
}
