-- Search-result tabs: <leader>ff (Telescope find_files) and the offline
-- grep/quickfix fallback must both open the selected match in a new tab.
local failures = 0
local function check(name, ok, detail)
  print(string.format('%s %s%s', ok and 'ok  ' or 'FAIL', name,
    detail and (' -- ' .. tostring(detail)) or ''))
  if not ok then failures = failures + 1 end
end

local function name_of(buf)
  return vim.fn.fnamemodify(vim.api.nvim_buf_get_name(buf), ':p')
end

local picker = require('forge.picker')
local telescope = require('telescope.config').values

check('find_files_in_tab available', type(picker.find_files_in_tab) == 'function')
check('<leader>ff mapped', vim.fn.maparg('<leader>ff', 'n') ~= '')
check('telescope <C-t> insert mapping',
  telescope.mappings.i['<C-t>'] ~= nil)
check('telescope <C-t> normal mapping',
  telescope.mappings.n and telescope.mappings.n['<C-t>'] ~= nil)

local first = vim.fn.tempname() .. '.txt'
local second = vim.fn.tempname() .. '.txt'
vim.fn.writefile({ 'context line', 'first match' }, first)
vim.fn.writefile({ 'second match' }, second)

-- Quickfix path (used by <leader>fg without rg, <leader>gc, references...).
vim.fn.setqflist({
  { filename = first, lnum = 2, col = 3, text = 'first match' },
  { filename = second, lnum = 1, col = 1, text = 'second match' },
})
vim.cmd('copen')
check('quickfix <C-t> mapped', vim.fn.maparg('<C-t>', 'n') ~= '')
vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes('<C-t>', true, false, true),
  'x', false)
check('quickfix opened new tab', vim.fn.tabpagenr('$') == 2,
  'tabs=' .. vim.fn.tabpagenr('$'))
check('quickfix tab shows first match', name_of(0) == vim.fn.fnamemodify(first, ':p'),
  name_of(0))
local cursor = vim.api.nvim_win_get_cursor(0)
check('quickfix tab jumps to match', cursor[1] == 2 and cursor[2] == 2,
  vim.inspect(cursor))

-- Location-list path (diagnostics, :lgrep-style lists).
vim.cmd('tabclose')
vim.cmd('edit ' .. vim.fn.fnameescape(first))
vim.fn.setloclist(0, {
  { filename = second, lnum = 1, col = 1, text = 'location match' },
})
vim.cmd('lopen')
check('location list <C-t> mapped', vim.fn.maparg('<C-t>', 'n') ~= '')
vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes('<C-t>', true, false, true),
  'x', false)
check('location list opened new tab', vim.fn.tabpagenr('$') == 2,
  'tabs=' .. vim.fn.tabpagenr('$'))
check('location-list tab shows match', name_of(0) == vim.fn.fnamemodify(second, ':p'),
  name_of(0))

-- `<leader>ff` (find_files_in_tab) opens Enter's selection in a new tab.
local browse = vim.fn.tempname() .. '.txt'
vim.fn.writefile({ 'browse target' }, browse)
local browse_dir = vim.fn.fnamemodify(browse, ':h')
local browse_name = vim.fn.fnamemodify(browse, ':t')
local saved_cwd = vim.fn.getcwd()
vim.cmd('cd ' .. vim.fn.fnameescape(browse_dir))
local tabs_before = vim.fn.tabpagenr('$')
picker.find_files_in_tab()
vim.wait(1500)
check('find_files keeps Telescope <C-n>',
  vim.fn.maparg('<C-n>', 'i') ~= '')
check('find_files keeps Telescope <Tab>',
  vim.fn.maparg('<Tab>', 'i') ~= '')
check('find_files keeps normal-mode j',
  vim.fn.maparg('j', 'n') ~= '')
vim.api.nvim_feedkeys(browse_name, 'x', true)
vim.wait(1000)
vim.api.nvim_feedkeys(
  vim.api.nvim_replace_termcodes('<CR>', true, false, true), 'x', true)
vim.wait(2500)
check('find_files <CR> opened a new tab',
  vim.fn.tabpagenr('$') == tabs_before + 1,
  'tabs=' .. vim.fn.tabpagenr('$'))
check('find_files tab shows the selected file',
  name_of(0) == vim.fn.fnamemodify(browse, ':p'), name_of(0))
vim.cmd('cd ' .. vim.fn.fnameescape(saved_cwd))

if failures == 0 then
  print('NVF-SEARCH-TABS-OK')
else
  print('NVF-SEARCH-TABS-FAIL ' .. failures)
  vim.cmd('cquit 1')
end
vim.cmd('qa!')
