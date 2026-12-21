--[[
  Autocommands: filetype-specific indentation, yank highlight,
  large-file protection and per-filetype treesitter wiring.
]]

local augroup = function(name)
  return vim.api.nvim_create_augroup('nvf_' .. name, { clear = true })
end

-- Indentation policy --------------------------------------------------------
-- Default for every filetype (including files that have no detected type):
-- a real tab character, displayed 4 columns wide.  Only the explicitly listed
-- space-indented exceptions below opt into spaces.
vim.api.nvim_create_autocmd('FileType', {
  group = augroup('indent_default_tabs'),
  pattern = '*',
  callback = function(ev)
    -- softtabstop=0 makes <Tab> insert a literal tab at any column.
    vim.bo[ev.buf].expandtab = false
    vim.bo[ev.buf].shiftwidth = 4
    vim.bo[ev.buf].tabstop = 4
    vim.bo[ev.buf].softtabstop = 0
    vim.bo[ev.buf].smartindent = true
  end,
})

-- Space-indented exceptions -------------------------------------------------
vim.api.nvim_create_autocmd('FileType', {
  group = augroup('indent_spaces'),
  pattern = { 'python' },
  callback = function(ev)
    vim.bo[ev.buf].expandtab = true
    vim.bo[ev.buf].shiftwidth = 4
    vim.bo[ev.buf].tabstop = 4
    vim.bo[ev.buf].softtabstop = 4
    vim.bo[ev.buf].smartindent = true
  end,
})

vim.api.nvim_create_autocmd('FileType', {
  group = augroup('indent_lua'),
  pattern = 'lua',
  callback = function(ev)
    vim.bo[ev.buf].expandtab = true
    vim.bo[ev.buf].shiftwidth = 2
    vim.bo[ev.buf].tabstop = 2
    vim.bo[ev.buf].softtabstop = 2
  end,
})

-- C/C++/Rust/CMake are already covered by the default; keep this explicit so
-- the intent stays visible if the global policy is ever changed again.
vim.api.nvim_create_autocmd('FileType', {
  group = augroup('indent_tabs'),
  pattern = { 'c', 'cpp', 'rust', 'cmake' },
  callback = function(ev)
    vim.bo[ev.buf].expandtab = false
    vim.bo[ev.buf].shiftwidth = 4
    vim.bo[ev.buf].tabstop = 4
    vim.bo[ev.buf].softtabstop = 0
    vim.bo[ev.buf].smartindent = true
  end,
})

-- Markdown: readable defaults (prose, not code).
vim.api.nvim_create_autocmd('FileType', {
  group = augroup('markdown'),
  pattern = { 'markdown', 'markdown.mdx' },
  callback = function(ev)
    vim.bo[ev.buf].shiftwidth = 2
    vim.bo[ev.buf].tabstop = 2
    vim.bo[ev.buf].softtabstop = 2
    vim.bo[ev.buf].expandtab = true
    -- Window-local reading ergonomics.
    vim.opt_local.wrap = true
    vim.opt_local.linebreak = true
    vim.opt_local.breakindent = true
    vim.opt_local.conceallevel = 2
    vim.opt_local.concealcursor = ''
  end,
})

-- Highlight yanked text -----------------------------------------------------
vim.api.nvim_create_autocmd('TextYankPost', {
  group = augroup('yank'),
  callback = function()
    vim.highlight.on_yank({ higroup = 'IncSearch', timeout = 150 })
  end,
})

-- Restore cursor position ---------------------------------------------------
vim.api.nvim_create_autocmd('BufReadPost', {
  group = augroup('restore_cursor'),
  callback = function(ev)
    local mark = vim.api.nvim_buf_get_mark(ev.buf, '"')
    local lcount = vim.api.nvim_buf_line_count(ev.buf)
    if mark[1] > 0 and mark[1] <= lcount then
      pcall(vim.api.nvim_win_set_cursor, 0, mark)
    end
  end,
})

-- Large files: skip expensive features above 2 MiB --------------------------
vim.api.nvim_create_autocmd('BufReadPre', {
  group = augroup('largefile'),
  callback = function(ev)
    local ok, stats = pcall(vim.uv.fs_stat, vim.api.nvim_buf_get_name(ev.buf))
    if ok and stats and stats.size > 2 * 1024 * 1024 then
      vim.b[ev.buf].largefile = true
      vim.bo[ev.buf].swapfile = false
      vim.bo[ev.buf].undofile = false
      vim.bo[ev.buf].syntax = 'OFF'   -- no regex syntax; treesitter also off
      vim.notify('nvim-forge: large file mode (no syntax/LSP)', vim.log.levels.INFO)
    end
  end,
})

-- Never start LSP on large files --------------------------------------------
-- (servers are only enabled for real code filetypes; this is a hard stop)

-- Close LSP floats on press Escape (nvim 0.11+: float windows) -------------
vim.api.nvim_create_autocmd('FileType', {
  group = augroup('float_keys'),
  pattern = { 'lspinfo', 'qf', 'help', 'man' },
  callback = function(ev)
    vim.bo[ev.buf].buflisted = false
    vim.keymap.set('n', 'q', '<cmd>close<CR>', { buffer = ev.buf, silent = true })
  end,
})

-- Command-line autocompletion -----------------------------------------------
-- Show the native suggestion popup while typing a `:` command.  wildtrigger()
-- is the quiet, auto-completion-friendly variant of Tab (Neovim 0.12+).
-- Search (`/`, `?`) keeps using nvim-cmp (forge.cmp) so the two popups never
-- compete.
if vim.fn.exists('*wildtrigger') == 1 then
  vim.api.nvim_create_autocmd('CmdlineChanged', {
    group = augroup('cmdline_autocomplete'),
    pattern = ':',
    desc = 'nvim-forge: show command-line suggestions while typing',
    callback = function()
      vim.fn.wildtrigger()
    end,
  })
end

-- Diagnostics: don't open floats while typing ------------------------------
vim.diagnostic.config({
  update_in_insert = false,
  severity_sort = true,
})

-- English spell checker for prose buffers -----------------------------------
-- `spell` is a window-local option, so enable it in the window displaying the
-- buffer.  Code buffers stay spell-free by default (switching from Markdown to
-- Python in the same window turns it back off); <leader>sp toggles it manually
-- anywhere and disables this automatic handling for that window.
local spelldoc_fts = {
  markdown = true, text = true, gitcommit = true, gitrebase = true,
  rst = true, tex = true, latex = true, mail = true, norg = true,
  asciidoc = true,
}
vim.api.nvim_create_autocmd('FileType', {
  group = augroup('spell_prose'),
  pattern = '*',
  callback = function(ev)
    local win = vim.fn.bufwinid(ev.buf)
    if win == -1 then return end
    if spelldoc_fts[vim.bo[ev.buf].filetype] then
      vim.wo[win].spell = true
      vim.w[win].nvf_spell_auto = true
    elseif vim.w[win].nvf_spell_auto then
      vim.wo[win].spell = false
      vim.w[win].nvf_spell_auto = false
    end
  end,
  desc = 'nvim-forge: enable English spell checking in prose filetypes',
})
