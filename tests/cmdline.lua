-- Command-line (`:`) suggestion settings.
local failures = 0
local function check(name, ok, detail)
  print(string.format('%s %s%s', ok and 'ok  ' or 'FAIL', name,
    detail and (' -- ' .. tostring(detail)) or ''))
  if not ok then failures = failures + 1 end
end

local function has(list, value)
  for _, v in ipairs(list) do if v == value then return true end end
  return false
end

check('wildmenu enabled', vim.o.wildmenu == true, tostring(vim.o.wildmenu))
check('wildchar is <Tab>', vim.o.wildchar == 9, tostring(vim.o.wildchar))
check('wildmode shows popup without preselecting',
  vim.o.wildmode:find('noselect', 1, true) ~= nil, vim.o.wildmode)
check('wildmode remembers last used and completes fully',
  vim.o.wildmode:find('lastused', 1, true) ~= nil
    and vim.o.wildmode:find('full', 1, true) ~= nil,
  vim.o.wildmode)
check('wildoptions uses popup menu',
  vim.o.wildoptions:find('pum', 1, true) ~= nil, vim.o.wildoptions)
check('wildignorecase enabled', vim.o.wildignorecase == true,
  tostring(vim.o.wildignorecase))
check('wildignore skips noisy directories',
  vim.o.wildignore ~= '', tostring(vim.o.wildignore))

-- Suggestions must appear automatically while typing a `:` command.
if vim.fn.exists('*wildtrigger') == 1 then
  local auto = 0
  for _, ac in ipairs(vim.api.nvim_get_autocmds({ event = 'CmdlineChanged' })) do
    if ac.pattern == ':' and ac.desc
       and ac.desc:find('command-line suggestions', 1, true) then
      auto = auto + 1
    end
  end
  check('command-line suggestions auto-popup while typing', auto == 1,
    'CmdlineChanged autocmds=' .. tostring(auto))
else
  check('wildtrigger() available for auto suggestions', false, 'missing')
end

-- <Up>/<Down> must still browse history while the popup is open.
local up_map = vim.fn.maparg('<Up>', 'c', false, true)
local down_map = vim.fn.maparg('<Down>', 'c', false, true)
check('cmdline <Up> keeps history navigation',
  type(up_map) == 'table' and up_map.expr == 1, vim.inspect(up_map))
check('cmdline <Down> keeps history navigation',
  type(down_map) == 'table' and down_map.expr == 1, vim.inspect(down_map))

-- The candidate source used by the popup must include our user commands.
local cmds = vim.fn.getcompletion('NVF', 'cmdline')
check('command suggestions include :NVFCompileDB', has(cmds, 'NVFCompileDB'),
  table.concat(cmds, ','))
check('command suggestions include :NVFGitChanges', has(cmds, 'NVFGitChanges'),
  table.concat(cmds, ','))

-- File-name completion should also produce real candidates.
local probe = 'README-cmdline-probe.md'
vim.fn.writefile({ 'probe' }, probe)
local files = vim.fn.getcompletion('README-cmdline-probe', 'file')
check('file suggestions are available', #files > 0, table.concat(files, ','))
vim.fn.delete(probe)

if failures == 0 then
  print('NVF-CMDLINE-OK')
else
  print('NVF-CMDLINE-FAIL ' .. failures)
  vim.cmd('cquit 1')
end
vim.cmd('qa!')
