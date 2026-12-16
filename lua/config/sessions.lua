---@module 'config.sessions'
-- BUILTIN SESSIONS (replaces rmagatti/auto-session, zero loss via :mksession)
-- Split from init.lua. Required after lazy.nvim setup (see init.lua).
-- ponytail: native mksession + VimEnter/VimLeave autocmds; no plugin needed
-- `nvim` with no args in a cwd restores that cwd's session if present (buffers + last file)

vim.o.sessionoptions = 'blank,buffers,curdir,folds,help,tabpages,winsize,winpos,terminal,localoptions'
local M = {}
local suppressed = { ['~/'] = true, ['~/Downloads'] = true, ['/etc'] = true, ['/tmp'] = true }
-- one normalizer for cwds and temp roots: strip trailing slashes, '/' for empty
local function norm_path(p)
  p = (p or ''):gsub('/+$', '')
  if p == '' then p = '/' end
  return p
end
-- normalize a cwd to the exact string the session name is derived from:
-- resolved, absolute, no trailing slash (so `/a/b` and `/a/b/` share one file)
local function norm_cwd(cwd)
  cwd = cwd and vim.fn.fnamemodify(vim.fn.resolve(cwd), ':p') or vim.fn.fnamemodify(vim.fn.resolve(vim.fn.getcwd()), ':p')
  return norm_path(cwd)
end
-- shared predicate: exact matches for ~, ~/Downloads, /etc, /tmp, plus the
-- whole temp tree. `/` is never a temp *subtree*, or TMPDIR='/' suppresses all.
local function is_suppressed(cwd)
  cwd = norm_path(cwd or vim.uv.cwd() or vim.fn.getcwd())
  for d in pairs(suppressed) do
    if cwd == norm_path(vim.fn.expand(d)) then return true end -- exact only; not subdirs (fixes ~/ blocking ~/projects/*)
  end
  -- temp is different: every throwaway cwd under it (test sandboxes, /tmp/nvim/*)
  -- would otherwise leave a session that clutters the dashboard `s` picker.
  local temp = norm_path(os.getenv 'TMPDIR' or os.getenv 'TEMP' or os.getenv 'TMP' or '/tmp')
  if cwd == temp then return true end
  if temp ~= '/' and cwd:sub(1, #temp + 1) == temp .. '/' then return true end
  return false
end
local function session_file_for(cwd)
  cwd = norm_cwd(cwd)
  -- ponytail: the escaped path alone is lossy — `/a/b` and `/a%b` both escaped
  -- to `%a%b` and clobbered each other's session. 8 hex chars of sha256 on the
  -- raw path keeps the name readable and makes it collision-free.
  local esc = cwd:gsub('[^%w]+', '%%')
  return vim.fn.stdpath 'data' .. '/sessions/' .. esc .. '-' .. vim.fn.sha256(cwd):sub(1, 8) .. '.vim'
end
local function session_file() return session_file_for(nil) end
-- one sessions-dir listing shared by find_session_for + dashboard picker.
-- (glob returns {} on a missing dir; fs.dir errors, so guard with fs_stat.)
local function session_files(dir)
  local out = {}
  if vim.uv.fs_stat(dir) == nil then return out end
  for name, t in vim.fs.dir(dir) do
    if t == 'file' and name:match '%.vim$' then
      local st = vim.uv.fs_stat(dir .. '/' .. name)
      out[#out + 1] = { path = dir .. '/' .. name, mtime = st and st.mtime.sec or 0 }
    end
  end
  table.sort(out, function(a, b) return a.mtime > b.mtime end)
  return out
end
-- find existing session for cwd by scanning cd line (supports legacy %2F names)
local function find_session_for(cwd)
  local norm = norm_cwd(cwd)
  local f = session_file_for(norm)
  -- callers always get a path (stress/tests rely on that), but a suppressed cwd
  -- must never be revived from a scan hit left by an older session write.
  if is_suppressed(norm) then return f end
  -- single-pass scan: has_badd and the cd line in one readfile
  local function scan(p)
    if vim.fn.filereadable(p) ~= 1 then return false, nil end
    local has, cd_norm = false, nil
    for _, l in ipairs(vim.fn.readfile(p)) do
      if l:match '^badd' then has = true end
      if cd_norm == nil then
        local cd = l:match '^cd%s+(.+)$'
        if cd then
          cd_norm = vim.fn.fnamemodify(vim.fn.expand(cd), ':p'):gsub('/+$', '')
          if cd_norm == '' then cd_norm = '/' end
        end
      end
    end
    return has, cd_norm
  end
  if scan(f) then return f end
  local dir = vim.fn.stdpath 'data' .. '/sessions'
  local best, best_time = nil, -1
  for _, e in ipairs(session_files(dir)) do
    local has, cd_norm = scan(e.path)
    if has and cd_norm == norm and e.mtime > best_time then
      best, best_time = e.path, e.mtime
    end
  end
  if best then return best end
  return f
end
-- recency-ordered project list for the dashboard resume row: one entry per
-- distinct cwd label seen in the session files, newest mtime wins (equal mtime
-- -> lexicographically smaller path wins the slot and sorts first)
local function list_projects(dir)
  local seen = {}
  for _, e in ipairs(session_files(dir)) do
    if vim.fn.filereadable(e.path) == 1 then
      local label, has_badd
      for _, l in ipairs(vim.fn.readfile(e.path)) do
        if l:match '^badd' then has_badd = true end
        local cd = l:match '^cd%s+(.+)$'
        if cd and not label then -- first cd line wins; keep scanning for badd
          label = vim.fn.fnamemodify(vim.fn.expand(cd), ':p'):gsub('/+$', '')
          if label == '' then label = '/' end
        end
      end
      if has_badd and label and not is_suppressed(label) then
        local cur = seen[label]
        if not cur or e.mtime > cur.mtime or (e.mtime == cur.mtime and e.path < cur.path) then
          seen[label] = { label = label, path = e.path, mtime = e.mtime }
        end
      end
    end
  end
  local out = {}
  for _, p in pairs(seen) do
    out[#out + 1] = p
  end
  table.sort(out, function(a, b) return a.mtime > b.mtime or (a.mtime == b.mtime and a.path < b.path) end)
  return out
end
-- module-visible accessors (primary API)
M.is_suppressed = is_suppressed
M.find_session_for = find_session_for
M.session_files = session_files
M.session_file_for = session_file_for
M.list_projects = list_projects
-- compatible names for callers / brief examples
M.find_session = find_session_for
M.session_file = session_file
-- compat shim: keep _G globals working during transition. They remain direct
-- aliases to the module functions above, so behavior and identity are unchanged.
-- Log any legacy use by grepping _G._builtin_* call sites; tracked centrally.
_G._builtin_find_session = find_session_for
_G._builtin_session_files = session_files
_G._builtin_list_projects = list_projects
-- expose the path builder too, so the dashboard's `s` cannot drift from the
-- name VimLeavePre actually writes
_G._builtin_session_file = session_file_for
-- ponytail: no auto-restore on VimEnter; dashboard is default, `s` restores (see spec.lua)
-- helpers kept for `s` (find_session_for / session_file)
vim.api.nvim_create_autocmd('VimLeavePre', {
  -- ponytail: named group required so <leader>ur>'s reload doesn't stack a
  -- second session writer (AGENTS.md trap 2)
  group = vim.api.nvim_create_augroup('BuiltinSessions', { clear = true }),
  callback = function()
    if is_suppressed() then return end
    -- don't overwrite good session with empty dashboard/no-file state
    local has_file = false
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
      if
        vim.api.nvim_buf_is_loaded(b)
        and vim.bo[b].buflisted
        and vim.bo[b].buftype == ''
        and vim.api.nvim_buf_get_name(b) ~= ''
        and vim.bo[b].filetype ~= 'dashboard'
      then
        has_file = true
        break
      end
    end
    if not has_file then return end
    vim.fn.mkdir(vim.fn.stdpath 'data' .. '/sessions', 'p')
    vim.cmd('silent! mksession! ' .. vim.fn.fnameescape(session_file()))
  end,
})

return M
