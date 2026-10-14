local caption = require("popup.vim_ui.caption")
local dialog = require("popup.dialog")
local fuzzy_list = require("popup.vim_ui.fuzzy_list")
local layout = require("popup.layout")
local menu = require("popup.menu")
local words = require("text")
local M = {}

local most_menu_items, most_answers = 12, 3
local widest_answer, widest_title = 20, 56
local number_keys = "1234567890"
local plain_answers = { yes = true, no = true, ok = true, cancel = true }
local safe_answers = { no = true, cancel = true, abort = true, keep = true, skip = true }

local function labels_of(items, format_item)
  return vim.tbl_map(function(item)
    return words.clean((tostring((format_item or tostring)(item)):gsub("\n", " ")))
  end, items)
end

local function is_question(prompt, labels)
  if #labels < 2 or #labels > most_answers or layout.widest(labels) > widest_answer then
    return false
  end
  return prompt:find("%?%s*$") ~= nil or vim.iter(labels):all(function(label)
    return plain_answers[label:lower()]
  end)
end

local function safest(labels)
  for index, label in ipairs(labels) do
    if safe_answers[label:lower():match("^%a+")] then
      return index
    end
  end
  return 1
end

local function ask_question(opts, labels, answer, ending)
  local title, text = caption.read(opts.prompt, "Select")
  local buttons = {}
  for index, label in ipairs(labels) do
    buttons[index] = { label = label, action = answer(index) }
  end
  dialog.open(vim.tbl_extend("error", {
    title = title, text = text, buttons = buttons, default = safest(labels),
  }, ending))
end

local function open_menu(opts, labels, answer, ending)
  local title, text = caption.read(opts.prompt, "Select")
  local lines, items = layout.wrap({ title, unpack(text) }, widest_title), {}
  for index = 2, #lines do
    table.insert(items, { label = lines[index], is_text = true })
  end
  table.insert(items, "-")
  for index, label in ipairs(labels) do
    local key = number_keys:sub(index, index)
    table.insert(items, { label = label, key = key ~= "" and key or nil, action = answer(index) })
  end
  menu.open(items, vim.tbl_extend("error", {
    title = lines[1], at = opts.at or "cursor_in_file", waits_for_answer = true,
  }, ending))
end

function M.ask(items, opts, on_choice, blocks)
  local labels = labels_of(items, opts.format_item)
  local function answer(index)
    return function()
      on_choice(items[index], index)
    end
  end
  local function cancel()
    on_choice(nil, nil)
  end
  local ending = { on_cancel = cancel, resumes_mode = true, blocks = blocks }
  if #items == 0 and blocks then
    cancel()
  elseif #items == 0 then
    vim.schedule(cancel)
  elseif is_question(opts.prompt or "", labels) then
    ask_question(opts, labels, answer, ending)
  elseif #items > most_menu_items and not blocks and fuzzy_list.is_available() then
    local title, text = caption.read(opts.prompt, "Select")
    fuzzy_list.open({ title = title, text = text, labels = labels, answer = answer, cancel = cancel })
  else
    open_menu(opts, labels, answer, ending)
  end
end

return M
