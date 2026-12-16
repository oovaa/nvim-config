-- lua/plugins/appearance.lua — SECTION 6.15: VISUAL ENHANCEMENTS
-- Plugins that enhance the visual appearance of code.
-- Split from init.lua (see SECTION INDEX there). Comments kept verbatim.

---@module 'lazy'
---@type LazySpec
return {
  -- RENDER-MARKDOWN
  -- WHAT: Better markdown rendering with icons, boxes, and formatting
  -- TO CHANGE: Remove if you prefer plain markdown
  -- EFFECT: Markdown headings get icons, code blocks get boxes,
  --         checkboxes get rendered as [ ] and [x]
  -- LOADING: ft = only loads for markdown files
  {
    'MeanderingProgrammer/render-markdown.nvim',
    ft = { 'markdown', 'markdown.*' },
    dependencies = { 'nvim-tree/nvim-web-devicons' },
    -- ponytail: guard per buffer in config. A `cond` runs once at lazy.setup()
    -- against the startup buffer only — it either disables rendering for the
    -- whole session or never guards a large file opened later.
    opts = {},
    config = function(_, opts)
      local render = require 'render-markdown'
      local api = require 'render-markdown.api'
      render.setup(opts)
      local guard = function(buf)
        if not vim.api.nvim_buf_is_valid(buf) then return end
        local ft = vim.bo[buf].filetype
        if ft ~= 'markdown' and not ft:match '^markdown%.' then return end -- markdown.mdx et al.
        local name = vim.api.nvim_buf_get_name(buf)
        local ok, st = pcall(vim.uv.fs_stat, name)
        if ok and st and st.size > 200 * 1024 then pcall(vim.api.nvim_buf_call, buf, function() api.buf_disable() end) end
      end
      -- filetype, not *.md: .markdown/.mdx buffers are markdown too, and the
      -- byte threshold (fs_stat.size) stays the same for every extension.
      vim.api.nvim_create_autocmd('FileType', {
        group = vim.api.nvim_create_augroup('render-markdown-size-guard', { clear = true }),
        pattern = { 'markdown', 'markdown.*' },
        callback = function(ev) guard(ev.buf) end,
      })
      for _, buf in ipairs(vim.api.nvim_list_bufs()) do
        guard(buf)
      end
    end,
  },

  -- COLORIZER
  -- WHAT: Highlights hex (#ff00aa) and named colors inline
  -- TO CHANGE: <leader>uc to toggle
  -- EFFECT: Color swatches appear behind color codes in any buffer
  -- LOADING: ft = only loads for color-relevant filetypes; <leader>uc /
  --         :ColorizerToggle loads it on demand elsewhere. (ft uses FileType
  --         so the startup file is covered, unlike BufRead.)
  {
    -- Maintained drop-in fork of norcalli/nvim-colorizer.lua (the original is
    -- unmaintained and uses vim.tbl_flatten, removed in Nvim 0.13).
    'catgoose/nvim-colorizer.lua',
    ft = { 'css', 'html', 'javascript', 'javascriptreact', 'typescript', 'typescriptreact', 'lua', 'vim', 'toml' },
    cmd = 'ColorizerToggle',
    config = function()
      local color_fts = { 'css', 'html', 'javascript', 'javascriptreact', 'typescript', 'typescriptreact', 'lua', 'vim', 'toml' }
      require('colorizer').setup {
        filetypes = color_fts,
        user_default_options = {
          RGB = true,
          RRGGBB = true,
          names = true,
          css = true,
        },
      }
      -- ponytail: 200KB guard mirrors treesitter; detach only, toggle still works per buffer.
      vim.api.nvim_create_autocmd('BufWinEnter', {
        group = vim.api.nvim_create_augroup('colorizer-size-guard', { clear = true }),
        callback = function(ev)
          if not vim.tbl_contains(color_fts, vim.bo[ev.buf].filetype) then return end
          local name = vim.api.nvim_buf_get_name(ev.buf)
          -- getfsize returns -1/-2 on error; fs_stat nil-check is exact.
          local ok, st = pcall(vim.uv.fs_stat, name)
          if name ~= '' and ok and st and st.size > 200 * 1024 then pcall(require('colorizer').detach_from_buffer, ev.buf) end
        end,
      })
    end,
  },

  -- For additional information with loading, sourcing and examples see `:help lazy.nvim-🔌-plugin-spec`
  -- Or use <space>sh then write `lazy.nvim-plugin`
  -- you can continue same window with `<space>sr` which resumes last snacks search
}
