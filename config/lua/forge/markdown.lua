--[[
  Markdown viewer (native, offline).

  Renders the current Markdown buffer into a read-only vertical preview split:
  headings, emphasis, inline/fenced code, lists/tasks, block quotes, links,
  tables and horizontal rules are turned into styled text using extmarks.
  There is no browser, external program or extra plugin involved.

  Commands / keys:
    <leader>mp               toggle preview for the current Markdown buffer
    :NVFMarkdownPreview       toggle (also: open, close, refresh)
    q / <Esc> (in preview)   close preview
    <CR> (in preview)         jump to the matching source line

  The preview refreshes live after edits in the source buffer and preserves
  its own scroll position.  Source line mappings let <CR> jump back from a
  rendered line to the line that produced it.
]]

local M = {}

local ns = vim.api.nvim_create_namespace('nvf_markdown_preview')
M.previews = {}

local function trim(s)
  return (s:gsub('^%s+', ''):gsub('%s+$', ''))
end

local function rtrim(s)
  return (s:gsub('%s+$', ''))
end

local function style_hl(style)
  if style.code then return 'NvfMdCode' end
  if style.header then return 'NvfMdTableHeader' end
  if style.link then return 'NvfMdLink' end
  if style.url then return 'NvfMdUrl' end
  if style.strike then return 'NvfMdStrike' end
  if style.bold and style.italic then return 'NvfMdBoldItalic' end
  if style.bold then return 'NvfMdBold' end
  if style.italic then return 'NvfMdItalic' end
  return nil
end

local function new_builder()
  return { chunks = {}, len = 0, spans = {} }
end

local function b_add(b, s, hl)
  if not s or s == '' then return end
  local start = b.len
  b.chunks[#b.chunks + 1] = s
  b.len = b.len + #s
  if hl then
    b.spans[#b.spans + 1] = { start, b.len, hl }
  end
end

local function b_text(b)
  return table.concat(b.chunks)
end

local function clean_url(target)
  local url = trim(target or '')
  local angle = url:match('^<(.+)>$')
  if angle then url = angle end
  url = url:gsub('%s+["\'][^"\']*["\']%s*$', '')
  return trim(url)
end

local function find_close(rest, delim, from)
  local pos = from
  while true do
    local p = rest:find(delim, pos, true)
    if not p then return nil end
    local after = rest:sub(p + #delim, p + #delim)
    local ok = true
    if delim:sub(1, 1) == '_' and after:match('%w') then
      ok = false
    end
    if ok then return p end
    pos = p + 1
  end
end

local parse_inline_into

parse_inline_into = function(text, b, style, defs, depth)
  if not text or text == '' or depth > 8 then return end
  local i = 1
  local plain_start = 1
  local function flush(upto)
    if upto > plain_start then
      b_add(b, text:sub(plain_start, upto - 1), style_hl(style))
    end
  end

  while i <= #text do
    local rest = text:sub(i)
    local matched = false

    -- Backslash escape.
    local esc = rest:match('^\\([\\`*_{}%[%]()#+%-%.!~|>])')
    if esc then
      flush(i)
      b_add(b, esc, style_hl(style))
      i = i + 2
      plain_start = i
      matched = true
    end

    -- Inline code.
    if not matched then
      local ticks = rest:match('^`+')
      if ticks then
        local close = text:find(ticks, i + #ticks, true)
        if close then
          flush(i)
          local code = text:sub(i + #ticks, close - 1)
          if #code >= 2 and code:sub(1, 1) == ' ' and code:sub(-1) == ' ' then
            code = code:sub(2, -2)
          end
          b_add(b, code, 'NvfMdCode')
          i = close + #ticks
          plain_start = i
          matched = true
        end
      end
    end

    -- Image: ![alt](url)
    if not matched then
      local alt, target = rest:match('^!%[([^%]]*)%]%(([^%)]*)%)')
      local whole = rest:match('^!%[[^%]]*%]%([^%)]*%)')
      if alt ~= nil and whole then
        flush(i)
        local url = clean_url(target)
        if alt ~= '' then
          parse_inline_into(alt, b,
            vim.tbl_extend('force', style, { link = true }), defs, depth + 1)
        else
          b_add(b, url ~= '' and url or 'image',
            style_hl(vim.tbl_extend('force', style, { link = true })))
        end
        if alt ~= '' and url ~= '' then
          b_add(b, ' (', style_hl(style))
          b_add(b, url, 'NvfMdUrl')
          b_add(b, ')', style_hl(style))
        end
        i = i + #whole
        plain_start = i
        matched = true
      end
    end

    -- Inline link: [label](url)
    if not matched then
      local label, target = rest:match('^%[([^%]]+)%]%(([^%)]*)%)')
      local whole = rest:match('^%[[^%]]+%]%([^%)]*%)')
      if label ~= nil and whole then
        flush(i)
        local url = clean_url(target)
        parse_inline_into(label, b,
          vim.tbl_extend('force', style, { link = true }), defs, depth + 1)
        if url ~= '' then
          b_add(b, ' (', style_hl(style))
          b_add(b, url, 'NvfMdUrl')
          b_add(b, ')', style_hl(style))
        end
        i = i + #whole
        plain_start = i
        matched = true
      end
    end

    -- Reference link: [label][ref] or [label][]
    if not matched then
      local label, ref = rest:match('^%[([^%]]+)%]%[([^%]]*)%]')
      local whole = rest:match('^%[[^%]]+%]%[[^%]]*%]')
      if label ~= nil and whole then
        local key = trim(ref)
        if key == '' then key = trim(label) end
        local url = defs[key:lower()] or defs[key]
        if url then
          flush(i)
          parse_inline_into(label, b,
            vim.tbl_extend('force', style, { link = true }), defs, depth + 1)
          if url ~= '' then
            b_add(b, ' (', style_hl(style))
            b_add(b, url, 'NvfMdUrl')
            b_add(b, ')', style_hl(style))
          end
          i = i + #whole
          plain_start = i
          matched = true
        end
      end
    end

    -- Autolink: <https://...> or <user@example.com>
    if not matched then
      local whole = rest:match('^<[^>]+>')
      local url = rest:match('^<([%w+.-]+://[^>%s]+)>')
        or rest:match('^<([^%s>]+@[^%s>]+)>')
      if url and whole then
        flush(i)
        local display = url:gsub('^mailto:', '')
        b_add(b, display,
          style_hl(vim.tbl_extend('force', style, { link = true })))
        i = i + #whole
        plain_start = i
        matched = true
      end
    end

    -- Emphasis / strong / strikethrough.
    if not matched then
      local function try_wrap(delim, patch)
        if rest:sub(1, #delim) ~= delim then return false end
        if delim:sub(1, 1) == '_' then
          local prev = i > 1 and text:sub(i - 1, i - 1) or ''
          if prev:match('%w') then return false end
        end
        local first = rest:sub(#delim + 1, #delim + 1)
        if first == '' or first:match('%s') then return false end
        local close = find_close(rest, delim, #delim + 1)
        if not close then return false end
        local inner = rest:sub(#delim + 1, close - 1)
        if inner == '' or inner:match('^%s') or inner:match('%s$') then
          return false
        end
        flush(i)
        parse_inline_into(inner, b,
          vim.tbl_extend('force', style, patch), defs, depth + 1)
        i = i + close + #delim - 1
        plain_start = i
        return true
      end

      if try_wrap('***', { bold = true, italic = true })
          or try_wrap('___', { bold = true, italic = true })
          or try_wrap('**', { bold = true })
          or try_wrap('__', { bold = true })
          or try_wrap('~~', { strike = true })
          or try_wrap('*', { italic = true })
          or try_wrap('_', { italic = true }) then
        matched = true
      end
    end

    if not matched then
      i = i + 1
    end
  end
  flush(#text + 1)
end

local function parse_inline(text, defs, style)
  local b = new_builder()
  parse_inline_into(text or '', b, style or {}, defs or {}, 0)
  return b_text(b), b.spans
end

local function split_table_row(line)
  line = trim(line)
  if line:sub(1, 1) == '|' then line = line:sub(2) end
  if line:sub(-1) == '|' and line:sub(-2, -2) ~= '\\' then
    line = line:sub(1, -2)
  end
  local cells, buf = {}, {}
  local in_code = false
  local i = 1
  while i <= #line do
    local ch = line:sub(i, i)
    if ch == '\\' and line:sub(i + 1, i + 1) == '|' then
      buf[#buf + 1] = '|'
      i = i + 2
    elseif ch == '`' then
      in_code = not in_code
      buf[#buf + 1] = ch
      i = i + 1
    elseif ch == '|' and not in_code then
      cells[#cells + 1] = trim(table.concat(buf))
      buf = {}
      i = i + 1
    else
      buf[#buf + 1] = ch
      i = i + 1
    end
  end
  cells[#cells + 1] = trim(table.concat(buf))
  return cells
end

local function parse_delimiter_row(line)
  if not line or not line:find('|', 1, true) then return nil end
  local cells = split_table_row(line)
  if #cells == 0 then return nil end
  local aligns = {}
  for _, cell in ipairs(cells) do
    local c = trim(cell)
    if not c:match('^:?%-+:?$') then return nil end
    local left = c:sub(1, 1) == ':'
    local right = c:sub(-1) == ':'
    aligns[#aligns + 1] = left and right and 'center'
      or (right and 'right' or 'left')
  end
  return aligns
end

local function is_thematic_break(line)
  local s = line:gsub('%s+', '')
  if #s < 3 then return false end
  local ch = s:sub(1, 1)
  if ch ~= '-' and ch ~= '*' and ch ~= '_' then return false end
  for j = 1, #s do
    if s:sub(j, j) ~= ch then return false end
  end
  return true
end

local function match_fence(line)
  local marker, info = line:match('^%s*(`+)%s*(.-)%s*$')
  if marker and #marker >= 3 then
    return marker, info
  end
  marker, info = line:match('^%s*(~+)%s*(.-)%s*$')
  if marker and #marker >= 3 then
    return marker, info
  end
  return nil, nil
end

local function parse_blocks(lines, defs)
  local rendered = {
    lines = {},
    spans = {},
    line_hl = {},
    line_map = {},
  }

  local function add(text, spans, opts)
    opts = opts or {}
    local row = #rendered.lines + 1
    rendered.lines[row] = text or ''
    if spans and #spans > 0 then
      rendered.spans[row] = spans
    end
    if opts.line_hl then
      rendered.line_hl[row] = opts.line_hl
    end
    rendered.line_map[row] = opts.source or 1
    return row
  end

  local function last_is_blank()
    return #rendered.lines == 0 or rendered.lines[#rendered.lines] == ''
  end

  local function add_blank(source)
    if #rendered.lines > 0 and not last_is_blank() then
      add('', nil, { source = source })
    end
  end

  local function shift_spans(spans, offset)
    if not spans or #spans == 0 then return spans end
    local out = {}
    for _, sp in ipairs(spans) do
      out[#out + 1] = { sp[1] + offset, sp[2] + offset, sp[3] }
    end
    return out
  end

  local function add_boxed_table(start_idx, header_line, aligns, row_lines)
    local ncols = #aligns
    local header_cells = split_table_row(header_line)
    local raw_rows = { header_cells }
    for _, row_line in ipairs(row_lines) do
      raw_rows[#raw_rows + 1] = split_table_row(row_line)
    end
    for _, cells in ipairs(raw_rows) do
      if #cells > ncols then ncols = #cells end
    end
    local normalized = {}
    for row_idx, cells in ipairs(raw_rows) do
      local row = {}
      for col = 1, ncols do
        local text = cells[col] or ''
        local style = row_idx == 1 and { header = true } or {}
        local plain, spans = parse_inline(text, defs, style)
        row[col] = {
          text = plain,
          spans = spans,
          width = vim.fn.strdisplaywidth(plain),
        }
      end
      normalized[row_idx] = row
    end
    local widths = {}
    for col = 1, ncols do
      local maxw = 3
      for row_idx = 1, #normalized do
        maxw = math.max(maxw, normalized[row_idx][col].width)
      end
      widths[col] = maxw
    end
    if #aligns < ncols then
      for col = #aligns + 1, ncols do aligns[col] = 'left' end
    end

    local function border(left, mid, right)
      local parts = { left }
      for col = 1, ncols do
        parts[#parts + 1] = string.rep('─', widths[col] + 2)
        parts[#parts + 1] = col < ncols and mid or right
      end
      return table.concat(parts)
    end

    local function make_row(cells)
      local parts, spans = {}, {}
      local pos = 0
      local function emit(s)
        parts[#parts + 1] = s
        pos = pos + #s
      end
      emit('│')
      for col = 1, ncols do
        local cell = cells[col]
        local align = aligns[col] or 'left'
        local pad = math.max(0, widths[col] - cell.width)
        local left_pad, right_pad = 0, pad
        if align == 'right' then
          left_pad, right_pad = pad, 0
        elseif align == 'center' then
          left_pad = math.floor(pad / 2)
          right_pad = pad - left_pad
        end
        emit(' ' .. string.rep(' ', left_pad))
        local cell_start = pos
        for _, sp in ipairs(cell.spans) do
          spans[#spans + 1] = { cell_start + sp[1], cell_start + sp[2], sp[3] }
        end
        emit(cell.text)
        emit(string.rep(' ', right_pad) .. ' │')
      end
      return table.concat(parts), spans
    end

    add_blank(start_idx)
    add(border('┌', '┬', '┐'), nil,
      { source = start_idx, line_hl = 'NvfMdTableBorder' })
    local header_text, header_spans = make_row(normalized[1])
    add(header_text, header_spans, { source = start_idx })
    add(border('├', '┼', '┤'), nil,
      { source = start_idx + 1, line_hl = 'NvfMdTableBorder' })
    local last_source = start_idx + 1
    for row_idx = 2, #normalized do
      last_source = start_idx + row_idx
      local text, spans = make_row(normalized[row_idx])
      add(text, spans, { source = last_source })
    end
    add(border('└', '┴', '┘'), nil,
      { source = last_source, line_hl = 'NvfMdTableBorder' })
    add_blank(last_source)
  end

  -- Collect reference-link definitions and mark their lines as hidden.
  local is_def = {}
  local definitions = {}
  for idx, raw in ipairs(lines) do
    local key, target = raw:match('^%s*%[([^%]]+)%]:%s*(%S+)%s*$')
    if key then
      definitions[trim(key):lower()] = clean_url(target)
      definitions[trim(key)] = clean_url(target)
      is_def[idx] = true
    end
  end
  defs = definitions

  local i = 1
  -- Optional YAML/TOML front matter at the very top.
  if lines[1] and trim(lines[1]) == '---' then
    for j = 2, math.min(#lines, 200) do
      local t = trim(lines[j])
      if t == '---' or t == '...' then
        for k = 1, j do is_def[k] = true end
        break
      end
    end
  end

  while i <= #lines do
    local raw = lines[i]
    local line = rtrim(raw)

    if is_def[i] then
      i = i + 1

    elseif trim(line) == '' then
      add_blank(i)
      i = i + 1

    else
      local fence, info = match_fence(line)
      if fence then
        local fence_char = fence:sub(1, 1)
        local fence_len = #fence
        local lang = trim(info or ''):match('^([^%s]+)') or ''
        add_blank(i)
        if lang ~= '' then
          add('  ╭─ ' .. lang, nil,
            { source = i, line_hl = 'NvfMdCodeBorder' })
        else
          add('  ╭─', nil, { source = i, line_hl = 'NvfMdCodeBorder' })
        end
        local j = i + 1
        local closed = false
        while j <= #lines do
          local close_marker, close_info = match_fence(lines[j])
          if close_marker and close_marker:sub(1, 1) == fence_char
              and #close_marker >= fence_len
              and trim(close_info or '') == '' then
            closed = true
            break
          end
          add('  │ ' .. lines[j], nil,
            { source = j, line_hl = 'NvfMdCodeBlock' })
          j = j + 1
        end
        add('  ╰─', nil,
          { source = closed and j or i, line_hl = 'NvfMdCodeBorder' })
        i = closed and (j + 1) or j
        if i <= #lines and trim(lines[i]) ~= '' then add_blank(i) end

      elseif line:match('^%s*(#+)%s') or line:match('^%s*#+%s*$') then
        local hashes, rest = line:match('^%s*(#+)%s+(.-)%s*$')
        if not hashes then
          hashes, rest = line:match('^%s*(#+)%s*$')
        end
        local level = math.min(#hashes, 6)
        rest = (rest or ''):gsub('%s+#+%s*$', '')
        local plain, spans = parse_inline(rest, defs)
        add_blank(i)
        add(plain, spans, { source = i, line_hl = 'NvfMdH' .. level })
        if i + 1 <= #lines and trim(lines[i + 1]) ~= '' then
          add_blank(i + 1)
        end
        i = i + 1

      elseif is_thematic_break(line) then
        add_blank(i)
        add('  ' .. string.rep('─', 56), nil,
          { source = i, line_hl = 'NvfMdRule' })
        if i + 1 <= #lines and trim(lines[i + 1]) ~= '' then
          add_blank(i + 1)
        end
        i = i + 1

      elseif i < #lines and trim(line) ~= ''
          and not line:match('^%s*[-+*]%s+')
          and not line:match('^%s*%d+[.)]%s+')
          and not line:match('^%s*>') then
        local underline = trim(lines[i + 1])
        local setext = nil
        if underline:match('^=+$') then
          setext = 1
        elseif underline:match('^%-+$') then
          setext = 2
        end
        if setext then
          local plain, spans = parse_inline(trim(line), defs)
          add_blank(i)
          add(plain, spans, { source = i, line_hl = 'NvfMdH' .. setext })
          if i + 2 <= #lines and trim(lines[i + 2]) ~= '' then
            add_blank(i + 2)
          end
          i = i + 2
        else
          local handled = false
          -- Table?
          local aligns = (line:find('|', 1, true) and i + 1 <= #lines)
            and parse_delimiter_row(lines[i + 1]) or nil
          if aligns then
            local j = i + 2
            local row_lines = {}
            while j <= #lines do
              local rl = lines[j]
              if trim(rl) == '' or not rl:find('|', 1, true) then break end
              if parse_delimiter_row(rl) then break end
              row_lines[#row_lines + 1] = rl
              j = j + 1
            end
            add_boxed_table(i, line, aligns, row_lines)
            i = j
            handled = true
          end
          if not handled then
            -- Paragraph line.
            local plain, spans = parse_inline(line, defs)
            add(plain, spans, { source = i })
            i = i + 1
          end
        end

      elseif line:match('^%s*>') then
        add_blank(i)
        while i <= #lines and lines[i]:match('^%s*>') do
          local l = lines[i]
          local depth = 0
          while l:match('^%s*>') do
            l = l:gsub('^%s*>%s?', '', 1)
            depth = depth + 1
          end
          local prefix = string.rep('│ ', depth)
          local plain, spans = parse_inline(rtrim(l), defs)
          local out_spans = {}
          if #prefix > 0 then
            out_spans[#out_spans + 1] = { 0, #prefix, 'NvfMdQuoteBar' }
          end
          for _, sp in ipairs(shift_spans(spans, #prefix)) do
            out_spans[#out_spans + 1] = sp
          end
          add(prefix .. plain, out_spans,
            { source = i, line_hl = 'NvfMdQuote' })
          i = i + 1
        end
        if i <= #lines and trim(lines[i]) ~= '' then add_blank(i) end

      else
        local indent, marker, rest = line:match('^(%s*)([-+*])%s+(.-)$')
        local handled = false
        if indent then
          local check, task_rest = rest:match('^%[([ xX])%]%s+(.*)$')
          if check then
            local box = check == ' ' and '☐' or '☑'
            local prefix = indent .. box .. ' '
            local plain, spans = parse_inline(task_rest, defs)
            local out = { { #indent, #indent + #box, 'NvfMdTask' } }
            for _, sp in ipairs(shift_spans(spans, #prefix)) do
              out[#out + 1] = sp
            end
            add(prefix .. plain, out, { source = i })
          else
            local prefix = indent .. '• '
            local plain, spans = parse_inline(rest, defs)
            local out = { { #indent, #indent + #'•', 'NvfMdList' } }
            for _, sp in ipairs(shift_spans(spans, #prefix)) do
              out[#out + 1] = sp
            end
            add(prefix .. plain, out, { source = i })
          end
          handled = true
        end
        if not handled then
          local indent, number, delim, orest =
            line:match('^(%s*)(%d+)([.)])%s+(.-)$')
          if number then
            local prefix = indent .. number .. delim .. ' '
            local plain, spans = parse_inline(orest, defs)
            local prefix_no_indent = number .. delim
            local out = { {
              #indent,
              #indent + #prefix_no_indent,
              'NvfMdList',
            } }
            for _, sp in ipairs(shift_spans(spans, #prefix)) do
              out[#out + 1] = sp
            end
            add(prefix .. plain, out, { source = i })
            handled = true
          end
        end
        if not handled then
          local plain, spans = parse_inline(line, defs)
          add(plain, spans, { source = i })
        end
        i = i + 1
      end
    end
  end

  while #rendered.lines > 1 and rendered.lines[#rendered.lines] == '' do
    local row = #rendered.lines
    rendered.lines[row] = nil
    rendered.spans[row] = nil
    rendered.line_hl[row] = nil
    rendered.line_map[row] = nil
  end
  if #rendered.lines == 0 then
    add('', nil, { source = 1 })
  end
  return rendered
end

local function apply_rendered(buf, rendered, preserve)
  if not vim.api.nvim_buf_is_valid(buf) then return end
  local view = nil
  if preserve then
    local win = vim.fn.bufwinid(buf)
    if win ~= -1 then
      view = vim.api.nvim_win_call(win, vim.fn.winsaveview)
    end
  end
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, rendered.lines)
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  for row, hl in pairs(rendered.line_hl) do
    pcall(vim.api.nvim_buf_set_extmark, buf, ns, row - 1, 0, {
      line_hl_group = hl,
      priority = 100,
    })
  end
  for row, spans in pairs(rendered.spans) do
    local line_len = #(rendered.lines[row] or '')
    for _, sp in ipairs(spans) do
      local s = math.max(0, math.min(sp[1], line_len))
      local e = math.max(s, math.min(sp[2], line_len))
      if e > s then
        pcall(vim.api.nvim_buf_set_extmark, buf, ns, row - 1, s, {
          end_col = e,
          hl_group = sp[3],
          priority = 200,
        })
      end
    end
  end
  vim.bo[buf].modifiable = false
  vim.bo[buf].modified = false
  if view then
    local win = vim.fn.bufwinid(buf)
    if win ~= -1 then
      local maxrow = math.max(1, #rendered.lines)
      view.lnum = math.min(view.lnum, maxrow)
      view.topline = math.min(view.topline, maxrow)
      vim.api.nvim_win_call(win, function()
        vim.fn.winrestview(view)
      end)
    end
  end
end

local function find_source_win(srcbuf)
  local wins = vim.fn.win_findbuf(srcbuf)
  if #wins > 0 then return wins[1] end
  return -1
end

local function is_markdown_buf(buf)
  local ft = vim.bo[buf].filetype
  if ft == 'markdown' or ft == 'markdown.mdx' or ft == 'md' then
    return true
  end
  local name = vim.api.nvim_buf_get_name(buf):lower()
  return name:match('%.md$') ~= nil
    or name:match('%.markdown$') ~= nil
    or name:match('%.mdx$') ~= nil
end

local function schedule_refresh(srcbuf)
  local st = M.previews[srcbuf]
  if not st then return end
  st.gen = (st.gen or 0) + 1
  local gen = st.gen
  vim.defer_fn(function()
    local cur = M.previews[srcbuf]
    if cur == st and cur.gen == gen then
      M.refresh(srcbuf)
    end
  end, 100)
end

local function setup_preview_maps(buf, srcbuf)
  local function close()
    M.close(srcbuf)
  end
  vim.keymap.set('n', 'q', close, {
    buffer = buf, silent = true, nowait = true,
    desc = 'Close Markdown preview',
  })
  vim.keymap.set('n', '<Esc>', close, {
    buffer = buf, silent = true, nowait = true,
    desc = 'Close Markdown preview',
  })
  vim.keymap.set('n', '<CR>', function()
    local st = M.previews[srcbuf]
    if not st then return end
    local row = vim.api.nvim_win_get_cursor(0)[1]
    local srcline = st.line_map and st.line_map[row] or 1
    local srcwin = find_source_win(srcbuf)
    if srcwin == -1 then return end
    vim.api.nvim_set_current_win(srcwin)
    local count = vim.api.nvim_buf_line_count(srcbuf)
    vim.api.nvim_win_set_cursor(srcwin, {
      math.max(1, math.min(srcline, count)), 0,
    })
    vim.cmd('normal! zz')
  end, {
    buffer = buf, silent = true, nowait = true,
    desc = 'Jump to source line in Markdown preview',
  })
end

function M.refresh(srcbuf, initial)
  local st = M.previews[srcbuf]
  if not st then return end
  if not vim.api.nvim_buf_is_valid(srcbuf)
      or not st.buf or not vim.api.nvim_buf_is_valid(st.buf) then
    M.close(srcbuf)
    return
  end
  local lines = vim.api.nvim_buf_get_lines(srcbuf, 0, -1, false)
  local rendered = parse_blocks(lines, {})
  st.line_map = rendered.line_map
  apply_rendered(st.buf, rendered, not initial)
  if initial and st.win and vim.api.nvim_win_is_valid(st.win) then
    local srccur = vim.api.nvim_win_get_cursor(st.srcwin or 0) or { 1, 0 }
    local target = 1
    for row, srcline in ipairs(rendered.line_map) do
      if srcline <= srccur[1] then target = row else break end
    end
    pcall(vim.api.nvim_win_set_cursor, st.win, { target, 0 })
    pcall(vim.api.nvim_win_call, st.win, function()
      vim.cmd('normal! zz')
    end)
  end
end

function M.open(srcbuf)
  srcbuf = srcbuf or vim.api.nvim_get_current_buf()
  if vim.b[srcbuf].nvf_markdown_source then
    srcbuf = vim.b[srcbuf].nvf_markdown_source
  end
  if not is_markdown_buf(srcbuf) then
    vim.notify('nvim-forge: current buffer is not Markdown', vim.log.levels.WARN)
    return nil
  end
  local existing = M.previews[srcbuf]
  if existing and existing.win and vim.api.nvim_win_is_valid(existing.win) then
    M.refresh(srcbuf)
    vim.api.nvim_set_current_win(existing.win)
    return existing.buf
  end
  if existing then M.close(srcbuf) end

  local srcwin = find_source_win(srcbuf)
  if srcwin == -1 then
    srcwin = vim.api.nvim_get_current_win()
  end
  local pbuf = vim.api.nvim_create_buf(false, true)
  local basename = vim.fn.fnamemodify(
    vim.api.nvim_buf_get_name(srcbuf), ':t')
  if basename == '' then basename = 'untitled' end
  local name = 'Markdown Preview: ' .. basename
  local assigned = pcall(vim.api.nvim_buf_set_name, pbuf, name)
  if not assigned then
    pcall(vim.api.nvim_buf_set_name, pbuf, name .. ' (' .. srcbuf .. ')')
  end

  vim.bo[pbuf].buftype = 'nofile'
  vim.bo[pbuf].bufhidden = 'wipe'
  vim.bo[pbuf].swapfile = false
  vim.bo[pbuf].buflisted = false
  vim.bo[pbuf].modifiable = true
  vim.bo[pbuf].filetype = 'markdown_preview'
  vim.bo[pbuf].syntax = ''
  vim.b[pbuf].nvf_markdown_source = srcbuf

  local aug = vim.api.nvim_create_augroup(
    'nvf_md_preview_' .. srcbuf, { clear = true })
  local state = {
    src = srcbuf,
    srcwin = srcwin,
    buf = pbuf,
    win = nil,
    augroup = aug,
    gen = 0,
    line_map = {},
  }
  M.previews[srcbuf] = state

  vim.api.nvim_set_current_win(srcwin)
  vim.cmd('botright vsplit')
  local pwin = vim.api.nvim_get_current_win()
  state.win = pwin
  vim.api.nvim_win_set_buf(pwin, pbuf)

  vim.wo[pwin].number = false
  vim.wo[pwin].relativenumber = false
  vim.wo[pwin].signcolumn = 'no'
  vim.wo[pwin].foldcolumn = '0'
  vim.wo[pwin].foldenable = false
  vim.wo[pwin].wrap = true
  vim.wo[pwin].linebreak = true
  vim.wo[pwin].breakindent = true
  vim.wo[pwin].conceallevel = 0
  vim.wo[pwin].concealcursor = ''
  vim.wo[pwin].spell = false
  vim.wo[pwin].list = false
  vim.wo[pwin].cursorline = true
  vim.wo[pwin].scrolloff = 4

  setup_preview_maps(pbuf, srcbuf)

  vim.api.nvim_create_autocmd(
    { 'TextChanged', 'TextChangedI', 'BufWritePost' }, {
      group = aug,
      buffer = srcbuf,
      callback = function()
        schedule_refresh(srcbuf)
      end,
      desc = 'nvim-forge: refresh Markdown preview',
    })
  vim.api.nvim_create_autocmd('BufWipeout', {
    group = aug,
    buffer = srcbuf,
    callback = function()
      M.close(srcbuf)
    end,
    desc = 'nvim-forge: close Markdown preview when source closes',
  })
  vim.api.nvim_create_autocmd('BufWipeout', {
    group = aug,
    buffer = pbuf,
    callback = function()
      local st = M.previews[srcbuf]
      if st and st.buf == pbuf then
        M.previews[srcbuf] = nil
        pcall(vim.api.nvim_del_augroup_by_id, st.augroup)
      end
    end,
    desc = 'nvim-forge: clean up Markdown preview state',
  })

  M.refresh(srcbuf, true)
  if vim.api.nvim_win_is_valid(srcwin) then
    vim.api.nvim_set_current_win(srcwin)
  end
  vim.notify('Markdown preview opened ([CR] jump to source, q close)',
    vim.log.levels.INFO)
  return pbuf
end

function M.close(srcbuf)
  srcbuf = srcbuf or vim.api.nvim_get_current_buf()
  if vim.b[srcbuf] and vim.b[srcbuf].nvf_markdown_source then
    srcbuf = vim.b[srcbuf].nvf_markdown_source
  end
  local st = M.previews[srcbuf]
  if not st then return false end
  M.previews[srcbuf] = nil
  if st.augroup then
    pcall(vim.api.nvim_del_augroup_by_id, st.augroup)
  end
  local pwin = st.win
  local srcwin = find_source_win(srcbuf)
  if pwin and vim.api.nvim_win_is_valid(pwin) then
    if vim.api.nvim_get_current_win() == pwin and srcwin ~= -1 then
      vim.api.nvim_set_current_win(srcwin)
    end
    pcall(vim.api.nvim_win_close, pwin, true)
  end
  if st.buf and vim.api.nvim_buf_is_valid(st.buf) then
    pcall(vim.api.nvim_buf_delete, st.buf, { force = true })
  end
  return true
end

function M.toggle(srcbuf)
  srcbuf = srcbuf or vim.api.nvim_get_current_buf()
  if vim.b[srcbuf].nvf_markdown_source then
    srcbuf = vim.b[srcbuf].nvf_markdown_source
  end
  local st = M.previews[srcbuf]
  if st and st.win and vim.api.nvim_win_is_valid(st.win) then
    M.close(srcbuf)
    return
  end
  M.open(srcbuf)
end

function M.command(action)
  action = trim(action or '')
  if action == '' then action = 'toggle' end
  local cur = vim.api.nvim_get_current_buf()
  local srcbuf = vim.b[cur].nvf_markdown_source or cur
  if action == 'open' then
    M.open(srcbuf)
  elseif action == 'close' then
    M.close(srcbuf)
  elseif action == 'refresh' then
    M.refresh(srcbuf)
  elseif action == 'toggle' then
    M.toggle(srcbuf)
  else
    vim.notify('NVFMarkdownPreview: unknown action "' .. action .. '"',
      vim.log.levels.ERROR)
  end
end

M.render = function(lines)
  return parse_blocks(lines or {}, {})
end

vim.keymap.set('n', '<leader>mp', '<cmd>NVFMarkdownPreview<CR>',
  { silent = true, desc = 'Toggle rendered Markdown preview' })

vim.api.nvim_create_user_command('NVFMarkdownPreview', function(opts)
  M.command(opts.args)
end, {
  nargs = '?',
  complete = function()
    return { 'toggle', 'open', 'close', 'refresh' }
  end,
  desc = 'Toggle rendered Markdown preview (open|close|refresh)',
})

return M
