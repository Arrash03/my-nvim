-- Preserve the final-newline state of files instead of adding one on write.
local failures = 0
local function check(name, ok, detail)
  print(string.format('%s %s%s', ok and 'ok  ' or 'FAIL', name,
    detail and (' -- ' .. tostring(detail)) or ''))
  if not ok then failures = failures + 1 end
end

local function read_all(path)
  local f = assert(io.open(path, 'rb'))
  local s = f:read('*a')
  f:close()
  return s
end

local function write_all(path, s)
  local f = assert(io.open(path, 'wb'))
  f:write(s)
  f:close()
end

check('nofixendofline', vim.o.fixendofline == false,
  tostring(vim.o.fixendofline))

local dir = vim.fn.tempname()
vim.fn.mkdir(dir, 'p')

-- A file without a final newline must stay that way after an edit + write.
local noeol = dir .. '/no-eol.txt'
write_all(noeol, 'abc')
vim.cmd('edit ' .. vim.fn.fnameescape(noeol))
check('missing final newline detected', vim.bo.endofline == false,
  tostring(vim.bo.endofline))
check('buffer has nofixendofline', vim.bo.fixendofline == false,
  tostring(vim.bo.fixendofline))
vim.api.nvim_buf_set_lines(0, 0, 1, false, { 'abcX' })
vim.cmd('write!')
local after = read_all(noeol)
check('edit keeps file without final newline', after == 'abcX',
  string.format('%q', after))

-- A normal file with a final newline must keep it too.
local witheol = dir .. '/with-eol.txt'
write_all(witheol, 'def\n')
vim.cmd('edit ' .. vim.fn.fnameescape(witheol))
check('existing final newline detected', vim.bo.endofline == true,
  tostring(vim.bo.endofline))
vim.api.nvim_buf_set_lines(0, 0, 1, false, { 'defX' })
vim.cmd('write!')
after = read_all(witheol)
check('edit keeps final newline on normal files', after == 'defX\n',
  string.format('%q', after))

if failures == 0 then
  print('NVF-EOL-OK')
else
  print('NVF-EOL-FAIL ' .. failures)
  vim.cmd('cquit 1')
end
vim.cmd('qa!')
