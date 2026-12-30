-- Replace a pattern across files under a specific directory or file.
local failures = 0
local function check(name, ok, detail)
  print(string.format('%s %s%s', ok and 'ok  ' or 'FAIL', name,
    detail and (' -- ' .. tostring(detail)) or ''))
  if not ok then failures = failures + 1 end
end

local picker = require('forge.picker')

check('mapping <leader>fR defined', vim.fn.maparg('<leader>fR', 'n') ~= '')
check(':NVFReplace command available',
  vim.fn.exists(':NVFReplace') == 2)
check('build_grep_files_command always lists filenames',
  table.concat(picker.build_grep_files_command('x', nil, nil, '.'),
    ' '):find('%-rlIH') ~= nil)

local root = vim.fn.tempname()
local sub = root .. '/sub'
local spaced = root .. '/space dir'
vim.fn.mkdir(sub .. '/nested', 'p')
vim.fn.mkdir(spaced, 'p')
vim.fn.writefile({ 'alpha one', 'alpha two', 'beta line' }, sub .. '/a.txt')
vim.fn.writefile({ 'alpha nested' }, sub .. '/nested/b.txt')
vim.fn.writefile({ 'alpha js' }, sub .. '/other.js')
vim.fn.writefile({ 'alpha outside' }, root .. '/outside.txt')
vim.fn.writefile({ 'gamma notes' }, sub .. '/notes.txt')
vim.fn.writefile({ 'gamma js' }, sub .. '/keep.js')
vim.fn.writefile({ 'gamma skip' }, sub .. '/skip.js')
vim.fn.writefile({ 'delta space' }, spaced .. '/a b.txt')
vim.fn.writefile({ 'epsilon/123 end' }, sub .. '/path.txt')
vim.fn.writefile({ 'keep REMOVE!' }, sub .. '/delete.txt')
vim.fn.chdir(root)

-- Directory path (with trailing slash): all matching files below it change,
-- files outside stay untouched, and every occurrence on a line is replaced.
local res = picker.replace_in_path({
  path = sub .. '/',
  pattern = 'alpha',
  replacement = 'BAZ',
  confirm = false,
})
check('directory replace reports matched files', res ~= nil and res.files == 3,
  res and ('files=' .. res.files) or 'nil')
check('directory replace changes all matching files',
  res ~= nil and res.changed == 3, res and ('changed=' .. res.changed) or 'nil')
check('directory replace hits every occurrence in a file',
  table.concat(vim.fn.readfile(sub .. '/a.txt'), '|')
    == 'BAZ one|BAZ two|beta line',
  table.concat(vim.fn.readfile(sub .. '/a.txt'), '|'))
check('directory replace hits nested file',
  vim.fn.readfile(sub .. '/nested/b.txt')[1] == 'BAZ nested')
check('directory replace hits other extensions',
  vim.fn.readfile(sub .. '/other.js')[1] == 'BAZ js')
check('directory replace ignores files outside path',
  vim.fn.readfile(root .. '/outside.txt')[1] == 'alpha outside')

-- Single-file path: only that file is touched.
local before_b = vim.fn.readfile(sub .. '/nested/b.txt')[1]
res = picker.replace_in_path({
  path = sub .. '/a.txt',
  pattern = 'beta',
  replacement = 'BETA',
  confirm = false,
})
check('single-file replace reports one changed file',
  res ~= nil and res.files == 1 and res.changed == 1,
  res and ('files=' .. res.files .. ' changed=' .. res.changed) or 'nil')
check('single-file replace edits that file',
  table.concat(vim.fn.readfile(sub .. '/a.txt'), '|')
    == 'BAZ one|BAZ two|BETA line')
check('single-file replace leaves sibling files unchanged',
  vim.fn.readfile(sub .. '/nested/b.txt')[1] == before_b)

-- Include/exclude globs restrict which files are candidates.
res = picker.replace_in_path({
  path = sub,
  pattern = 'gamma',
  replacement = 'GAMMA',
  include = '*.js',
  exclude = 'skip.js',
  confirm = false,
})
check('filtered replace reports one file',
  res ~= nil and res.files == 1 and res.changed == 1,
  res and ('files=' .. res.files .. ' changed=' .. res.changed) or 'nil')
check('filtered replace changed included file',
  vim.fn.readfile(sub .. '/keep.js')[1] == 'GAMMA js')
check('filtered replace left excluded file unchanged',
  vim.fn.readfile(sub .. '/skip.js')[1] == 'gamma skip')
check('filtered replace left non-included file unchanged',
  vim.fn.readfile(sub .. '/notes.txt')[1] == 'gamma notes')

-- Relative path containing spaces.
res = picker.replace_in_path({
  path = 'space dir',
  pattern = 'delta',
  replacement = 'SPACE',
  confirm = false,
})
check('replace in path with spaces works',
  res ~= nil and res.changed == 1
    and vim.fn.readfile(spaced .. '/a b.txt')[1] == 'SPACE space',
  res and ('changed=' .. res.changed) or 'nil')

-- Regex containing the default '/' delimiter and replacement containing '/'.
res = picker.replace_in_path({
  path = sub .. '/path.txt',
  pattern = 'epsilon/[0-9]\\+',
  replacement = 'zeta/9',
  confirm = false,
})
check('replace handles delimiters in regex/replacement',
  res ~= nil and res.changed == 1
    and vim.fn.readfile(sub .. '/path.txt')[1] == 'zeta/9 end',
  res and ('changed=' .. res.changed) or 'nil')

-- Empty replacement deletes matches.
res = picker.replace_in_path({
  path = sub .. '/delete.txt',
  pattern = 'REMOVE',
  replacement = '',
  confirm = false,
})
check('empty replacement deletes matches',
  res ~= nil and res.changed == 1
    and vim.fn.readfile(sub .. '/delete.txt')[1] == 'keep !',
  res and ('changed=' .. res.changed) or 'nil')

-- No matches, invalid path.
res = picker.replace_in_path({
  path = sub,
  pattern = 'never_there_xyz',
  replacement = 'x',
  confirm = false,
})
check('no matches returns zero files',
  res ~= nil and res.files == 0 and res.changed == 0,
  res and ('files=' .. res.files) or 'nil')
res = picker.replace_in_path({
  path = root .. '/missing',
  pattern = 'alpha',
  replacement = 'x',
  confirm = false,
})
check('invalid replace path returns nil', res == nil)

if failures == 0 then
  print('NVF-REPLACE-PATH-OK')
else
  print('NVF-REPLACE-PATH-FAIL ' .. failures)
  vim.cmd('cquit 1')
end
vim.cmd('qa!')
