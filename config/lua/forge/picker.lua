--[[
  File navigation: telescope.nvim (+ plenary).

  `find` ships with every normal Linux userland, so find_files works on a
  bare system.  live_grep prefers ripgrep when present; on systems without
  rg we fall back to grep(1) and populate the quickfix list, so the
  mapping never silently breaks.  `<leader>ff` opens the selected file in the
  current tab and `<leader>fF` opens it in a new tab; `<C-t>` opens a new tab
  in every picker.  `<leader>fp` / `:NVFSearchPath` scopes live grep to a
  chosen directory or file, and `<leader>fR` / `:NVFReplace` replaces a
  pattern across files under a chosen directory or file.  quickfix/location
  lists use forge.picker.open_entry_in_tab().
]]

local actions = require('telescope.actions')
local finders = require('telescope.finders')
local make_entry = require('telescope.make_entry')
local pickers_new = require('telescope.pickers')
local sorters = require('telescope.sorters')
local M = {}

require('telescope').setup({
  defaults = {
    prompt_prefix = '  ',
    selection_caret = '» ',
    entry_prefix = '  ',
    sorting_strategy = 'ascending',
    layout_config = {
      prompt_position = 'top',
      width = 0.75,
      height = 0.80,
    },
    file_ignore_patterns = { '.git/', 'node_modules/', 'target/debug/' },
    mappings = {
      i = {
        ['<Esc>'] = actions.close,
        ['<C-j>'] = actions.move_selection_next,
        ['<C-k>'] = actions.move_selection_previous,
        -- Explicitly configured so search results can always be opened in a
        -- separate tab, even if Telescope defaults change later.
        ['<C-t>'] = actions.select_tab,
      },
      n = {
        ['<C-t>'] = actions.select_tab,
      },
    },
  },
  pickers = {
    find_files = {
      hidden = false,          -- respect .gitignore semantics by default
    },
    buffers = {
      sort_mru = true,
      ignore_current_buffer = true,
    },
  },
})

local map = vim.keymap.set
local builtin = require('telescope.builtin')

-- File picker with a choice of where Enter opens the selection:
--   <leader>ff  current tab  (<CR> opens here; <C-t> opens in a new tab)
--   <leader>fF  new tab      (<CR> opens in a new tab; <C-t> also tabs)
-- <C-v> / <C-x> still open splits, and Telescope's own mappings (<C-n>,
-- <Tab>, normal-mode j/k, ...) are preserved.  Telescope layers its defaults
-- on top of attach_mappings, so install the configured + built-in mappings
-- ourselves and only then override <CR>; returning false stops Telescope from
-- re-applying the defaults over the override.
function M.find_files(opts)
  opts = vim.deepcopy(opts or {})
  local open_mode = opts.open or 'current'
  opts.open = nil
  local open_action = open_mode == 'tab'
    and actions.select_tab or actions.select_default
  local defaults = require('telescope.mappings').default_mappings
  local configured = require('telescope.config').values.mappings or {}
  builtin.find_files(vim.tbl_deep_extend('force', opts, {
    attach_mappings = function(_, picker_map)
      local seen = {}
      local function apply(mode, key, action)
        local id = mode .. '\0' ..
          vim.api.nvim_replace_termcodes(key, true, true, true)
        if not seen[id] then
          seen[id] = true
          local action_opts = type(action) == 'table' and action.opts
            and vim.deepcopy(action.opts) or nil
          picker_map(mode, key, action, action_opts)
        end
      end
      for mode, keys in pairs(configured) do
        for key, action in pairs(keys) do apply(mode, key, action) end
      end
      for mode, keys in pairs(defaults) do
        for key, action in pairs(keys) do apply(mode, key, action) end
      end
      -- Force the override even though the defaults above already mapped <CR>.
      picker_map('i', '<CR>', open_action)
      picker_map('n', '<CR>', open_action)
      return false
    end,
  }))
end

-- Backwards-compatible helper: always open Enter's choice in a new tab.
function M.find_files_in_tab(opts)
  return M.find_files(vim.tbl_extend('force', opts or {}, { open = 'tab' }))
end

map('n', '<leader>ff', function()
  M.find_files({ open = 'current' })
end, { desc = 'Find files (Enter opens in current tab; <C-t> new tab)' })
map('n', '<leader>fF', function()
  M.find_files({ open = 'tab' })
end, { desc = 'Find files (Enter opens in a new tab)' })
map('n', '<leader>fb', builtin.buffers, { desc = 'Buffers' })
map('n', '<leader>fh', builtin.help_tags, { desc = 'Help tags' })
map('n', '<leader>fo', builtin.oldfiles, { desc = 'Recent files' })
map('n', '<leader>fd', builtin.diagnostics, { desc = 'Diagnostics' })
map('n', '<leader>fs', builtin.lsp_document_symbols, { desc = 'Document symbols' })
map('n', '<leader>fr', builtin.resume, { desc = 'Resume picker' })

-- Grep: ripgrep when available, grep(1)+quickfix fallback otherwise. --------
local function split_globs(value)
  local globs = {}
  for _, item in ipairs(vim.split(value or '', ',',
      { plain = true, trimempty = true })) do
    item = vim.trim(item)
    if item ~= '' then globs[#globs + 1] = item end
  end
  return globs
end

local function normalize_globs(value)
  if type(value) == 'string' then return split_globs(value) end
  return value or {}
end

local function normalize_search_path(path)
  if type(path) ~= 'string' or vim.trim(path) == '' then return nil end
  local raw = vim.trim(path)
  -- Expand ~ only; vim.fn.expand() splits on spaces and expands wildcards,
  -- which breaks legitimate directory names containing spaces.
  if raw:sub(1, 1) == '~' then
    raw = vim.fn.expand(raw)
  end
  local abs = vim.fn.fnamemodify(raw, ':p')
  abs = vim.fs.normalize(abs)
  local is_dir = vim.fn.isdirectory(abs) == 1
  local is_file = vim.fn.filereadable(abs) == 1
  if not is_dir and not is_file then return nil end
  if is_dir and abs ~= '/' then
    abs = abs:gsub('/+$', '')
  end
  return abs, is_dir and 'dir' or 'file'
end

local function append_glob_filters(cmd, include, exclude)
  for _, glob in ipairs(normalize_globs(include)) do
    cmd[#cmd + 1] = '--include=' .. glob
  end
  for _, glob in ipairs(normalize_globs(exclude)) do
    if glob:sub(-1) == '/' then
      cmd[#cmd + 1] = '--exclude-dir=' .. glob:sub(1, -2)
    else
      cmd[#cmd + 1] = '--exclude=' .. glob
    end
  end
  return cmd
end

function M.build_grep_command(pattern, include, exclude, path)
  local cmd = {
    'grep', '-rnH', '--binary-files=without-match',
    '--exclude-dir=.git', '--exclude-dir=node_modules',
    '--exclude-dir=target',
  }
  append_glob_filters(cmd, include, exclude)
  local target = path
  if target == nil or target == '' then target = '.' end
  vim.list_extend(cmd, { '--', pattern, target })
  return cmd
end

function M.build_grep_files_command(pattern, include, exclude, path)
  local cmd = {
    'grep', '-rlIH', '--binary-files=without-match',
    '--exclude-dir=.git', '--exclude-dir=node_modules',
    '--exclude-dir=target', '--exclude-dir=__pycache__',
  }
  append_glob_filters(cmd, include, exclude)
  local target = path
  if target == nil or target == '' then target = '.' end
  vim.list_extend(cmd, { '--', pattern, target })
  return cmd
end

local function run_grep(pattern, include, exclude, path)
  local target = path
  if target == nil or target == '' then target = '.' end
  local lines = vim.fn.systemlist(
    M.build_grep_command(pattern, include, exclude, target))
  local title = 'grep: ' .. pattern
  if target ~= '.' then title = title .. ' in ' .. target end
  vim.fn.setqflist({}, ' ', { title = title, lines = lines })
  if vim.fn.getqflist({ size = 0 }).size == 0 then
    vim.notify('No matches for: ' .. pattern, vim.log.levels.INFO)
  else
    vim.cmd('copen')
  end
end

-- Resolve Telescope search_dirs into a working directory and grep targets.
-- A single directory/file target uses its own directory as the job cwd so
-- results display clean relative paths; multiple targets stay absolute.
local function resolve_search_targets(search_dirs, cwd)
  if not search_dirs or #search_dirs == 0 then
    return cwd, { '.' }, nil
  end
  local abs_paths, kinds = {}, {}
  for _, p in ipairs(search_dirs) do
    local abs, kind = normalize_search_path(p)
    if abs then
      abs_paths[#abs_paths + 1] = abs
      kinds[#kinds + 1] = kind
    end
  end
  if #abs_paths == 0 then
    return cwd, { '.' }, nil
  end
  local label = vim.fn.fnamemodify(abs_paths[1], ':~:.')
  if label == '' then label = abs_paths[1] end
  if #abs_paths > 1 then
    label = label .. ' (+' .. (#abs_paths - 1) .. ')'
  end
  if #abs_paths == 1 and kinds[1] == 'dir' then
    return abs_paths[1], { '.' }, label
  end
  if #abs_paths == 1 and kinds[1] == 'file' then
    return vim.fn.fnamemodify(abs_paths[1], ':h'),
      { vim.fn.fnamemodify(abs_paths[1], ':t') }, label
  end
  return cwd, abs_paths, label
end

-- Live grep picker using grep(1) when ripgrep is not installed.  The prompt
-- re-runs grep on every keystroke and streams results into Telescope, so the
-- interaction matches builtin.live_grep: <CR> opens the match in the current
-- tab, <C-t> opens it in a new tab (configured Telescope mappings).
-- opts.search_dirs (also understood by builtin.live_grep) restricts the
-- search to one or more files/directories.
function M.grep_picker(opts)
  opts = vim.deepcopy(opts or {})
  local search_dirs = opts.search_dirs
  opts.search_dirs = nil
  local cwd = opts.cwd or vim.uv.cwd()
  local picker_cwd, targets, target_label =
    resolve_search_targets(search_dirs, cwd)
  local base_args = {
    '-rnIH', '--color=never',
    '--exclude-dir=.git', '--exclude-dir=node_modules',
    '--exclude-dir=target', '--exclude-dir=__pycache__',
  }
  local finder = finders.new_job(function(prompt)
    if not prompt or prompt == '' then
      return nil
    end
    local argv = { 'grep' }
    vim.list_extend(argv, base_args)
    vim.list_extend(argv, { '-e', prompt })
    vim.list_extend(argv, targets)
    return argv
  end, make_entry.gen_from_vimgrep({
    __inverted = true, cwd = picker_cwd,
  }), nil, picker_cwd)

  local title = 'Live Grep (grep)'
  if target_label then title = title .. ' — ' .. target_label end
  local conf = require('telescope.config').values
  pickers_new.new(opts, {
    prompt_title = title,
    finder = finder,
    previewer = conf.grep_previewer(opts),
    sorter = sorters.highlighter_only(opts),
    attach_mappings = function(_, picker_map)
      picker_map('i', '<C-t>', actions.select_tab)
      picker_map('n', '<C-t>', actions.select_tab)
      return true
    end,
  }):find()
end

--- `<leader>fg`: ripgrep live_grep when rg is available, otherwise the grep(1)
--- Telescope picker.  Set opts.force_grep to exercise the fallback.
--- opts.search_dirs restricts the search to specific directories/files.
function M.live_grep(opts)
  opts = opts or {}
  if vim.fn.executable('rg') == 1 and not opts.force_grep then
    return builtin.live_grep(opts)
  end
  return M.grep_picker(opts)
end

--- `<leader>fp` / `:NVFSearchPath`: ask for a directory or file path, then
--- open the live grep picker scoped to that path.  With rg this uses
--- live_grep's search_dirs; without rg the grep(1) picker runs inside the
--- chosen directory (or searches the chosen file).
---@param opts? { path?: string, force_grep?: boolean }
function M.search_path(opts)
  opts = vim.deepcopy(opts or {})
  local path = opts.path
  if path == nil then
    local default = vim.fn.expand('%:p:h')
    if default == nil or default == '' then default = vim.uv.cwd() end
    path = vim.fn.input('Search in path (directory or file): ',
      default, 'file')
    if path == nil then return end
    path = vim.trim(path)
    if path == '' then return end
  end
  local abs = normalize_search_path(path)
  if not abs then
    vim.notify('nvim-forge: not a file or directory: ' .. tostring(path),
      vim.log.levels.WARN)
    return
  end
  opts.path = nil
  opts.search_dirs = { abs }
  return M.live_grep(opts)
end

local function choose_sub_delimiter(pattern, replacement)
  for _, delim in ipairs({ '/', '#', '@', '!', '%', ';', ',', ':',
      '?', '+', '=', '-', '_', '~', '^', '&' }) do
    if not pattern:find(delim, 1, true)
       and not replacement:find(delim, 1, true) then
      return delim
    end
  end
end

local function apply_replacement(file, pattern, replacement)
  local delim = choose_sub_delimiter(pattern, replacement)
  if not delim then
    return false, false, 'no safe substitute delimiter'
  end
  local bufnr = vim.fn.bufadd(file)
  vim.fn.bufload(bufnr)
  if not vim.api.nvim_buf_is_loaded(bufnr) then
    return false, false, 'cannot load buffer'
  end
  local ok, res = pcall(vim.api.nvim_buf_call, bufnr, function()
    local tick = vim.api.nvim_buf_get_changedtick(bufnr)
    vim.cmd('silent keepjumps keeppatterns %s' .. delim .. pattern .. delim
      .. replacement .. delim .. 'ge')
    if vim.api.nvim_buf_get_changedtick(bufnr) ~= tick then
      vim.cmd('silent update')
      return true
    end
    return false
  end)
  if not ok then
    return false, false, res
  end
  return true, res == true
end

--- `<leader>fR` / `:NVFReplace`: replace a pattern in files under a chosen
--- directory or file.  Matching files are found with grep (respecting
--- include/exclude globs and skipping .git/node_modules/target/__pycache__),
--- then each file's buffer is edited with Vim's :substitute and written
--- only when it changed.
---@param opts? { path?: string, pattern?: string, replacement?: string, include?: string|string[], exclude?: string|string[], confirm?: boolean }
---@return { files: number, changed: number, path: string, cancelled?: boolean, failed?: string[] }|nil
function M.replace_in_path(opts)
  opts = vim.deepcopy(opts or {})
  local path = opts.path
  if path == nil then
    local default = vim.fn.expand('%:p:h')
    if default == nil or default == '' then default = vim.uv.cwd() end
    path = vim.fn.input('Replace in path (directory or file): ',
      default, 'file')
    if path == nil then return end
    path = vim.trim(path)
    if path == '' then return end
  end
  local pattern = opts.pattern
  if pattern == nil or pattern == '' then
    pattern = vim.fn.input('Replace pattern (Vim regex): ')
    if pattern == nil or pattern == '' then return end
  end
  local replacement = opts.replacement
  if replacement == nil then
    replacement = vim.fn.input('Replace with: ')
    if replacement == nil then return end
  end
  local abs = normalize_search_path(path)
  if not abs then
    vim.notify('nvim-forge: not a file or directory: ' .. tostring(path),
      vim.log.levels.WARN)
    return
  end
  local include = normalize_globs(opts.include)
  local exclude = normalize_globs(opts.exclude)
  local cmd = M.build_grep_files_command(pattern, include, exclude, abs)
  local out = vim.fn.systemlist(cmd)
  if vim.v.shell_error > 1 then
    vim.notify('nvim-forge: grep failed: ' .. table.concat(out, '\n'),
      vim.log.levels.ERROR)
    return
  end
  local files, seen = {}, {}
  for _, line in ipairs(out) do
    if line ~= '' and not seen[line] then
      seen[line] = true
      files[#files + 1] = line
    end
  end
  if #files == 0 then
    vim.notify('No matches for: ' .. pattern, vim.log.levels.INFO)
    return { files = 0, changed = 0, path = abs }
  end
  local label = vim.fn.fnamemodify(abs, ':~:.')
  if label == '' then label = abs end
  if opts.confirm ~= false then
    local choice = vim.fn.confirm(
      string.format('Replace %s in %d file(s) under %s?',
        pattern, #files, label),
      '&Replace\n&Cancel', 2)
    if choice ~= 1 then
      vim.notify('nvim-forge: replace cancelled', vim.log.levels.INFO)
      return { files = #files, changed = 0, path = abs, cancelled = true }
    end
  end
  local changed, failures = 0, {}
  for _, file in ipairs(files) do
    local ok, did, err = apply_replacement(file, pattern, replacement)
    if not ok then
      failures[#failures + 1] = file .. ': ' .. tostring(err)
    elseif did then
      changed = changed + 1
    end
  end
  if #failures > 0 then
    vim.notify('nvim-forge: replace failed: '
      .. table.concat(failures, '; '), vim.log.levels.WARN)
  end
  vim.notify(string.format('nvim-forge: replaced in %d of %d file(s)',
    changed, #files), vim.log.levels.INFO)
  return { files = #files, changed = changed, path = abs,
    failed = failures }
end

--- Search with optional include/exclude file globs and an optional path.
---
--- With ripgrep installed this opens Telescope live_grep with rg --glob
--- arguments (and search_dirs when path is given).  On the offline target
--- (no rg) it runs grep(1) and fills the quickfix list, using
--- --include/--exclude (and --exclude-dir for a glob ending in "/").
---@param opts? { pattern?: string, include?: string|string[], exclude?: string|string[], path?: string, force_grep?: boolean }
function M.grep_with_filters(opts)
  opts = opts or {}
  local pattern = opts.pattern
  if pattern == nil or pattern == '' then
    pattern = vim.fn.input('Grep pattern: ')
    if pattern == '' then return end
  end
  local include = opts.include
  if include == nil then
    include = vim.fn.input(
      'Include globs (comma-separated; blank = all files): ')
  end
  local exclude = opts.exclude
  if exclude == nil then
    exclude = vim.fn.input(
      'Exclude globs (comma-separated; blank = none): ')
  end
  include = normalize_globs(include)
  exclude = normalize_globs(exclude)
  local path_target
  if opts.path ~= nil and opts.path ~= '' then
    local abs = normalize_search_path(opts.path)
    if not abs then
      vim.notify('nvim-forge: not a file or directory: '
        .. tostring(opts.path), vim.log.levels.WARN)
      return
    end
    path_target = abs
  end

  if vim.fn.executable('rg') == 1 and not opts.force_grep then
    local globs = {}
    for _, glob in ipairs(include) do globs[#globs + 1] = glob end
    for _, glob in ipairs(exclude) do
      globs[#globs + 1] = glob:sub(-1) == '/' and '!' .. glob .. '**'
        or '!' .. glob
    end
    local live_opts = { default_text = pattern, glob_pattern = globs }
    if path_target then live_opts.search_dirs = { path_target } end
    builtin.live_grep(live_opts)
  else
    run_grep(pattern, include, exclude, path_target or '.')
  end
end

map('n', '<leader>fg', function() M.live_grep() end,
  { desc = 'Live grep picker (rg or grep fallback)' })
map('n', '<leader>fG', function() M.grep_with_filters() end,
  { desc = 'Grep with include/exclude filters' })
map('n', '<leader>fp', function() M.search_path() end,
  { desc = 'Live grep in a specific directory or file' })
map('n', '<leader>fR', function() M.replace_in_path() end,
  { desc = 'Replace pattern in a specific directory or file' })

vim.api.nvim_create_user_command('NVFSearchPath', function(info)
  local arg = vim.trim(info.args or '')
  local q = arg:sub(1, 1)
  if (q == '"' or q == "'") and arg:sub(-1) == q then
    arg = arg:sub(2, -2)
  end
  M.search_path({ path = arg ~= '' and arg or nil })
end, {
  nargs = '?',
  complete = 'file',
  desc = 'Live grep in a specific directory or file',
})

vim.api.nvim_create_user_command('NVFReplace', function(info)
  local arg = vim.trim(info.args or '')
  local q = arg:sub(1, 1)
  if (q == '"' or q == "'") and arg:sub(-1) == q then
    arg = arg:sub(2, -2)
  end
  M.replace_in_path({ path = arg ~= '' and arg or nil })
end, {
  nargs = '?',
  complete = 'file',
  desc = 'Replace pattern in a specific directory or file',
})

-- Quickfix / location-list results (the no-rg grep fallback, git changes,
-- diagnostics, LSP references) get the same "open in another tab" key as
-- Telescope.  The list stays visible in the original tab.
local function entry_at_cursor()
  local index = vim.fn.line('.')
  -- In a location-list window getloclist(0) is populated; in a quickfix
  -- window it is empty and the global quickfix list is the right source.
  local loc_size = vim.fn.getloclist(0, { size = 0 }).size or 0
  local entries = loc_size > 0 and vim.fn.getloclist(0) or vim.fn.getqflist()
  return entries[index]
end

function M.open_entry_in_tab()
  local entry = entry_at_cursor()
  if not entry then
    vim.notify('No search result under cursor', vim.log.levels.INFO)
    return
  end

  local filename = entry.filename or ''
  local has_buffer = entry.bufnr and entry.bufnr ~= 0
    and vim.api.nvim_buf_is_valid(entry.bufnr)
    and vim.api.nvim_buf_get_name(entry.bufnr) ~= ''
  if not has_buffer and filename == '' then
    vim.notify('Search result has no file to open', vim.log.levels.INFO)
    return
  end

  vim.cmd('tabnew')
  if has_buffer then
    vim.cmd('buffer ' .. entry.bufnr)
  else
    vim.cmd('edit ' .. vim.fn.fnameescape(filename))
  end
  pcall(vim.api.nvim_win_set_cursor, 0, {
    math.max(1, entry.lnum or 1),
    math.max(0, (entry.col or 1) - 1),
  })
  vim.cmd('normal! zz')
end

local augroup = vim.api.nvim_create_augroup('nvf_picker_qf', { clear = true })
vim.api.nvim_create_autocmd('FileType', {
  group = augroup,
  pattern = 'qf',
  callback = function(args)
    vim.keymap.set('n', '<C-t>', M.open_entry_in_tab, {
      buffer = args.buf,
      silent = true,
      desc = 'Open search result in another tab',
    })
  end,
})

return M
