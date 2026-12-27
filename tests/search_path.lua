-- Path-scoped pattern search: <leader>fp / :NVFSearchPath and grep filters
-- with an explicit path, using the offline grep fallback.
local failures = 0
local function check(name, ok, detail)
  print(string.format('%s %s%s', ok and 'ok  ' or 'FAIL', name,
    detail and (' -- ' .. tostring(detail)) or ''))
  if not ok then failures = failures + 1 end
end

local picker = require('forge.picker')

check('mapping <leader>fp defined', vim.fn.maparg('<leader>fp', 'n') ~= '')
check(':NVFSearchPath command available',
  vim.fn.exists(':NVFSearchPath') == 2)

local root = vim.fn.tempname()
local sub = root .. '/sub'
local spaced = root .. '/space dir'
vim.fn.mkdir(sub, 'p')
vim.fn.mkdir(spaced, 'p')
vim.fn.writefile({ 'context line', 'target_token inside' },
  sub .. '/target.txt')
vim.fn.writefile({ 'other_token inside' }, sub .. '/other.txt')
vim.fn.writefile({ 'outside_token outside' },
  root .. '/outside.txt')
vim.fn.writefile({ 'target_token outside copy' },
  root .. '/rootcopy.txt')
vim.fn.writefile({ 'space_token inside' }, spaced .. '/a b.txt')
vim.fn.chdir(root)

local function picker_win()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == 'TelescopePrompt' then
      return win
    end
  end
end

local function wait_picker()
  return vim.wait(2500, function() return picker_win() ~= nil end, 50)
end

local function close_picker()
  if picker_win() then
    vim.api.nvim_feedkeys(
      vim.api.nvim_replace_termcodes('<Esc>', true, false, true), 'x', true)
    vim.wait(800, function() return picker_win() == nil end, 25)
  end
end

local function name_of(buf)
  return vim.fn.fnamemodify(vim.api.nvim_buf_get_name(buf), ':p')
end

local function feed(keys)
  vim.api.nvim_feedkeys(
    vim.api.nvim_replace_termcodes(keys, true, false, true), 'x', true)
end

-- Invalid paths warn and do not open a picker.
picker.search_path({ path = root .. '/does-not-exist', force_grep = true })
vim.wait(300)
check('missing search path does not open picker', picker_win() == nil)

-- A pattern that only exists outside the chosen directory yields no result.
local outside_path = root .. '/outside.txt'
picker.search_path({ path = sub, force_grep = true })
check('directory path opens picker', wait_picker())
feed('outside_token')
vim.wait(2000)
feed('<CR>')
vim.wait(800)
local opened_outside = name_of(0) == outside_path
for _, buf in ipairs(vim.api.nvim_list_bufs()) do
  if vim.api.nvim_buf_is_valid(buf) and name_of(buf) == outside_path then
    opened_outside = true
  end
end
check('directory search ignores files outside the path', not opened_outside,
  'buf=' .. name_of(0))
close_picker()

-- Directory path: Enter opens the in-scope match in the current tab.
local tabs_before = vim.fn.tabpagenr('$')
picker.search_path({ path = sub .. '/', force_grep = true })
check('directory path with trailing slash opens picker', wait_picker())
feed('target_token')
vim.wait(1500)
feed('<CR>')
vim.wait(1500)
check('directory search opens in-scope file', name_of(0) == sub .. '/target.txt',
  name_of(0))
check('directory search jumps to matching line', vim.fn.line('.') == 2,
  'line=' .. vim.fn.line('.'))
check('directory search stays in current tab',
  vim.fn.tabpagenr('$') == tabs_before,
  'tabs=' .. vim.fn.tabpagenr('$'))

-- <C-t> still opens a path-scoped match in a new tab.
tabs_before = vim.fn.tabpagenr('$')
picker.search_path({ path = sub, force_grep = true })
check('path picker reopens', wait_picker())
feed('other_token')
vim.wait(1500)
feed('<C-t>')
vim.wait(1500)
check('path search <C-t> opens a new tab',
  vim.fn.tabpagenr('$') == tabs_before + 1,
  'tabs=' .. vim.fn.tabpagenr('$'))
check('path search <C-t> shows in-scope file',
  name_of(0) == sub .. '/other.txt', name_of(0))

-- Single-file path search: only that file is searched.
local tabs_now = vim.fn.tabpagenr('$')
picker.search_path({ path = sub .. '/target.txt', force_grep = true })
check('single-file path opens picker', wait_picker())
feed('target_token')
vim.wait(1500)
feed('<CR>')
vim.wait(1500)
check('single-file search opens that file', name_of(0) == sub .. '/target.txt',
  name_of(0))
check('single-file search opens in current tab',
  vim.fn.tabpagenr('$') == tabs_now,
  'tabs=' .. vim.fn.tabpagenr('$'))

-- Relative paths and spaces in path/file names.
picker.search_path({ path = 'space dir', force_grep = true })
check('relative path with spaces opens picker', wait_picker())
feed('space_token')
vim.wait(1500)
feed('<CR>')
vim.wait(1500)
check('path with spaces opens matching file',
  name_of(0) == spaced .. '/a b.txt', name_of(0))

-- :NVFSearchPath accepts a quoted path with spaces.
vim.cmd('enew')
vim.cmd('NVFSearchPath "' .. spaced .. '"')
check(':NVFSearchPath opens picker', wait_picker())
feed('space_token')
vim.wait(1500)
feed('<CR>')
vim.wait(1500)
check(':NVFSearchPath searches the quoted path',
  name_of(0) == spaced .. '/a b.txt', name_of(0))

-- Filtered grep accepts an explicit path and scopes quickfix results to it.
picker.grep_with_filters({
  pattern = 'target_token',
  include = '*.txt',
  exclude = '',
  path = sub,
  force_grep = true,
})
local matches = vim.fn.getqflist()
check('filtered path grep returns one match', #matches == 1,
  'entries=' .. #matches)
if #matches == 1 then
  local entry = matches[1]
  local name = entry.filename
  if (not name or name == '') and entry.bufnr and entry.bufnr ~= 0 then
    name = vim.api.nvim_buf_get_name(entry.bufnr)
  end
  check('filtered path grep kept the in-scope file',
    vim.fn.fnamemodify(name or '', ':p') == sub .. '/target.txt', name)
end

if failures == 0 then
  print('NVF-SEARCH-PATH-OK')
else
  print('NVF-SEARCH-PATH-FAIL ' .. failures)
  vim.cmd('cquit 1')
end
vim.cmd('qa!')
