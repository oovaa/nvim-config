---@module 'custom.ui.init'
-- BUILTIN UI wiring (replaces bufferline/lualine/alpha — no plugin, zero loss).
-- statusline/tabline/dashboard via lua/custom/ui/spec.lua (pure nvim 0.12).
-- Split from init.lua. Required after lazy.nvim setup (see init.lua).

local M = {}

local function run(name, fn)
  local ok, err = pcall(fn)
  if not ok then vim.notify(('UI setup %s failed: %s'):format(name, tostring(err)), vim.log.levels.ERROR) end
end

function M.setup()
  run('statusline', function() require('custom.ui.statusline').setup_lualine() end)
  run('tabline', function() require('custom.ui.tabline').setup_bufferline() end)
  run('dashboard', function() require('custom.ui.dashboard').setup_starter() end)
end

return M
