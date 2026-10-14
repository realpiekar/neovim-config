local api, fn = vim.api, vim.fn
local words = require("text")
local M = {}
local ns = api.nvim_create_namespace("markdown_preview")
local previews, watched, held = {}, {}, {}
local version = 0
local margin, narrowest, delay, slow = 3, 20, 80, 30

local buffer_options = {
  bufhidden = "wipe", undolevels = -1, modifiable = false, filetype = "markdown-preview",
}
local window_options = {
  number = false, relativenumber = false, signcolumn = "no", foldcolumn = "0", foldenable = false, foldmethod = "manual",
  statuscolumn = (" "):rep(margin), wrap = false, list = false, spell = false, colorcolumn = "", conceallevel = 0,
  cursorline = false, cursorcolumn = false,
}

local function notify(text)
  vim.notify(words.fit(text, math.max(20, vim.o.columns - 12)), vim.log.levels.WARN)
end

local function first_line(problem)
  return (tostring(problem):match("[^\n]*"):gsub("^%S*/(%S+:%d+: )", "%1"))
end

local function loaded(buf)
  return api.nvim_buf_is_valid(buf) and api.nvim_buf_is_loaded(buf)
end

local function alive(state)
  return previews[state.buf] == state and api.nvim_buf_is_valid(state.buf)
end

local function shows(win, buf)
  return api.nvim_win_is_valid(win) and api.nvim_win_get_buf(win) == buf
end

local function report(state, problem)
  if not state.failed then
    notify("Markdown preview failed: " .. first_line(problem))
  end
  state.failed = true
end

local function width_of(win)
  return math.max(narrowest, api.nvim_win_get_width(win) - margin - 1)
end

local function same_groups(old, new)
  if old == new then
    return true
  elseif not old or not new or #old ~= #new then
    return false
  end
  for index, name in ipairs(old) do
    if name ~= new[index] then
      return false
    end
  end
  return true
end

local function same_look(old, new)
  if old.bg ~= new.bg or old.bg_col ~= new.bg_col or #old.spans ~= #new.spans then
    return false
  end
  for index, span in ipairs(old.spans) do
    local other = new.spans[index]
    if span.text ~= other.text or span.url ~= other.url or not same_groups(span.hl, other.hl) then
      return false
    end
  end
  return true
end

local function texts_of(lines)
  local texts, parts = {}, {}
  for index, line in ipairs(lines) do
    assert(type(line.row) == "number", "line without a source row")
    local count = #line.spans
    for position = 1, count do
      parts[position] = line.spans[position].text
    end
    local text = count == 1 and parts[1] or table.concat(parts, "", 1, count)
    texts[index] = text:find("\n", 1, true) and text:gsub("\n", " ") or text
  end
  return texts
end

local function decorate(buf, row, line)
  local stop = 0
  for _, span in ipairs(line.spans) do
    local start = stop
    stop = start + #span.text
    if stop > start and (span.url or span.hl and #span.hl > 0) then
      api.nvim_buf_set_extmark(buf, ns, row, start, {
        end_col = stop, hl_group = span.hl and #span.hl > 0 and span.hl or nil, url = span.url, priority = 100,
      })
    end
  end
  if line.bg then
    api.nvim_buf_set_extmark(buf, ns, row, math.min(line.bg_col or 0, stop), {
      end_row = row + 1, end_col = 0, hl_group = line.bg, hl_eol = true, priority = 10, strict = false,
    })
  end
end

local function write(state, first, old_last, last, lines, texts)
  local buf = state.buf
  api.nvim_buf_clear_namespace(buf, ns, first - 1, old_last)
  vim.bo[buf].modifiable = true
  api.nvim_buf_set_lines(buf, first - 1, old_last, false, vim.list_slice(texts, first, last))
  vim.bo[buf].modifiable = false
  vim.bo[buf].modified = false
  for index = first, last do
    decorate(buf, index - 1, lines[index])
  end
end

local function write_all(state)
  write(state, 1, api.nvim_buf_line_count(state.buf), #state.texts, state.lines, state.texts)
end

local function draw(state, width)
  local started = vim.uv.hrtime()
  local lines = require("markdown.layout").render(state.source, width)
  if #lines == 0 then
    lines = { { spans = { { text = "" } }, row = 0 } }
  end
  local texts = texts_of(lines)
  state.count = api.nvim_buf_line_count(state.source)
  state.cost = (vim.uv.hrtime() - started) / 1e6
  local old, old_texts = state.lines, state.texts
  local first, old_last, last = 1, #old, #lines
  while first <= old_last and first <= last and old_texts[first] == texts[first] and same_look(old[first], lines[first]) do
    first = first + 1
  end
  while old_last >= first and last >= first and old_texts[old_last] == texts[last] and same_look(old[old_last], lines[last]) do
    old_last, last = old_last - 1, last - 1
  end
  if first <= old_last or first <= last then
    local ok, problem = pcall(write, state, first, math.max(old_last, #old == 0 and 1 or 0), last, lines, texts)
    if not ok then
      write_all(state)
      error(problem, 0)
    end
  end
  state.lines, state.texts = lines, texts
  return { first = first, old_last = old_last, last = last, old_texts = old_texts }
end

local function moved_line(change, texts, lnum)
  if lnum < change.first then
    return lnum
  elseif lnum > change.old_last then
    return lnum + change.last - change.old_last
  end
  local old = table.concat(change.old_texts, "\n", change.first, change.old_last) .. "\n"
  local new = change.first <= change.last and table.concat(texts, "\n", change.first, change.last) .. "\n" or ""
  local wanted, shift = lnum - change.first + 1, 0
  for _, hunk in ipairs(vim.text.diff(old, new, { result_type = "indices" })) do
    local start, count, new_start, new_count = unpack(hunk)
    if wanted < start + (count == 0 and 1 or 0) then
      break
    elseif wanted < start + count then
      return change.first - 1 + new_start + (new_count > 0 and math.min(wanted - start, new_count - 1) or 1)
    end
    shift = shift + new_count - count
  end
  return lnum + shift
end

local function tokens(texts, first)
  local found = {}
  for index, text in ipairs(texts) do
    for start, token in text:gmatch("()([%w\128-\255]+)") do
      found[#found + 1] = { text = token, line = first + index - 1, col = start - 1 }
    end
  end
  return found
end

local function agreement(from, at, to, other)
  local score = 0
  for _, step in ipairs({ -1, 1 }) do
    for distance = step, 4 * step, step do
      local left, right = from[at + distance], to[other + distance]
      if not left or not right or left.text ~= right.text then
        break
      end
      score = score + 1
    end
  end
  return score
end

local function counterpart(from, to, line, col, weight)
  local at, first, last
  for index, token in ipairs(from) do
    if token.line == line then
      first, last = first or index, index
      at = token.col <= col and index or at
    end
  end
  if not first then
    return
  end
  at = at or first
  local order = {}
  for index = at, last do
    order[#order + 1] = index
  end
  for index = at - 1, first, -1 do
    order[#order + 1] = index
  end
  for _, index in ipairs(order) do
    local best, best_score
    for other, token in ipairs(to) do
      local bonus = token.text == from[index].text and weight(token.line)
      if bonus then
        local score = agreement(from, index, to, other) + bonus - math.abs(other / #to - index / #from) / 4
        if not best or score > best_score then
          best, best_score = token, score
        end
      end
    end
    if best then
      local inside = index == at and math.max(0, math.min(col - from[at].col, #best.text - 1)) or 0
      return best.line, best.col + inside
    end
  end
end

local function source_rows(state, first, last)
  first = math.max(first, 0)
  return api.nvim_buf_get_lines(state.source, first, math.max(last + 1, first), false), first
end

local function texts_around(state, first, last)
  first = math.max(first, 1)
  return vim.list_slice(state.texts, first, math.min(last, #state.texts)), first
end

local function to_preview(state, spot)
  local lines, row, last = state.lines, spot.row, 1
  for index, line in ipairs(lines) do
    if line.row > row then
      break
    end
    last = index
  end
  local first = last
  while lines[last].row == row and first > 1 and lines[first - 1].row == row do
    first = first - 1
  end
  if (spot.below or 0) > 0 then
    return math.min(first + spot.below, last), 0
  end
  local from = tokens(source_rows(state, row - 2, row + 2))
  local to = tokens(texts_around(state, first - 3, last + 2))
  local lnum, col = counterpart(from, to, row, spot.col, function(index)
    return index >= first - 1 and index <= last and (lines[index].row == row and 0.5 or 0)
  end)
  if not lnum or fn.strdisplaywidth(state.texts[lnum]:sub(1, col)) >= api.nvim_win_get_width(state.win) - margin then
    col = 0
  end
  return lnum or first, col
end

local function to_source(state, lnum, col)
  local lines, rows = state.lines, api.nvim_buf_line_count(state.source)
  lnum = math.min(lnum, #lines)
  local row, last = lines[lnum].row, nil
  for index = lnum + 1, #lines do
    if lines[index].row > row then
      last = lines[index].row
      break
    end
  end
  last = math.min(last or rows - 1, row + 200)
  local from = tokens(texts_around(state, lnum - 2, lnum + 2))
  local to = tokens(source_rows(state, row - 2, last + 2))
  local target, target_col = counterpart(from, to, lnum, col, function(index)
    return index >= row and index <= last and (index == row and 0.5 or 0)
  end)
  if target then
    return { row = target, col = target_col }
  end
  local below = 0
  while lnum - below > 1 and lines[lnum - below - 1].row == row do
    below = below + 1
  end
  return { row = math.min(row, rows - 1), col = 0, below = below }
end

local function look(win)
  return api.nvim_win_call(win, function()
    return { cursor = api.nvim_win_get_cursor(win), height = fn.winline(), top = fn.line("w0"), view = fn.winsaveview() }
  end)
end

local function scroll_preview(win, lnum, col, height)
  api.nvim_win_set_cursor(win, { math.min(lnum, api.nvim_buf_line_count(api.nvim_win_get_buf(win))), col })
  api.nvim_win_call(win, function()
    fn.winrestview({ topline = math.max(1, lnum - height + 1), leftcol = 0 })
  end)
end

local function scroll_source(win, spot)
  api.nvim_win_call(win, function()
    if spot.still then
      return fn.winrestview(spot.view)
    end
    local lnum = math.min(spot.row + 1, api.nvim_buf_line_count(0))
    api.nvim_win_set_cursor(win, { lnum, spot.col })
    vim.cmd("normal! zv")
    fn.winrestview({ topline = lnum, leftcol = 0, skipcol = 0 })
    local missing = spot.height - fn.winline()
    if missing > 0 then
      vim.cmd("normal! " .. missing .. vim.keycode("<C-y>"))
    elseif missing < 0 and vim.wo.smoothscroll then
      vim.cmd("normal! " .. -missing .. vim.keycode("<C-e>"))
    end
  end)
end

local function place(state, spot)
  local lnum, col = to_preview(state, spot)
  scroll_preview(state.win, lnum, col, spot.height)
  if spot.view then
    local now = look(state.win)
    spot.version = state.version
    state.origin, state.placed = spot, { now.cursor[1], now.cursor[2], spot.still ~= false and now.top }
  end
end

local function unmoved(state, now)
  return state.origin ~= nil and now.cursor[1] == state.placed[1] and now.cursor[2] == state.placed[2]
end

local function spot_of(state, win)
  local now, origin = look(win), state.origin
  if unmoved(state, now) and origin.version == watched[state.source] then
    return vim.tbl_extend("force", origin, { height = now.height, still = now.top == state.placed[3] })
  end
  local spot = to_source(state, now.cursor[1], now.cursor[2])
  spot.height, spot.mark = now.height, origin and origin.mark
  return spot
end

local function switch(win, buf)
  local ok, problem = pcall(api.nvim_win_call, win, function()
    vim.cmd.buffer({ buf, bang = true, mods = { keepalt = true, keepjumps = true } })
  end)
  if shows(win, buf) and not ok then
    notify(first_line(problem))
  end
  return shows(win, buf), problem
end

local function hold(source)
  local hidden = vim.bo[source].bufhidden
  if hidden ~= "" and hidden ~= "hide" then
    held[source] = hidden
    vim.bo[source].bufhidden = "hide"
  end
end

local function has_preview(source)
  return vim.iter(pairs(previews)):any(function(_, state)
    return state.source == source
  end)
end

local function release(source)
  if not held[source] then
    return
  end
  vim.schedule(function()
    if not held[source] or has_preview(source) then
      return
    end
    local hidden = held[source]
    held[source] = nil
    if api.nvim_buf_is_valid(source) then
      vim.bo[source].bufhidden = hidden
      if #fn.win_findbuf(source) == 0 then
        pcall(api.nvim_buf_delete, source, { unload = hidden == "unload" })
      end
    end
  end)
end

local function forget(state)
  if previews[state.buf] ~= state then
    return
  end
  previews[state.buf] = nil
  state.timer:stop()
  state.timer:close()
  if fn.bufnr("#") == state.buf and api.nvim_buf_is_valid(state.source) then
    fn.setreg("#", state.source)
  end
  release(state.source)
  api.nvim_del_augroup_by_id(state.group)
end

local function successor(win, state)
  local function usable(buf)
    return buf > 0 and buf ~= state.source and loaded(buf) and vim.bo[buf].buflisted
  end
  local alternate = api.nvim_win_call(win, function()
    return fn.bufnr("#")
  end)
  if usable(alternate) then
    return alternate
  end
  local recent
  for _, info in ipairs(fn.getbufinfo({ buflisted = 1 })) do
    if usable(info.bufnr) and (not recent or info.lastused > recent.lastused) then
      recent = info
    end
  end
  return recent and recent.bufnr or api.nvim_create_buf(true, false)
end

local function drop(state)
  if not alive(state) then
    return
  end
  for _, win in ipairs(fn.win_findbuf(state.buf)) do
    switch(win, successor(win, state))
  end
  if api.nvim_buf_is_valid(state.buf) then
    api.nvim_buf_delete(state.buf, { force = true })
  end
end

local open, map_keys

local function settle(state)
  local wins = vim.tbl_filter(function(win)
    return win == state.win or api.nvim_win_get_config(win).relative == ""
  end, fn.win_findbuf(state.buf))
  if #wins > 0 and not vim.list_contains(wins, state.win) then
    state.win = wins[1]
  end
  for _, win in ipairs(wins) do
    if win ~= state.win and not state.failed then
      local copy, problem = open(win, state.source, spot_of(state, win))
      if not copy then
        report(state, problem)
      end
    end
  end
end

local function redraw(state, width)
  local win, resized, count = state.win, width ~= state.width, state.count
  local before, spot = look(win), resized and spot_of(state, win)
  state.width, state.version = width, watched[state.source]
  local ok, change = pcall(draw, state, width)
  if not ok then
    return report(state, change)
  end
  state.failed = nil
  if resized then
    return place(state, spot)
  elseif change.first > change.old_last and change.first > change.last then
    if state.origin and state.count == count then
      state.origin.version = state.version
    end
    return
  end
  local lnum = moved_line(change, state.texts, before.cursor[1])
  local now = look(win)
  local height = before.top == 1 and lnum <= api.nvim_win_get_height(win) and lnum or before.height
  if now.cursor[1] ~= lnum or now.cursor[2] ~= before.cursor[2] or now.height ~= height then
    scroll_preview(win, lnum, before.cursor[2], height)
  end
end

local function refresh(state)
  if not alive(state) or not loaded(state.source) or not shows(state.win, state.buf) then
    return
  end
  local width = width_of(state.win)
  if width ~= state.width or watched[state.source] ~= state.version then
    local ok, problem = pcall(redraw, state, width)
    if not ok then
      report(state, problem)
    end
  end
end

local sync = vim.schedule_wrap(function(state)
  if not alive(state) then
    return
  end
  local ok, problem = pcall(settle, state)
  if not ok then
    report(state, problem)
  end
  refresh(state)
end)

local function sync_later(state)
  state.timer:start(delay, 0, function()
    sync(state)
  end)
end

local function check_disk(state)
  if loaded(state.source) and vim.bo[state.source].buftype == "" then
    pcall(vim.cmd.checktime, state.source)
  end
end

local function watch(source)
  if watched[source] then
    return
  end
  local function changed()
    version = version + 1
    watched[source] = version
    for _, state in pairs(previews) do
      if state.source == source then
        sync_later(state)
      end
    end
  end
  local attached = api.nvim_buf_attach(source, false, {
    on_lines = function()
      if not has_preview(source) then
        watched[source] = nil
        return true
      end
      changed()
    end,
    on_reload = changed,
    on_detach = function()
      watched[source] = nil
      vim.schedule(function()
        for _, state in ipairs(vim.tbl_values(previews)) do
          if state.source == source and loaded(source) then
            watch(source)
            sync_later(state)
          elseif state.source == source then
            drop(state)
          end
        end
      end)
    end,
  })
  version = version + 1
  watched[source] = attached and version or nil
end

local function on_resize(state)
  if not shows(state.win, state.buf) or #fn.win_findbuf(state.buf) > 1 then
    sync(state)
  elseif width_of(state.win) ~= state.width then
    if state.cost > slow then
      sync_later(state)
    else
      refresh(state)
    end
  end
end

local function subscribe(state)
  state.group = api.nvim_create_augroup("markdown_preview_" .. state.buf, {})
  state.timer = vim.uv.new_timer()
  local function on(events, buf, callback)
    api.nvim_create_autocmd(events, { group = state.group, buffer = buf, callback = callback })
  end
  on("WinResized", nil, function()
    on_resize(state)
  end)
  on("WinNew", nil, function()
    sync(state)
  end)
  on("FocusGained", nil, function()
    check_disk(state)
  end)
  on("BufWinEnter", state.buf, function()
    sync(state)
  end)
  on("BufReadCmd", state.buf, function()
    write_all(state)
  end)
  on("BufWipeout", state.buf, function()
    forget(state)
  end)
end

local function open_url(url)
  local ok, _, problem = pcall(vim.ui.open, url)
  if not ok or problem then
    notify("Cannot open " .. url)
  end
end

local function jump(win, state, anchor)
  local wanted = fn.tolower(vim.uri_decode(anchor))
  local lnum = wanted == "" and 1 or nil
  for index, line in ipairs(state.lines) do
    if lnum then
      break
    elseif line.anchor and fn.tolower(line.anchor) == wanted then
      lnum = index
    end
  end
  if not lnum then
    return notify("No heading: #" .. vim.uri_decode(anchor))
  end
  api.nvim_win_call(win, function()
    vim.cmd("normal! m'")
    api.nvim_win_set_cursor(win, { lnum, 0 })
    vim.cmd("normal! zt")
  end)
end

local function find_file(source, path)
  local name = api.nvim_buf_get_name(source)
  local base = name ~= "" and vim.fs.dirname(name) or fn.getcwd()
  local places = { vim.startswith(path, "/") and path or vim.fs.joinpath(base, path) }
  if vim.startswith(path, "/") then
    places[2] = vim.fs.root(base, ".git")
    places[2] = places[2] and places[2] .. path
  end
  for _, place_name in ipairs(places) do
    for _, ending in ipairs({ "", ".md" }) do
      local file = vim.fs.normalize(place_name .. ending, { expand_env = false })
      if vim.uv.fs_stat(file) then
        return file
      end
    end
  end
end

local function is_binary(file)
  local handle = io.open(file, "rb")
  local head = handle and handle:read(1024)
  if handle then
    handle:close()
  end
  return head ~= nil and head:find("\0", 1, true) ~= nil
end

local function close(win, state)
  if not loaded(state.source) then
    return drop(state)
  end
  check_disk(state)
  refresh(state)
  local known, spot = pcall(spot_of, state, win)
  if not known then
    spot = { row = 0, col = 0, height = 1 }
  end
  local shown, problem = switch(win, state.source)
  if not shown then
    return notify("Cannot close Markdown preview: " .. first_line(problem))
  end
  scroll_source(win, spot)
  if spot.mark then
    api.nvim_win_call(win, function()
      fn.setpos("''", spot.mark)
    end)
  end
  return true
end

open = function(win, source, spot)
  watch(source)
  local state = { source = source, win = win, lines = {}, texts = {}, width = width_of(win), version = watched[source] }
  state.buf = api.nvim_create_buf(false, true)
  local ok, problem = pcall(draw, state, state.width)
  if not ok then
    api.nvim_buf_delete(state.buf, { force = true })
    return nil, problem
  end
  local name = api.nvim_buf_get_name(source)
  words.name_buffer(state.buf, (name == "" and "Untitled" or fn.fnamemodify(name, ":~:.")) .. " preview")
  vim.b[state.buf].snacks_main = true
  vim.b[state.buf].markdown_source = source
  for option, value in pairs(buffer_options) do
    vim.bo[state.buf][option] = value
  end
  map_keys(state)
  previews[state.buf] = state
  subscribe(state)
  hold(source)
  local shown
  shown, problem = switch(win, state.buf)
  if not shown then
    forget(state)
    api.nvim_buf_delete(state.buf, { force = true })
    return nil, problem
  end
  for option, value in pairs(window_options) do
    vim.wo[win][0][option] = value
  end
  vim.wo[win][0].fillchars = (vim.go.fillchars ~= "" and vim.go.fillchars .. "," or "") .. "eob: "
  ok, problem = pcall(place, state, spot)
  if not ok then
    report(state, problem)
  end
  return state
end

local function follow_file(win, state, path, anchor)
  local file = find_file(state.source, vim.uri_decode(path))
  if not file then
    return notify("No file: " .. vim.uri_decode(path))
  elseif anchor ~= "" and vim.uv.fs_realpath(file) == vim.uv.fs_realpath(api.nvim_buf_get_name(state.source)) then
    return jump(win, state, anchor)
  elseif is_binary(file) then
    return open_url(file)
  end
  if not close(win, state) then
    return
  end
  local ok, problem = pcall(vim.cmd.edit, fn.fnameescape(file))
  if not ok then
    return notify("Cannot open " .. file .. ": " .. first_line(problem))
  end
  if anchor ~= "" and vim.bo.filetype == "markdown" then
    M.toggle()
    local opened = previews[api.nvim_get_current_buf()]
    if opened then
      jump(api.nvim_get_current_win(), opened, anchor)
    end
  end
end

local function follow(win, lnum, col)
  local state = previews[api.nvim_win_get_buf(win)]
  local line, stop, url = state.lines[lnum], 0, nil
  for _, span in ipairs(line and line.spans or {}) do
    stop = stop + #span.text
    if col < stop then
      url = span.url
      break
    end
  end
  if not url or url == "" then
    return
  elseif vim.startswith(url, "#") then
    return jump(win, state, url:sub(2))
  elseif url:find("^[fF][iI][lL][eE]:") then
    url = url:gsub("^%a+:/?/?", "", 1)
  elseif url:find("^%a[%w+.-]+:") then
    return open_url(url)
  end
  local path, anchor = url:match("^([^#]*)#?(.*)$")
  follow_file(win, state, path:gsub("%?.*$", "", 1), anchor)
end

local function follow_cursor()
  local cursor = api.nvim_win_get_cursor(0)
  follow(api.nvim_get_current_win(), cursor[1], cursor[2])
end

local function follow_mouse()
  local pos = fn.getmousepos()
  local on_preview = pos.winid ~= 0 and previews[api.nvim_win_get_buf(pos.winid)]
  if not on_preview then
    local mapping = vim.iter(api.nvim_get_keymap("n")):find(function(map)
      return map.lhs == "<C-LeftMouse>"
    end)
    if mapping and mapping.callback then
      return mapping.callback()
    end
    return api.nvim_feedkeys(vim.keycode("<C-LeftMouse>"), "n", false)
  elseif pos.line == 0 or pos.wincol <= margin then
    return
  end
  api.nvim_set_current_win(pos.winid)
  api.nvim_win_set_cursor(pos.winid, { pos.line, math.max(0, pos.column - 1) })
  follow(pos.winid, pos.line, pos.column - 1)
end

local function edit_here()
  local win = api.nvim_get_current_win()
  local state = previews[api.nvim_get_current_buf()]
  if state and close(win, state) then
    vim.cmd.startinsert()
  end
end

map_keys = function(state)
  for key, action in pairs({
    gx = { follow_cursor, "Open Link" },
    ["<CR>"] = { follow_cursor, "Open Link" },
    ["<C-LeftMouse>"] = { follow_mouse, "Open Link" },
    i = { edit_here, "Edit Source" },
  }) do
    vim.keymap.set("n", key, action[1], { buffer = state.buf, desc = action[2] })
  end
end

function M.is_preview(buf)
  return previews[buf == 0 and api.nvim_get_current_buf() or buf] ~= nil
end

function M.source(buf)
  local state = previews[buf == 0 and api.nvim_get_current_buf() or buf]
  return state and api.nvim_buf_is_valid(state.source) and state.source or nil
end

function M.source_line(buf, lnum)
  local state = previews[buf == 0 and api.nvim_get_current_buf() or buf]
  return state and to_source(state, lnum, 0).row + 1 or lnum
end

function M.toggle()
  local win, buf = api.nvim_get_current_win(), api.nvim_get_current_buf()
  if previews[buf] then
    close(win, previews[buf])
    return
  elseif vim.bo[buf].filetype ~= "markdown" then
    return notify("Not a Markdown buffer")
  elseif vim.wo[win].diff or vim.w[win].review_styled then
    return notify("No Markdown preview in a diff")
  elseif vim.wo[win].winfixbuf then
    return notify("This window is fixed to its buffer")
  end
  local now = look(win)
  local state, problem = open(win, buf, {
    row = now.cursor[1] - 1, col = now.cursor[2], height = now.height, view = now.view, mark = fn.getpos("''"),
  })
  if not state then
    report({}, problem)
  end
end

return M
