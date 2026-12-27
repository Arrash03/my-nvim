-- Behavioral test for nvim-cmp autocomplete / insert-mode suggestions.
-- Static checks cover configuration and source registration; the live checks
-- type into a real insert-mode buffer (firing TextChangedI per character, as
-- a terminal does) and verify the popup opens, accepts, and expands snippets.
local failures = 0
local function check(name, ok, detail)
  print(string.format('%s %s%s', ok and 'ok  ' or 'FAIL', name,
    detail and (' -- ' .. tostring(detail)) or ''))
  if not ok then failures = failures + 1 end
end

local function has(list, value)
  for _, v in ipairs(list or {}) do if v == value then return true end end
  return false
end

local cmp = require('cmp')
local cfg = cmp.get_config()

-- Trigger configuration (the field is `completion.autocomplete`) -----------
check('autocomplete includes TextChanged',
  has(cfg.completion.autocomplete, 'TextChanged'),
  vim.inspect(cfg.completion.autocomplete))
check('keyword completion starts at one character',
  cfg.completion.keyword_length == 1,
  tostring(cfg.completion.keyword_length))

local sources = {}
for _, src in ipairs(cfg.sources or {}) do sources[#sources + 1] = src.name end
check('LSP completion source', has(sources, 'nvim_lsp'), table.concat(sources, ','))
check('snippet completion source', has(sources, 'luasnip'))
check('buffer completion source', has(sources, 'buffer'))
check('explicit <C-Space> mapping', cfg.mapping and cfg.mapping['<C-Space>'] ~= nil)
check('Enter accept mapping', cfg.mapping and cfg.mapping['<CR>'] ~= nil)

-- Plugin after/ directories must be on runtimepath, otherwise after/plugin
-- scripts (cmp-buffer and cmp-nvim-lsp source registration) never run.
local rtp = table.concat(vim.opt.runtimepath:get(), ',')
check('cmp-buffer/after on runtimepath', rtp:find('/cmp-buffer/after', 1, true) ~= nil)
check('cmp-nvim-lsp/after on runtimepath', rtp:find('/cmp-nvim-lsp/after', 1, true) ~= nil)

local registered = {}
for _, s in pairs(cmp.get_registered_sources()) do
  registered[#registered + 1] = s.name
end
table.sort(registered)
check('buffer source registered with nvim-cmp', has(registered, 'buffer'),
  table.concat(registered, ','))
check('snippet source registered with nvim-cmp', has(registered, 'luasnip'),
  table.concat(registered, ','))

local ok_lsp_group, lsp_group = pcall(vim.api.nvim_get_autocmds,
  { group = 'cmp_nvim_lsp' })
check('cmp-nvim-lsp after/plugin setup ran',
  ok_lsp_group and type(lsp_group) == 'table' and #lsp_group > 0,
  ok_lsp_group and tostring(#lsp_group) or lsp_group)

-- Drive the buffer source directly: a partial word must produce a real
-- suggestion that cmp can insert.
local buffer_source = require('cmp_buffer')
vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'alpha_beta_gamma = 1', 'alph' })
local done, items = false, {}
buffer_source:complete({
  option = { keyword_length = 2 },
  context = { cursor_before_line = 'alph' },
  offset = 1,
}, function(response)
  items = response and response.items or {}
  done = true
end)
vim.wait(3000, function() return done end, 50)
check('buffer source completed', done)
local words = {}
for _, item in ipairs(items) do words[#words + 1] = item.word or item.label or '' end
check('partial word suggests full identifier', has(words, 'alpha_beta_gamma'),
  table.concat(words, ','))

-- Live insert-mode checks ---------------------------------------------------
local word_chars = function(word)
  local chars = {}
  for ch in string.gmatch(word, '.') do chars[#chars + 1] = ch end
  return chars
end

local function type_word(word, on_done)
  local chars = word_chars(word)
  local idx = 0
  local function next_char()
    if idx >= #chars then
      vim.defer_fn(on_done, 250)
      return
    end
    idx = idx + 1
    vim.api.nvim_feedkeys(chars[idx], 'n', false)
    vim.defer_fn(function()
      -- Headless Neovim does not emit TextChangedI for synthetic feedkeys;
      -- fire it explicitly to exercise the same automagic path as typing.
      pcall(vim.cmd, 'doautocmd TextChangedI')
      vim.defer_fn(next_char, 40)
    end, 25)
  end
  vim.defer_fn(function()
    vim.api.nvim_feedkeys('i', 'n', false)
    vim.defer_fn(next_char, 120)
  end, 120)
end

local function wait_until(timeout, pred, cb)
  local start = vim.uv.now()
  local function tick()
    if pred() then return cb(true) end
    if vim.uv.now() - start >= timeout then return cb(false) end
    vim.defer_fn(tick, 40)
  end
  tick()
end

local finished = false
local function finish()
  if finished then return end
  finished = true
  if failures == 0 then
    print('NVF-COMPLETION-OK')
  else
    print('NVF-COMPLETION-FAIL ' .. failures)
    vim.cmd('cquit 1')
  end
  vim.cmd('qa!')
end

-- Watchdog so a broken completion path cannot hang the suite.
vim.defer_fn(function()
  check('completion test finished before timeout', false, 'watchdog')
  finish()
end, 15000)

local snowflake = 'nvftestsnip_' .. tostring(vim.uv.hrtime())
local snippet_ok = pcall(function()
  local luasnip = require('luasnip')
  vim.bo.filetype = 'text'
  luasnip.add_snippets('text', {
    luasnip.snippet(snowflake, luasnip.text_node('expanded_value')),
  }, { key = 'nvf-test' })
end)

vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'hello_world', '' })
vim.api.nvim_win_set_cursor(0, { 2, 0 })
type_word('hello_w', function()
  wait_until(3000, function() return cmp.visible() end, function(visible)
    check('menu opens automatically while typing in insert mode', visible)
    local entries = cmp.core.view:get_entries()
    local suggestion_ok = false
    for _, e in ipairs(entries or {}) do
      local item = e.completion_item or {}
      if e.word == 'hello_world' or item.word == 'hello_world'
          or item.label == 'hello_world' then
        suggestion_ok = true
      end
    end
    check('typed prefix suggests buffer word', suggestion_ok,
      'entries=' .. tostring(#(entries or {})))
    local ok_confirm, err_confirm = pcall(function()
      cmp.confirm({ behavior = cmp.ConfirmBehavior.Replace, select = true })
    end)
    check('confirming suggestion succeeds', ok_confirm, err_confirm)
    wait_until(2000, function()
      return vim.api.nvim_get_current_line() == 'hello_world'
    end, function(accepted)
      check('accepting completion inserts full word', accepted,
        vim.api.nvim_get_current_line())
      -- Leave insert mode, then verify snippet trigger -> expansion end-to-end.
      vim.api.nvim_feedkeys(
        vim.api.nvim_replace_termcodes('<Esc>', true, false, true), 'n', false)
      vim.defer_fn(function()
        if not snippet_ok then
          check('LuaSnip snippet source available', false, 'register test snippet failed')
          finish()
          return
        end
        vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'hello_world', '' })
        vim.api.nvim_win_set_cursor(0, { 2, 0 })
        type_word(snowflake, function()
          wait_until(3000, function() return cmp.visible() end, function(snip_visible)
            check('snippet trigger appears in completion menu', snip_visible)
            local snip_entry = false
            for _, e in ipairs(cmp.core.view:get_entries() or {}) do
              local item = e.completion_item or {}
              if e.word == snowflake or item.word == snowflake
                  or item.label == snowflake then
                snip_entry = true
              end
            end
            check('snippet trigger listed as suggestion', snip_entry)
            local ok_sc, err_sc = pcall(function()
              cmp.confirm({ behavior = cmp.ConfirmBehavior.Replace, select = true })
            end)
            check('confirming snippet succeeds', ok_sc, err_sc)
            wait_until(2000, function()
              return vim.api.nvim_get_current_line() == 'expanded_value'
            end, function(expanded)
              check('confirmed snippet expands via LuaSnip', expanded,
                vim.api.nvim_get_current_line())
              finish()
            end)
          end)
        end)
      end, 150)
    end)
  end)
end)
