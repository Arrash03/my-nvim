--[[
  Global key mappings.  LSP-specific mappings are buffer-local and set on
  LspAttach in forge.lsp; picker mappings live in forge.picker.
  Leader is <Space> (set in init.lua before any plugin loads).
]]

local map = vim.keymap.set
local opts = { silent = true }

-- Clear search highlight ---------------------------------------------------
map('n', '<Esc>', '<cmd>nohlsearch<CR>', { desc = 'Clear search highlight' })

-- Save / quit --------------------------------------------------------------
map('n', '<leader>w', '<cmd>write<CR>', { desc = 'Save file' })
map('n', '<leader>q', '<cmd>quit<CR>', { desc = 'Quit' })
map('n', '<leader>W', '<cmd>wall<CR>', { desc = 'Save all' })
map('n', '<leader>Q', '<cmd>qall<CR>', { desc = 'Quit all' })

-- Window navigation --------------------------------------------------------
map('n', '<C-h>', '<C-w>h', { desc = 'Window left' })
map('n', '<C-j>', '<C-w>j', { desc = 'Window down' })
map('n', '<C-k>', '<C-w>k', { desc = 'Window up' })
map('n', '<C-l>', '<C-w>l', { desc = 'Window right' })

-- Buffers ------------------------------------------------------------------
map('n', '[b', '<cmd>bprevious<CR>', { desc = 'Previous buffer' })
map('n', ']b', '<cmd>bnext<CR>', { desc = 'Next buffer' })

-- Tabs ---------------------------------------------------------------------
-- `gt` / `gT` are deliberately left as Neovim defaults (next / previous tab),
-- including inside LSP buffers where type-definition moved to <leader>gt.
map('n', '<leader>t', '<cmd>tabnew<CR>', { desc = 'New tab' })
map('n', '<leader>tc', '<cmd>tabclose<CR>', { desc = 'Close tab' })
map('n', '<leader>to', '<cmd>tabonly<CR>', { desc = 'Keep only this tab' })
map('n', '<leader>tf', '<cmd>tabfirst<CR>', { desc = 'First tab' })
map('n', '<leader>tl', '<cmd>tablast<CR>', { desc = 'Last tab' })

-- Move selected lines ------------------------------------------------------
map('v', 'J', ":m '>+1<CR>gv=gv", opts)
map('v', 'K', ":m '<-2<CR>gv=gv", opts)

-- Keep cursor centered while paging ----------------------------------------
map('n', '<C-d>', '<C-d>zz', opts)
map('n', '<C-u>', '<C-u>zz', opts)
map('n', 'n', 'nzzzv', opts)
map('n', 'N', 'Nzzzv', opts)

-- Diagnostics (global fallbacks; buffer-local versions added on attach) ----
map('n', '[d', function() vim.diagnostic.jump({ count = -1, float = true }) end,
  { desc = 'Previous diagnostic' })
map('n', ']d', function() vim.diagnostic.jump({ count = 1, float = true }) end,
  { desc = 'Next diagnostic' })
map('n', '<leader>d', vim.diagnostic.open_float,
  { desc = 'Show diagnostic details' })
map('n', '<leader>dl', vim.diagnostic.setloclist,
  { desc = 'Diagnostics to location list' })

-- Quickfix -----------------------------------------------------------------
map('n', '[q', '<cmd>cprevious<CR>zz', { desc = 'Previous quickfix entry' })
map('n', ']q', '<cmd>cnext<CR>zz', { desc = 'Next quickfix entry' })

-- Git Lens (no-op when git is not installed) --------------------------------
map('n', '<leader>gc', '<cmd>NVFGitChanges<CR>',
  { desc = 'Git: changed/untracked files (quickfix)' })
map('n', '<leader>gb', '<cmd>NVFGitBlame<CR>',
  { desc = 'Git: toggle inline blame' })
map('n', '<leader>gR', '<cmd>NVFGitRefresh<CR>',
  { desc = 'Git: refresh change marks and blame' })
map('n', '[g', function() require('forge.git').jump_changed(-1) end,
  { desc = 'Previous changed line' })
map('n', ']g', function() require('forge.git').jump_changed(1) end,
  { desc = 'Next changed line' })

-- Command line: while the autocompletion popup is open, <Up>/<Down> would
-- move inside the popup.  Cancel it first so they keep browsing history.
map('c', '<Up>', function()
  return vim.fn.wildmenumode() == 1 and '<C-E><Up>' or '<Up>'
end, { expr = true, replace_keycodes = true, desc = 'Command history up' })
map('c', '<Down>', function()
  return vim.fn.wildmenumode() == 1 and '<C-E><Down>' or '<Down>'
end, { expr = true, replace_keycodes = true, desc = 'Command history down' })

-- Spelling -----------------------------------------------------------------
-- Prose filetypes turn spell checking on automatically; toggle it anywhere.
map('n', '<leader>sp', function()
  vim.wo.spell = not vim.wo.spell
  vim.w.nvf_spell_auto = false -- manual choice wins over the filetype rule
  vim.notify('Spell checking ' .. (vim.wo.spell and 'on' or 'off'))
end, { desc = 'Toggle English spell checking' })

-- Terminal -----------------------------------------------------------------
map('t', '<Esc><Esc>', [[<C-\><C-n>]], { desc = 'Terminal normal mode' })
