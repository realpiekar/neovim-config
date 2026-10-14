local api, fn = vim.api, vim.fn
local chunks = require("git.chunks")
local words = require("text")
local ns = api.nvim_create_namespace("git_window")
local by_buffer = {}
local Pane = {}
Pane.__index = Pane

local buffer_options = {
  buftype = "nofile", bufhidden = "hide", swapfile = false, undolevels = -1, modifiable = false, filetype = "git-window",
}
local window_options = {
  number = false, relativenumber = false, signcolumn = "no", foldcolumn = "0", foldenable = false, foldmethod = "manual",
  wrap = false, list = false, spell = false, colorcolumn = "", statuscolumn = "", scrolloff = 0, sidescrolloff = 0, winfixbuf = true,
  cursorlineopt = "line", fillchars = "eob: ,lastline: ", winbar = "",
}

local bar_highlights = "WinBar:GitWindowBar,WinBarNC:GitWindowBar,StatusLine:GitWindowStatus,StatusLineNC:GitWindowStatus,CursorLine:"

local function hover_at(pane, area, row)
  local hovered = pane.hovered
  return hovered and hovered.area == area and hovered.row == row and hovered or nil
end

local function draw_chunks(pane, row, line, hovered)
  local col = 0
  for index, chunk in ipairs(line) do
    local stop = col + #chunk[1]
    local group = hovered and hovered.index == index and chunk[4] or chunk[2]
    if group and stop > col then
      api.nvim_buf_set_extmark(pane.buf, ns, row, col, {
        end_col = stop, hl_group = group, priority = 100, ephemeral = true, strict = false,
      })
    end
    col = stop
  end
end

local function background_of(pane, index, line, hovered)
  local marked = pane.marked
  if index == pane.cursor_row or marked and index >= marked[1] and index <= marked[2] then
    return marked and "GitWindowSelected"
  end
  return hovered and pane.selects and "GitWindowHover" or line.background
end

local function draw_row(pane, row)
  local index = row + 1
  local line = pane:row(index)
  if not line then
    return
  end
  local hovered = hover_at(pane, "text", index)
  draw_chunks(pane, row, line, hovered)
  local background = background_of(pane, index, line, hovered)
  if background then
    api.nvim_buf_set_extmark(pane.buf, ns, row, 0, {
      end_row = row + 1, end_col = 0, hl_group = background, hl_eol = true, priority = 10, ephemeral = true, strict = false,
    })
  end
end

local function draw_range(...)
  local buf, first, _, last, last_col = select(3, ...)
  for row = first, last_col > 0 and last or last - 1 do
    draw_row(by_buffer[buf], row)
  end
end

api.nvim_set_decoration_provider(ns, {
  on_win = function(_, win, buf)
    local pane = by_buffer[buf]
    if not pane then
      return false
    end
    pane.cursor_row = vim.wo[win].cursorline and api.nvim_win_get_cursor(win)[1] or 0
  end,
  on_range = draw_range,
})

function Pane.new(title, fields)
  local pane = setmetatable(fields, Pane)
  pane.texts, pane.rows, pane.bars = { "" }, {}, {}
  pane.buf = api.nvim_create_buf(false, true)
  for option, value in pairs(buffer_options) do
    vim.bo[pane.buf][option] = value
  end
  by_buffer[pane.buf] = pane
  words.name_buffer(pane.buf, title)
  return pane
end

function Pane:destroy()
  by_buffer[self.buf] = nil
  if api.nvim_buf_is_valid(self.buf) then
    api.nvim_buf_delete(self.buf, { force = true })
  end
end

function Pane:row(index)
  return self.rows[index]
end

function Pane:visible()
  return self.win ~= nil and api.nvim_win_is_valid(self.win)
end

function Pane:attach(win)
  self.win = win
  for option, value in pairs(vim.tbl_extend("force", window_options, self.options or {})) do
    api.nvim_set_option_value(option, value, { scope = "local", win = win })
  end
  self:focus(false)
  for name, bar in pairs(self.bars) do
    self:set_bar(name, bar)
  end
end

function Pane:open(config)
  if not self:visible() then
    self:attach(api.nvim_open_win(self.buf, false, config))
  end
end

function Pane:open_or_move(config)
  if self:visible() then
    api.nvim_win_set_config(self.win, config)
  end
  self:open(config)
end

function Pane:close()
  local win = self:visible() and self.win
  self.win = nil
  if win then
    api.nvim_win_close(win, true)
  end
end

function Pane:close_copy(win)
  if win ~= self.win and api.nvim_win_is_valid(win) and api.nvim_win_get_buf(win) == self.buf and self:visible() then
    api.nvim_set_current_win(self.win)
    api.nvim_win_close(win, true)
  end
end

function Pane:width()
  return self:visible() and api.nvim_win_get_width(self.win) or 0
end

function Pane:focus(active)
  local shown = self.selects and (active or self.keeps_selection) or false
  vim.wo[self.win][0].cursorline = shown
  vim.wo[self.win][0].winhighlight = bar_highlights .. (active and "GitWindowSelected" or "GitWindowSelectedInactive")
end

function Pane:redraw()
  if self:visible() then
    api.nvim__redraw({ win = self.win, valid = false })
  end
end

function Pane:write(first, last, texts)
  vim.bo[self.buf].modifiable = true
  api.nvim_buf_set_lines(self.buf, first - 1, last, false, texts)
  vim.bo[self.buf].modifiable = false
end

local function changed_range(old, new)
  local first, old_last, new_last = 1, #old, #new
  while first <= old_last and first <= new_last and old[first] == new[first] do
    first = first + 1
  end
  while old_last >= first and new_last >= first and old[old_last] == new[new_last] do
    old_last, new_last = old_last - 1, new_last - 1
  end
  return first, old_last, new_last
end

function Pane:set_texts(texts)
  local first, old_last, last = changed_range(self.texts, texts)
  if first <= old_last or first <= last then
    self:write(first, old_last, vim.list_slice(texts, first, last))
  end
  self.texts = texts
  self:redraw()
end

function Pane:replace(first, texts)
  self:write(first, first + #texts - 1, texts)
  for offset, text in ipairs(texts) do
    self.texts[first + offset - 1] = text
  end
end

function Pane:cursor()
  return self:visible() and api.nvim_win_get_cursor(self.win)[1] or 1
end

function Pane:place(row, top)
  if not self:visible() then
    return
  end
  local last_top = math.max(1, api.nvim_buf_line_count(self.buf) - fn.winheight(self.win) + 1)
  api.nvim_win_call(self.win, function()
    fn.winrestview({ lnum = row, col = 0, topline = math.min(top, last_top), leftcol = 0 })
  end)
end

function Pane:keep_view(target, row, top)
  local stays_at_top = top == 1 and target <= fn.winheight(self.win)
  self:place(target, stays_at_top and 1 or math.max(1, top + target - row))
end

function Pane:rows_below(limit)
  local height = fn.winheight(self.win)
  local text = api.nvim_win_text_height(self.win, { start_row = fn.line("w0", self.win) - 1, max_height = height + limit })
  return math.max(0, math.min(limit, text.all - height))
end

function Pane:scroll(step)
  local count = step > 0 and self:rows_below(step) or -step
  if count > 0 then
    api.nvim_win_call(self.win, function()
      vim.cmd("normal! " .. count .. vim.keycode(step > 0 and "<C-e>" or "<C-y>"))
    end)
  end
end

function Pane:view()
  local row = self:cursor()
  local top = self:visible() and api.nvim_win_call(self.win, function()
    return fn.line("w0")
  end) or 1
  return row, top
end

function Pane:go_to(row)
  if not self:visible() then
    return
  end
  local height, first, last = fn.winheight(self.win), 0, 0
  api.nvim_win_call(self.win, function()
    first, last = fn.line("w0"), fn.line("w$")
  end)
  local top = first
  if row < first or row > last then
    top = math.max(1, row - math.floor(height / 2))
  end
  self:place(row, top)
end

function Pane:set_rows(rows)
  local row, top = self:view()
  local key = self.first_key
  if self.rows[row] then
    key = self.rows[row].key
  end
  local texts, found = {}, nil
  for index, line in ipairs(rows) do
    texts[index] = chunks.text(line)
    found = found or key and line.key == key and index
  end
  self.rows = rows
  self:set_texts(#texts > 0 and texts or { "" })
  if found and found ~= row then
    self:keep_view(found, row, top)
  end
end

local function bar_text(bar, hovered)
  local parts = {}
  for index, chunk in ipairs(bar) do
    parts[index] = "%#" .. (hovered and hovered.index == index and chunk[4] or chunk[2]) .. "#" .. chunk[1]:gsub("%%", "%%%%")
  end
  return table.concat(parts)
end

function Pane:set_bar(name, bar)
  self.bars[name] = bar
  if not self:visible() then
    return
  end
  local value = bar_text(bar, hover_at(self, name))
  if vim.wo[self.win][0][name] ~= value then
    api.nvim_set_option_value(name, value, { scope = "local", win = self.win })
  end
end

function Pane:hover(spot, hit)
  self.hovered = hit
  if spot.area == "text" and self:visible() then
    api.nvim__redraw({ win = self.win, range = { spot.row - 1, spot.row } })
  elseif self.bars[spot.area] then
    self:set_bar(spot.area, self.bars[spot.area])
  end
end

local function chunk_at(line, position, size)
  local passed = 0
  for index, chunk in ipairs(line or {}) do
    passed = passed + size(chunk[1])
    if position <= passed then
      return index, chunk[3]
    end
  end
end

local function bytes(text)
  return #text
end

local function area_of(pane, mouse)
  if mouse.wincol > pane:width() then
    return "separator"
  elseif mouse.winrow == 1 and vim.wo[pane.win].winbar ~= "" then
    return "winbar"
  elseif mouse.winrow > api.nvim_win_get_height(pane.win) then
    return "statusline"
  end
  local first = mouse.line > 0 and fn.screenpos(pane.win, mouse.line, 1).row or 0
  local rows = first > 0 and api.nvim_win_text_height(pane.win, { start_row = mouse.line - 1, end_row = mouse.line - 1 }).all or 0
  return mouse.screenrow < first + rows and "text" or "empty"
end

function Pane.at(mouse)
  local on_window = mouse.winid ~= 0 and mouse.winrow > 0
  local pane = on_window and by_buffer[api.nvim_win_get_buf(mouse.winid)]
  if not pane or pane.win ~= mouse.winid then
    return
  end
  local hit = { pane = pane, area = area_of(pane, mouse) }
  if hit.area == "text" then
    hit.row = mouse.line
    hit.index, hit.target = chunk_at(pane:row(mouse.line), mouse.column, bytes)
  elseif pane.bars[hit.area] then
    hit.index, hit.target = chunk_at(pane.bars[hit.area], mouse.wincol, words.width)
  end
  return hit
end

return Pane
