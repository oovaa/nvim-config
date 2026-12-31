---@module 'custom.ui.tabline'
local M = {}
local statusline = require 'custom.ui.statusline'
-- Cache the buflisted buffer list; invalidated on buffer add/remove.
M._bufs = nil
M._names = nil

-- builtin tabline (replaces bufferline.nvim) — buffers as tabs, diagnostics + modified dot
function M.setup_bufferline()
  local function define_hl()
    -- ponytail: adaptive dot fg + seamless bg — TabLine* bg may be nil (transparent themes)
    local sel = vim.api.nvim_get_hl(0, { name = 'TabLineSel' })
    local norm = vim.api.nvim_get_hl(0, { name = 'TabLine' })
    -- accent fallback from the theme's live highlights (statusline uses
    -- String's fg for green); hex is the last resort when the group is absent.
    local function live_fg(name)
      local ok, h = pcall(vim.api.nvim_get_hl, 0, { name = name, link = false })
      if ok and type(h) == 'table' and type(h.fg) == 'number' then return string.format('#%06x', h.fg) end
      return nil
    end
    local function fg_for(bg)
      if not bg then return live_fg 'String' or '#9ece6a' end
      local r = math.floor(bg / 65536) % 256
      local g = math.floor(bg / 256) % 256
      local b = bg % 256
      local luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
      -- light bg -> dark green for contrast, dark bg -> light green
      if luma > 140 then
        return '#005f00'
      else
        return '#9ece6a'
      end
    end
    local function set_mod(name, bg)
      local fg = fg_for(bg)
      if bg then
        vim.api.nvim_set_hl(0, name, { fg = fg, bg = string.format('#%06x', bg), bold = true })
      else
        -- transparent theme: no bg so dot inherits TabLine bg. nvim_set_hl
        -- replaces the whole definition, so no separate clear is needed.
        vim.api.nvim_set_hl(0, name, { fg = fg, bold = true })
      end
    end
    set_mod('TabLineMod', norm.bg)
    set_mod('TabLineModSel', sel.bg)
  end
  define_hl()
  local grp = vim.api.nvim_create_augroup('BuiltinTabline', { clear = true })
  vim.api.nvim_create_autocmd('ColorScheme', { group = grp, callback = define_hl })
  -- Click a buffer tab to switch to it (mouse enabled). Only left-click
  -- switches; anything else is ignored so right-click menus keep working.
  _G._builtin_tabclick = function(bufnr, _, button)
    if button == 'l' and vim.api.nvim_buf_is_valid(bufnr) then vim.api.nvim_set_current_buf(bufnr) end
  end
  -- Vimscript wrapper (capitalized) so the tabline %@...@ mouse-click actually
  -- resolves; lowercase Lua globals are not callable from %@ click items.
  vim.api.nvim_exec2(
    [[function! BuiltinTabclick(minwid, clicks, button, mod)
      call v:lua._builtin_tabclick(a:minwid, a:clicks, a:button, a:mod)
    endfunction]],
    {}
  )
  -- ponytail: labeled segments ('E2 W1') not bare numbers ('2 1') — E/W/I/H letters
  -- with the standard Diagnostic* hl groups, so the tabline reads at a glance.
  local function diag_seg(n, letter, hl) return n > 0 and ('%#' .. hl .. '#' .. letter .. n .. ' ') or '' end
  -- %-escape buffer names before they join the tabline (which re-parses % items)
  local function esc(s) return (s:gsub('%%', '%%%%')) end
  _G._builtin_tabline = function()
    if M._bufs == nil then
      local out = {}
      for _, buf in ipairs(vim.api.nvim_list_bufs()) do
        if vim.bo[buf].buflisted then out[#out + 1] = buf end
      end
      M._bufs = out
    end
    if M._names == nil then
      local paths, counts = {}, {}
      for i, buf in ipairs(M._bufs) do
        paths[i] = vim.api.nvim_buf_get_name(buf)
        local base = vim.fn.fnamemodify(paths[i], ':t')
        counts[base] = (counts[base] or 0) + 1
      end
      -- a candidate is shared when another buffer's absolute path ends with it
      local function ambiguous(buf, path, cand)
        for j, other in ipairs(M._bufs) do
          if other ~= buf and paths[j] ~= path and paths[j]:sub(-(#cand + 1)) == '/' .. cand then return true end
        end
        return false
      end
      M._names = {}
      for i, buf in ipairs(M._bufs) do
        local path = paths[i]
        local base = vim.fn.fnamemodify(path, ':t')
        local name
        if path == '' then
          name = '[No Name]'
        elseif counts[base] == 1 then
          name = base
        else
          local comps = {}
          for comp in path:gmatch '[^/]+' do
            comps[#comps + 1] = comp
          end
          local k, cand = #comps - 1, base
          while ambiguous(buf, path, cand) and k > 0 do
            cand = comps[k] .. '/' .. cand
            k = k - 1
          end
          name = ambiguous(buf, path, cand) and path or cand
        end
        M._names[buf] = name
      end
    end
    local s, idx = '', 0
    for i, buf in ipairs(M._bufs) do
      if vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].buflisted then
        idx = idx + 1
        local name = esc(M._names[buf] or '[No Name]')
        local is_cur = buf == vim.api.nvim_get_current_buf()
        local hl = is_cur and '%#TabLineSel#' or '%#TabLine#'
        local cnt = statusline._diag_counts[buf] or statusline._count_diags(buf)
        local diag = diag_seg(cnt.e, 'E', 'DiagnosticError')
          .. diag_seg(cnt.w, 'W', 'DiagnosticWarn')
          .. diag_seg(cnt.i, 'I', 'DiagnosticInfo')
          .. diag_seg(cnt.h, 'H', 'DiagnosticHint')
        local mod_hl = is_cur and '%#TabLineModSel#' or '%#TabLineMod#'
        local mod = vim.bo[buf].modified and ' ' .. mod_hl .. '●' .. hl or ''
        s = s .. '%' .. buf .. '@BuiltinTabclick@' .. hl .. ' ' .. idx .. ' ' .. name .. mod .. (diag ~= '' and ' ' .. diag or '') .. ' %X%*'
      end
    end
    return s .. '%#TabLineFill#%='
  end
  -- showtabline=2 always draws the bar, even for one buffer; 1 only counts
  -- tab pages, not buffers. Hide it until a second listed buffer exists.
  local function update_showtabline()
    local listed = 0
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      if vim.bo[buf].buflisted then listed = listed + 1 end
    end
    vim.o.showtabline = listed > 1 and 2 or 0
  end
  local grp = vim.api.nvim_create_augroup('BuiltinTablineCache', { clear = true })
  vim.api.nvim_create_autocmd({ 'BufAdd', 'BufDelete', 'BufWipeout', 'BufFilePost', 'OptionSet' }, {
    group = grp,
    callback = function(ev)
      if ev.event == 'OptionSet' and ev.match ~= 'buflisted' then return end
      M._bufs = nil
      M._names = nil
      update_showtabline()
      -- deletion events fire before the buffer list settles (and before Vim
      -- creates the replacement empty buffer); recheck once on the next tick.
      vim.schedule(update_showtabline)
    end,
  })
  vim.o.tabline = '%!v:lua._builtin_tabline()'
  update_showtabline()
end

-- aliases for modular entry points
M.setup = M.setup_bufferline

return M
