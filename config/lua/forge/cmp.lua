--[[
  Completion: nvim-cmp with LSP + snippet + current-buffer sources.

  Tab/Shift-Tab contract:
    * menu visible  -> next / previous item
    * snippet active -> expand / jump forward / backward
    * otherwise     -> falls through to the default behaviour, so plain
                       Tab-indentation stays reliable.
  CR accepts the first suggestion when the menu is open (even with
  completeopt=noselect), otherwise it inserts a newline.  <C-Space> explicitly
  opens the menu, <C-e> aborts, <C-d>/<C-f> scroll the documentation.
]]

local cmp = require('cmp')
local luasnip = require('luasnip')

cmp.setup({
  snippet = {
    expand = function(args)
      luasnip.lsp_expand(args.body)
    end,
  },
  window = {
    completion = cmp.config.window.bordered({
      border = 'rounded',
      winhighlight = 'Normal:NormalFloat,FloatBorder:FloatBorder,CursorLine:PmenuSel,Search:None',
    }),
    documentation = cmp.config.window.bordered({
      border = 'rounded',
      winhighlight = 'Normal:NormalFloat,FloatBorder:FloatBorder,Search:None',
    }),
  },
  -- Make every suggestion self-describing: kind + originating source.
  formatting = {
    fields = { 'abbr', 'kind', 'menu' },
    format = function(entry, item)
      local kinds = {
        Text = 'txt', Method = 'fn', Function = 'fn', Constructor = 'fn',
        Field = 'fld', Variable = 'var', Class = 'cls', Interface = 'ifc',
        Module = 'mod', Property = 'prop', Enum = 'enum', Keyword = 'kw',
        Snippet = 'snip', File = 'file', Reference = 'ref', Constant = 'const',
      }
      item.kind = kinds[item.kind] or item.kind or ''
      item.menu = ({
        nvim_lsp = 'LSP',
        luasnip = 'Snip',
        buffer = 'Buf',
      })[entry.source.name] or entry.source.name
      return item
    end,
  },
  -- nvim-cmp's key is `completion.autocomplete` (list of trigger events).
  -- TextChanged fires on every typed character, so buffer/LSP/snippet
  -- suggestions open automatically while typing in insert mode.
  completion = {
    autocomplete = { cmp.TriggerEvent.TextChanged },
    keyword_length = 1,
  },
  mapping = cmp.mapping.preset.insert({
    ['<C-Space>'] = cmp.mapping.complete(),
    ['<Tab>'] = cmp.mapping(function(fallback)
      if cmp.visible() then
        cmp.select_next_item({ behavior = cmp.SelectBehavior.Select })
      elseif luasnip.expand_or_locally_jumpable() then
        luasnip.expand_or_jump()
      else
        fallback()
      end
    end, { 'i', 's' }),
    ['<S-Tab>'] = cmp.mapping(function(fallback)
      if cmp.visible() then
        cmp.select_prev_item({ behavior = cmp.SelectBehavior.Select })
      elseif luasnip.locally_jumpable(-1) then
        luasnip.jump(-1)
      else
        fallback()
      end
    end, { 'i', 's' }),
    ['<CR>'] = cmp.mapping(function(fallback)
      if cmp.visible() then
        -- `noselect` keeps the cursor put, but Enter should still be a useful
        -- "accept the suggestion" key.  select=true makes the first item the
        -- target when nothing has been explicitly selected yet.
        cmp.confirm({ behavior = cmp.ConfirmBehavior.Replace, select = true })
      else
        fallback()
      end
    end, { 'i', 's' }),
    ['<C-e>'] = cmp.mapping.abort(),
    ['<C-d>'] = cmp.mapping.scroll_docs(-4),
    ['<C-f>'] = cmp.mapping.scroll_docs(4),
  }),
  -- LSP first; buffer words only as a secondary, length-filtered source.
  sources = cmp.config.sources({
    { name = 'nvim_lsp' },
    { name = 'luasnip' },
  }, {
    { name = 'buffer', keyword_length = 2 },
  }),
  performance = {
    fetching_timeout = 500,
  },
})

-- LuaSnip completion source -------------------------------------------------
-- The upstream cmp_luasnip plugin is not bundled, so register a tiny native
-- source for the snippets already loaded by LuaSnip (friendly-snippets +
-- nvim-forge originals).  It completes snippet triggers; on confirm the
-- trigger text is inserted first and then expanded by LuaSnip below.
local snippet_source = {}
snippet_source.new = function()
  return setmetatable({}, { __index = snippet_source })
end

snippet_source.complete = function(_, params, callback)
  local items, seen = {}, {}
  local bufnr = params.context.bufnr or vim.api.nvim_get_current_buf()
  local ft = vim.bo[bufnr].filetype
  local ok, snippets = pcall(luasnip.get_snippets, ft)
  if ok then
    for _, snip in ipairs(snippets or {}) do
      local trigger = snip.trigger
      if trigger and trigger ~= '' and not seen[trigger] then
        seen[trigger] = true
        items[#items + 1] = {
          word = trigger,
          label = trigger,
          kind = cmp.lsp.CompletionItemKind.Snippet,
          insertText = trigger,
          filterText = trigger,
          sortText = trigger,
        }
      end
    end
  end
  callback({ items = items })
end

cmp.register_source('luasnip', snippet_source.new())

cmp.event:on('confirm_done', function(evt)
  local entry = evt.entry
  if entry and entry.source and entry.source.name == 'luasnip' then
    vim.schedule(function()
      local ok, ls = pcall(require, 'luasnip')
      if ok and ls.expandable() then
        ls.expand()
      end
    end)
  end
end)

-- Slash-search: buffer words only (unobtrusive).
cmp.setup.cmdline({ '/', '?' }, {
  mapping = cmp.mapping.preset.cmdline(),
  sources = {
    { name = 'buffer' },
  },
})

-- nvim-autopairs: confirm LSP-driven expansions together with completion.
-- Note: the `.completion.cmp` module only exposes the confirm_done handler;
-- setup() lives on the main nvim-autopairs module.
local ok_ap, autopairs = pcall(require, 'nvim-autopairs')
if ok_ap then
  pcall(function() autopairs.setup({}) end)
end
local ok, cmp_autopairs = pcall(require, 'nvim-autopairs.completion.cmp')
if ok then
  cmp.event:on('confirm_done', cmp_autopairs.on_confirm_done())
end
