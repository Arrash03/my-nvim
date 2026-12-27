-- Include/exclude filters for text search, using the offline grep fallback.
local failures = 0
local function check(name, ok, detail)
  print(string.format('%s %s%s', ok and 'ok  ' or 'FAIL', name,
    detail and (' -- ' .. tostring(detail)) or ''))
  if not ok then failures = failures + 1 end
end

local picker = require('forge.picker')

check('mapping <leader>fG defined', vim.fn.maparg('<leader>fG', 'n') ~= '')

local cmd = picker.build_grep_command('needle', { '*.py' },
  { 'skip.py', 'vendor/' })
local joined = table.concat(cmd, ' ')
check('grep --include is built', joined:find('%-%-include=%*%.py') ~= nil,
  joined)
check('grep --exclude is built', joined:find('%-%-exclude=skip%.py') ~= nil,
  joined)
check('grep --exclude-dir is built',
  joined:find('%-%-exclude%-dir=vendor') ~= nil, joined)
check('grep pattern is protected by --', joined:find('%-%- needle %.') ~= nil,
  joined)
check('grep always prints filenames (for single-file paths)',
  joined:find('%-rnH ') ~= nil, joined)

local root = vim.fn.tempname()
vim.fn.mkdir(root .. '/vendor', 'p')
vim.fn.writefile({ 'needle keep' }, root .. '/keep.py')
vim.fn.writefile({ 'needle skip' }, root .. '/skip.py')
vim.fn.writefile({ 'needle c file' }, root .. '/keep.c')
vim.fn.writefile({ 'needle notes' }, root .. '/notes.txt')
vim.fn.writefile({ 'needle vendor' }, root .. '/vendor/hidden.py')
vim.fn.chdir(root)

picker.grep_with_filters({
  pattern = 'needle',
  include = { '*.py' },
  exclude = { 'skip.py', 'vendor/' },
  force_grep = true,
})

local matches = vim.fn.getqflist()
check('filtered grep returns one match', #matches == 1,
  'entries=' .. #matches)
if #matches == 1 then
  local entry = matches[1]
  local name = entry.filename
  if (not name or name == '') and entry.bufnr and entry.bufnr ~= 0 then
    name = vim.api.nvim_buf_get_name(entry.bufnr)
  end
  check('filtered grep kept only keep.py',
    vim.fn.fnamemodify(name or '', ':t') == 'keep.py', name)
end

picker.grep_with_filters({
  pattern = 'needle',
  include = '*.c',
  exclude = 'keep.c',
  force_grep = true,
})
check('include + exclude can yield no matches', #vim.fn.getqflist() == 0,
  'entries=' .. #vim.fn.getqflist())

-- Without ripgrep, <leader>fg must still open a Telescope picker (grep-backed),
-- with Enter opening the match in the current tab and <C-t> in a new tab.
check('<leader>fg mapped', vim.fn.maparg('<leader>fg', 'n') ~= '')
local gdir = vim.fn.tempname()
vim.fn.mkdir(gdir, 'p')
vim.fn.writefile({ 'needle target' }, gdir .. '/target.txt')
vim.fn.writefile({ 'nothing here' }, gdir .. '/other.txt')
vim.cmd('cd ' .. vim.fn.fnameescape(gdir))

local function wait_picker()
  return vim.wait(2500, function()
    for _, win in ipairs(vim.api.nvim_list_wins()) do
      if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == 'TelescopePrompt' then
        return true
      end
    end
    return false
  end, 50)
end

local tabs_before = vim.fn.tabpagenr('$')
picker.live_grep({ force_grep = true })
check('grep picker opened', wait_picker())
vim.api.nvim_feedkeys('needle', 'x', true)
vim.wait(1500)
vim.api.nvim_feedkeys(
  vim.api.nvim_replace_termcodes('<CR>', true, false, true), 'x', true)
vim.wait(1500)
check('grep picker <CR> stays in current tab',
  vim.fn.tabpagenr('$') == tabs_before, 'tabs=' .. vim.fn.tabpagenr('$'))
check('grep picker <CR> opens matching file',
  vim.fn.fnamemodify(vim.api.nvim_buf_get_name(0), ':t') == 'target.txt',
  vim.api.nvim_buf_get_name(0))
check('grep picker <CR> jumps to the matching line',
  vim.fn.line('.') == 1, 'line=' .. vim.fn.line('.'))

tabs_before = vim.fn.tabpagenr('$')
picker.live_grep({ force_grep = true })
wait_picker()
vim.api.nvim_feedkeys('needle', 'x', true)
vim.wait(1500)
vim.api.nvim_feedkeys(
  vim.api.nvim_replace_termcodes('<C-t>', true, false, true), 'x', true)
vim.wait(1500)
check('grep picker <C-t> opens a new tab',
  vim.fn.tabpagenr('$') == tabs_before + 1,
  'tabs=' .. vim.fn.tabpagenr('$'))
check('grep picker <C-t> tab shows the matching file',
  vim.fn.fnamemodify(vim.api.nvim_buf_get_name(0), ':t') == 'target.txt',
  vim.api.nvim_buf_get_name(0))

if failures == 0 then
  print('NVF-GREP-FILTERS-OK')
else
  print('NVF-GREP-FILTERS-FAIL ' .. failures)
  vim.cmd('cquit 1')
end
vim.cmd('qa!')
