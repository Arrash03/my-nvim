-- English spell checker: bundled word list, prose filetypes auto-enable,
-- code buffers stay off, and <leader>sp toggles it.
local failures = 0
local function check(name, ok, detail)
  print(string.format('%s %s%s', ok and 'ok  ' or 'FAIL', name,
    detail and (' -- ' .. tostring(detail)) or ''))
  if not ok then failures = failures + 1 end
end

local function set_ft(ft)
  vim.cmd('enew')
  vim.bo.filetype = ft
end

-- Configuration + offline dictionary.
check('spelllang is English', vim.o.spelllang:find('en', 1, true) ~= nil,
  vim.o.spelllang)
local spell_files = vim.api.nvim_get_runtime_file('spell/en.utf-8.spl', false)
check('bundled en.utf-8.spl on runtimepath', #spell_files > 0,
  table.concat(spell_files, ','))
local bad = vim.fn.spellbadword('teh')
check('spellbadword flags "teh"', bad[1] == 'teh', vim.inspect(bad))
local good = vim.fn.spellbadword('the')
check('spellbadword accepts "the"', good[1] == '', vim.inspect(good))

-- Prose filetypes enable spell automatically.
set_ft('markdown')
check('markdown enables spell', vim.wo.spell == true)
set_ft('text')
check('text enables spell', vim.wo.spell == true)

-- Switching to a code filetype in the same window turns auto-spell back off.
set_ft('lua')
check('lua disables auto-enabled spell', vim.wo.spell == false)

-- Git commit messages are prose too.
vim.cmd('enew')
vim.bo.filetype = 'gitcommit'
check('gitcommit enables spell', vim.wo.spell == true)

-- <leader>sp toggles spell in any buffer (here a code buffer).
check('<leader>sp mapped', vim.fn.maparg('<leader>sp', 'n') ~= '')
set_ft('lua')
local before = vim.wo.spell
vim.api.nvim_feedkeys(' sp', 'x', false)
check('<leader>sp turns spell on in a code buffer',
  vim.wo.spell == true and before == false, tostring(vim.wo.spell))
vim.api.nvim_feedkeys(' sp', 'x', false)
check('<leader>sp turns spell back off', vim.wo.spell == false,
  tostring(vim.wo.spell))

if failures == 0 then
  print('NVF-SPELL-OK')
else
  print('NVF-SPELL-FAIL ' .. failures)
  vim.cmd('cquit 1')
end
vim.cmd('qa!')
