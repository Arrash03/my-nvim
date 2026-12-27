-- Markdown viewer: native rendered preview split, live refresh, source jump,
-- and close mappings.  Runs fully offline with no external renderer.
local failures = 0
local function check(name, ok, detail)
  print(string.format('%s %s%s', ok and 'ok  ' or 'FAIL', name,
    detail and (' -- ' .. tostring(detail)) or ''))
  if not ok then failures = failures + 1 end
end

local md = require('forge.markdown')
check('<leader>mp mapped', vim.fn.maparg('<leader>mp', 'n') ~= '')
check(':NVFMarkdownPreview available', vim.fn.exists(':NVFMarkdownPreview') == 2)
for _, grp in ipairs({
  'NvfMdH1', 'NvfMdH2', 'NvfMdBold', 'NvfMdItalic', 'NvfMdCode',
  'NvfMdLink', 'NvfMdUrl', 'NvfMdTableHeader', 'NvfMdTableBorder',
  'NvfMdQuote', 'NvfMdList', 'NvfMdTask', 'NvfMdRule',
}) do
  local hl = vim.api.nvim_get_hl(0, { name = grp, link = false })
  check('highlight group ' .. grp, next(hl) ~= nil)
end

local source = {
  '---', 'title: Hidden front matter', '---', '',
  '# Heading One', '',
  'A **bold** and *italic* and ~~gone~~ with `code` and [link](https://example.com).',
  '',
  'Ref [label][r] and ![alt](img.png).', '', '[r]: https://ref.example', '',
  '- bullet', '- [x] done', '- [ ] todo', '1. first', '',
  '> quoted **text**', '',
  '| Name | Count |', '|:-----|------:|', '| one | two |', '',
  '---', '',
  '```python', 'print("hi")', '```',
}

-- Renderer: structures, inline styling, hidden metadata and source map.
local rendered = md.render(source)
local function find_row(needle)
  for i, line in ipairs(rendered.lines) do
    if line:find(needle, 1, true) then return i end
  end
  return nil
end
local function has_hl(row, grp)
  for _, sp in ipairs(rendered.spans[row] or {}) do
    if sp[3] == grp then return true end
  end
  return false
end
local function has_line_hl(row, grp)
  return rendered.line_hl[row] == grp
end

local heading_row = find_row('Heading One')
check('heading rendered without # marker',
  heading_row ~= nil and not rendered.lines[heading_row]:find('#', 1, true),
  heading_row and rendered.lines[heading_row])
check('heading uses NvfMdH1', heading_row and has_line_hl(heading_row, 'NvfMdH1'))
check('heading maps to source line 5',
  heading_row and rendered.line_map[heading_row] == 5,
  heading_row and tostring(rendered.line_map[heading_row]))
check('front matter hidden', find_row('Hidden front matter') == nil)
check('reference definition hidden', find_row('[r]:') == nil)

local inline_row = find_row('A bold and italic')
check('inline markup stripped', inline_row ~= nil
  and not rendered.lines[inline_row]:find('**', 1, true)
  and not rendered.lines[inline_row]:find('~~', 1, true)
  and not rendered.lines[inline_row]:find('`', 1, true),
  inline_row and rendered.lines[inline_row])
if inline_row then
  check('bold span', has_hl(inline_row, 'NvfMdBold'))
  check('italic span', has_hl(inline_row, 'NvfMdItalic'))
  check('strike span', has_hl(inline_row, 'NvfMdStrike'))
  check('inline code span', has_hl(inline_row, 'NvfMdCode'))
  check('link span', has_hl(inline_row, 'NvfMdLink'))
  check('url span', has_hl(inline_row, 'NvfMdUrl'))
  check('link shows target', rendered.lines[inline_row]:find(
    '(https://example.com)', 1, true) ~= nil, rendered.lines[inline_row])
end

local ref_row = find_row('Ref label')
check('reference link resolved', ref_row ~= nil
  and rendered.lines[ref_row]:find('(https://ref.example)', 1, true) ~= nil,
  ref_row and rendered.lines[ref_row])
check('image alt and target rendered', ref_row ~= nil
  and rendered.lines[ref_row]:find('alt (img.png)', 1, true) ~= nil)

local bullet_row = find_row('bullet')
check('unordered bullet rendered', bullet_row ~= nil
  and rendered.lines[bullet_row]:find('• bullet', 1, true) ~= nil,
  bullet_row and rendered.lines[bullet_row])
check('bullet span', bullet_row and has_hl(bullet_row, 'NvfMdList'))
local done_row = find_row('done')
local todo_row = find_row('todo')
check('checked task rendered', done_row ~= nil
  and rendered.lines[done_row]:find('☑ done', 1, true) ~= nil)
check('unchecked task rendered', todo_row ~= nil
  and rendered.lines[todo_row]:find('☐ todo', 1, true) ~= nil)
check('task span', done_row and has_hl(done_row, 'NvfMdTask'))
local numbered_row = find_row('1. first')
check('numbered list rendered', numbered_row ~= nil)
check('numbered list span', numbered_row and has_hl(numbered_row, 'NvfMdList'))

local quote_row = find_row('quoted')
check('blockquote bar rendered', quote_row ~= nil
  and rendered.lines[quote_row]:find('│ quoted', 1, true) ~= nil,
  quote_row and rendered.lines[quote_row])
check('blockquote style and bar',
  quote_row and has_line_hl(quote_row, 'NvfMdQuote')
    and has_hl(quote_row, 'NvfMdQuoteBar'))
check('blockquote inline bold', quote_row and has_hl(quote_row, 'NvfMdBold'))

local top_border = find_row('┌')
check('table top border rendered', top_border ~= nil
  and rendered.lines[top_border]:find('┬', 1, true) ~= nil)
local header_row = find_row('│ Name')
check('table header rendered', header_row ~= nil
  and rendered.lines[header_row]:find('Count', 1, true) ~= nil,
  header_row and rendered.lines[header_row])
check('table header style', header_row and has_hl(header_row, 'NvfMdTableHeader'))
check('table cell row rendered', find_row('│ one') ~= nil)
local rule_row = find_row('────────')
check('thematic break rendered', rule_row ~= nil)
check('thematic break style', rule_row and has_line_hl(rule_row, 'NvfMdRule'))

local code_border = find_row('╭─ python')
local code_row = find_row('│ print("hi")')
check('fenced code rendered in box',
  code_border ~= nil and code_row ~= nil and find_row('╰─') ~= nil)
check('code block style', code_row and has_line_hl(code_row, 'NvfMdCodeBlock'))

-- Open the actual preview split through the mapping.
local md_path = vim.fn.tempname() .. '.md'
vim.fn.writefile(source, md_path)
vim.cmd('edit ' .. vim.fn.fnameescape(md_path))
check('markdown filetype detected', vim.bo.filetype == 'markdown',
  vim.bo.filetype)
local srcbuf = vim.api.nvim_get_current_buf()
local srcwin = vim.api.nvim_get_current_win()
local wins_before = #vim.api.nvim_list_wins()

vim.api.nvim_feedkeys(' mp', 'x', false)
local st = md.previews[srcbuf]
local pwin = st and st.win
local pbuf = st and st.buf
check('mapping opens preview split',
  st ~= nil and pwin ~= nil and vim.api.nvim_win_is_valid(pwin)
    and pbuf ~= nil and vim.api.nvim_buf_is_valid(pbuf))
check('preview adds exactly one window',
  #vim.api.nvim_list_wins() == wins_before + 1,
  'before=' .. wins_before .. ' after=' .. #vim.api.nvim_list_wins())
check('source window keeps focus after open',
  vim.api.nvim_get_current_win() == srcwin)
if pbuf and pwin then
  check('preview buffer is read-only scratch',
    vim.bo[pbuf].modifiable == false
      and vim.bo[pbuf].buftype == 'nofile'
      and vim.bo[pbuf].filetype == 'markdown_preview'
      and vim.bo[pbuf].swapfile == false,
    string.format('modifiable=%s buftype=%s ft=%s',
      tostring(vim.bo[pbuf].modifiable), vim.bo[pbuf].buftype,
      vim.bo[pbuf].filetype))
  check('preview buffer hidden from buffer list',
    vim.bo[pbuf].buflisted == false)
  check('preview window reading options',
    vim.wo[pwin].number == false
      and vim.wo[pwin].wrap == true
      and vim.wo[pwin].linebreak == true
      and vim.wo[pwin].conceallevel == 0
      and vim.wo[pwin].spell == false
      and vim.wo[pwin].cursorline == true)
  local plines = vim.api.nvim_buf_get_lines(pbuf, 0, -1, false)
  local ptext = table.concat(plines, '\n')
  check('preview shows rendered heading',
    ptext:find('Heading One', 1, true) ~= nil
      and ptext:find('# Heading One', 1, true) == nil)
  check('preview strips inline markup',
    ptext:find('A bold and italic and gone with code', 1, true) ~= nil)
  check('preview contains table and code box',
    ptext:find('┌', 1, true) ~= nil and ptext:find('╭─ python', 1, true) ~= nil)
  local groups = {}
  for _, mark in ipairs(vim.api.nvim_buf_get_extmarks(pbuf, -1, 0, -1,
      { details = true })) do
    local d = mark[4] or {}
    if d.hl_group then groups[d.hl_group] = true end
    if d.line_hl_group then groups[d.line_hl_group] = true end
  end
  check('preview extmark heading highlight', groups.NvfMdH1 == true,
    vim.inspect(vim.tbl_keys(groups)))
  check('preview extmark inline highlight', groups.NvfMdBold == true)

  -- Live refresh after editing the source buffer.
  local appended = { '', '## Live update', '', 'New **content**.' }
  vim.api.nvim_buf_set_lines(srcbuf, -1, -1, false, appended)
  vim.cmd('doautocmd TextChanged')
  local live_ok = vim.wait(2000, function()
    local cur = table.concat(vim.api.nvim_buf_get_lines(pbuf, 0, -1, false), '\n')
    return cur:find('Live update', 1, true) ~= nil
      and cur:find('New content.', 1, true) ~= nil
      and cur:find('**content**', 1, true) == nil
  end, 50)
  check('preview refreshes live after source edit', live_ok,
    table.concat(vim.api.nvim_buf_get_lines(pbuf, 0, -1, false), ' | '))

  -- <CR> in the preview jumps back to the matching source line.
  local new_lines = vim.api.nvim_buf_get_lines(srcbuf, 0, -1, false)
  local expected_src
  for i, line in ipairs(new_lines) do
    if line == '## Live update' then expected_src = i end
  end
  local target_row
  for i, line in ipairs(vim.api.nvim_buf_get_lines(pbuf, 0, -1, false)) do
    if line == 'Live update' then target_row = i end
  end
  if expected_src and target_row then
    vim.api.nvim_set_current_win(pwin)
    vim.api.nvim_win_set_cursor(pwin, { target_row, 0 })
    vim.api.nvim_feedkeys(
      vim.api.nvim_replace_termcodes('<CR>', true, false, true), 'x', false)
    local cur = vim.api.nvim_win_get_cursor(0)
    check('<CR> jumps from preview to source line',
      vim.api.nvim_get_current_win() == srcwin and cur[1] == expected_src,
      string.format('win=%s line=%s expected=%s',
        tostring(vim.api.nvim_get_current_win()), tostring(cur[1]),
        tostring(expected_src)))
  else
    check('<CR> jump target found', false,
      string.format('src=%s row=%s', tostring(expected_src), tostring(target_row)))
  end
end

-- Toggle closed via the same mapping.
if srcbuf and vim.api.nvim_get_current_win() == srcwin then
  vim.api.nvim_feedkeys(' mp', 'x', false)
else
  vim.api.nvim_set_current_win(srcwin)
  vim.api.nvim_feedkeys(' mp', 'x', false)
end
check('toggle mapping closes preview',
  md.previews[srcbuf] == nil and (not pwin or not vim.api.nvim_win_is_valid(pwin)))
check('window layout restored after close',
  #vim.api.nvim_list_wins() == wins_before)

-- Reopen with command, close with q from the preview window.
vim.cmd('NVFMarkdownPreview open')
st = md.previews[srcbuf]
pwin, pbuf = st and st.win, st and st.buf
check('command opens preview', st ~= nil and pwin ~= nil
  and vim.api.nvim_win_is_valid(pwin))
if pwin and vim.api.nvim_win_is_valid(pwin) then
  vim.api.nvim_set_current_win(pwin)
  vim.api.nvim_feedkeys('q', 'x', false)
  check('q closes preview and returns to source',
    md.previews[srcbuf] == nil
      and vim.api.nvim_get_current_win() == srcwin
      and not vim.api.nvim_win_is_valid(pwin))
end

vim.fn.delete(md_path)
if failures == 0 then
  print('NVF-MARKDOWN-OK')
else
  print('NVF-MARKDOWN-FAIL ' .. failures)
  vim.cmd('cquit 1')
end
vim.cmd('qa!')
