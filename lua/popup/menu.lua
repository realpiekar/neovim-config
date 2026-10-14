local api, fn = vim.api, vim.fn
local words = require("text")
local canvas = require("popup.canvas")
local keys = require("popup.keys")
local layout = require("popup.layout")
local mouse = require("popup.mouse")
local window = require("popup.window")
local M = {}

local separator = "-"

local function read_entries(items)
  local entries = {}
  for _, item in ipairs(items) do
    if item ~= separator then
      entries[#entries + 1] = {
        label = words.clean(item.label), key = item.key, hint = keys.hint(item.key), action = item.action,
        enabled = item.enabled ~= false and not item.is_text, chosen = item.chosen, is_text = item.is_text,
      }
    elseif #entries > 0 and entries[#entries] ~= separator then
      entries[#entries + 1] = separator
    end
  end
  if entries[#entries] == separator then
    entries[#entries] = nil
  end
  return entries
end

local function natural_width(entries, title)
  local width = layout.clamp(api.nvim_strwidth(title or "") + 4, 24, 60)
  for _, entry in ipairs(entries) do
    if entry ~= separator then
      local hint = api.nvim_strwidth(entry.hint)
      width = math.max(width, api.nvim_strwidth(entry.label) + (hint > 0 and hint + 4 or 0) + 4)
    end
  end
  return width
end

local function entry_row(entry, selected, width, bar)
  if entry == separator then
    return { { " " .. ("─"):rep(width - 2), "PopupBorder" }, { bar, "PopupScrollbar" } }
  end
  local label_group, key_group = "PopupMenu", "PopupMenuKey"
  if selected then
    label_group, key_group = "PopupMenuSelected", "PopupMenuSelectedKey"
  elseif entry.is_text then
    label_group = "PopupMenuTitle"
  elseif not entry.enabled then
    label_group, key_group = "PopupMenuDisabled", "PopupMenuDisabled"
  end
  local room = width - 4 - api.nvim_strwidth(entry.hint)
  local label = words.fit(entry.label, entry.hint == "" and room or room - 2)
  return {
    { (entry.chosen and "✓ " or "  ") .. words.pad(label, room), label_group, entry },
    { entry.hint .. " ", key_group, entry },
    { bar, bar == " " and key_group or "PopupScrollbar", entry },
  }
end

local Menu = {}
Menu.__index = Menu

function Menu:layout()
  local screen_rows, columns = canvas.screen_size()
  local total, rows = #self.entries, {}
  local width = math.min(natural_width(self.entries, self.title), columns - 2)
  self.shown = math.min(total, screen_rows - 2)
  self.top = layout.clamp(self.top, 1, total - self.shown + 1)
  for index = 1, self.shown do
    local entry = self.entries[self.top + index - 1]
    rows[index] = entry_row(entry, entry == self.selected, width, layout.scrollbar(index, self.top, self.shown, total))
  end
  local place = layout.centered(self.shown + 2, width + 2, screen_rows, columns)
  if self.spot then
    place.row, place.col = layout.beside(self.spot, self.shown + 2, width + 2, screen_rows, columns)
  end
  place.title = self.title and { { " " .. words.fit(self.title, width - 4) .. " ", "PopupMenuTitle" } } or nil
  return rows, place
end

function Menu:point(target)
  self.selected = type(target) == "table" and target.enabled and target or nil
end

function Menu:choose(entry)
  window.close(self, entry.action)
end

function Menu:click(entry)
  if entry.enabled then
    mouse.ignore_second_click()
    self:choose(entry)
  end
end

function Menu:highlighted()
  return self.selected
end

function Menu:highlight(entry)
  local index = 1
  while self.entries[index] ~= entry do
    index = index + 1
  end
  self.selected = entry
  self.top = layout.clamp(self.top, index - self.shown + 1, index)
  canvas.draw(self)
end

function Menu:step(delta)
  local total = #self.entries
  local index = delta > 0 and 0 or total + 1
  for position, entry in ipairs(self.entries) do
    index = entry == self.selected and position or index
  end
  for _ = 1, total do
    index = (index + delta - 1) % total + 1
    if self.entries[index].enabled then
      return self:highlight(self.entries[index])
    end
  end
end

function Menu:bind_entries()
  local with_key, without_letter = {}, {}
  for _, entry in ipairs(self.entries) do
    if entry ~= separator and entry.enabled then
      table.insert(entry.key and with_key or without_letter, entry)
      if entry.key and not entry.key:find("%a") then
        table.insert(without_letter, entry)
      end
    end
  end
  keys.ignore(self.buf, "n", keys.commands())
  keys.bind_first_letters(self, without_letter)
  for _, entry in ipairs(with_key) do
    keys.bind(self.buf, "n", { entry.key }, function()
      self:choose(entry)
    end)
  end
end

function Menu:bind()
  mouse.bind(self, self.buf)
  self:bind_entries()
  keys.bind(self.buf, "n", { "j", "<Down>" }, function()
    self:step(1)
  end)
  keys.bind(self.buf, "n", { "k", "<Up>" }, function()
    self:step(-1)
  end)
  keys.bind(self.buf, "n", { "<CR>" }, function()
    if self.selected then
      self:choose(self.selected)
    end
  end)
  keys.bind(self.buf, "n", { "<Esc>", "q", "<C-c>" }, function()
    window.close(self)
  end)
end

local function is_in_file()
  return vim.bo.buftype == "" and api.nvim_win_get_config(0).relative == ""
end

local function spot_of(at)
  if at == "center" or at == "cursor_in_file" and not is_in_file() then
    return
  elseif at == "mouse" then
    local pointer = fn.getmousepos()
    return { row = pointer.screenrow, col = pointer.screencol }
  end
  local cursor = fn.screenpos(0, fn.line("."), fn.col("."))
  return { row = cursor.row, col = cursor.col }
end

function Menu:place()
  self.spot = spot_of(self.at)
end

function M.open(items, opts)
  opts = opts or {}
  local menu = setmetatable({
    entries = read_entries(items), title = opts.title and words.clean(opts.title), top = 1, at = opts.at,
    waits_for_answer = opts.waits_for_answer, blocks = opts.blocks, resumes_mode = opts.resumes_mode,
    on_cancel = opts.on_cancel,
  }, Menu)
  if #menu.entries == 0 then
    return
  end
  if opts.at ~= "mouse" then
    menu.selected = vim.iter(menu.entries):find(function(entry)
      return entry.enabled
    end)
  end
  window.open(menu)
end

return M
