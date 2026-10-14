local api = vim.api
local words = require("text")
local M = {}

local left_margin, after_key, after_column = " ", 2, 3
local only_top_border = { "", "─", "", "", "", "", "", "" }
local top_border_rows = 1
local not_keys = { load = true, zero = true }
local namespace = api.nvim_create_namespace("search_help")
local events = api.nvim_create_augroup("search_help", {})
local shown

local function has_no_name(text)
  return text:find("^function: ?") or text:find("^table: ?")
end

local function name_of(binding)
  local name = require("fzf-lua.config").get_action_helpstr(binding)
  if not has_no_name(name) then
    return name
  end
  local run = type(binding) == "table" and (binding.fn or binding[1]) or binding
  for action_name, action in vim.spairs(require("fzf-lua.actions")) do
    if action == run then
      return (action_name:gsub("_", "-"))
    end
  end
  return "run"
end

local function is_written_for_fzf(binding)
  return type(binding) == "string" and binding:find("[^%w-]") ~= nil
end

local function read_keys(keymap, actions, preview_actions, preview_mode)
  local keys, known = {}, {}
  local function add(key, binding)
    if binding and not known[key] and not not_keys[key] then
      known[key] = true
      table.insert(keys, { key = key, name = name_of(binding) })
    end
  end
  for key, action in vim.spairs(actions or {}) do
    add(key == "default" and "enter" or key, action)
  end
  for _, mode in ipairs({ "builtin", "fzf" }) do
    for key, binding in vim.spairs(keymap[mode]) do
      if not is_written_for_fzf(binding) and (mode == preview_mode or not preview_actions[binding]) then
        add(mode == "builtin" and require("fzf-lua.utils").neovim_bind_to_fzf(key) or key, binding)
      end
    end
  end
  return keys
end

local function split_into_columns(keys, height)
  local columns = {}
  for index, key in ipairs(keys) do
    if (index - 1) % height == 0 then
      table.insert(columns, { keys = {}, key_width = 0, name_width = 0 })
    end
    local column = columns[#columns]
    table.insert(column.keys, key)
    column.key_width = math.max(column.key_width, words.width(key.key) + after_key)
    column.name_width = math.max(column.name_width, words.width(key.name))
  end
  return columns
end

local function split_into_pages(columns, width)
  local pages, used = { {} }, #left_margin
  for _, column in ipairs(columns) do
    local needed = column.key_width + column.name_width
    if #pages[#pages] > 0 and used + needed > width then
      table.insert(pages, {})
      used = #left_margin
    end
    table.insert(pages[#pages], column)
    used = used + needed + after_column
  end
  return pages
end

local function lay_out(keys, width, highest)
  local pages
  for height = 1, highest do
    pages = split_into_pages(split_into_columns(keys, height), width)
    if #pages == 1 then
      break
    end
  end
  return pages
end

local function draw(buf, columns)
  local lines, marks = {}, {}
  for _, column in ipairs(columns) do
    for row = 1, #columns[1].keys do
      local key = column.keys[row] or { key = "", name = "" }
      local line = lines[row] and lines[row] .. (" "):rep(after_column) or left_margin
      table.insert(marks, { row = row - 1, first = #line, last = #line + #key.key })
      lines[row] = line .. words.pad(key.key, column.key_width) .. words.pad(key.name, column.name_width)
    end
  end
  api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  for _, mark in ipairs(marks) do
    api.nvim_buf_set_extmark(buf, namespace, mark.row, mark.first, { end_col = mark.last, hl_group = "FzfLuaHeaderBind" })
  end
end

local function title_of(help)
  if help.page_count == 1 then
    return " Keys "
  end
  local next_step = help.page < help.page_count and "shows more" or "closes"
  return (" Keys %d/%d, F1 %s "):format(help.page, help.page_count, next_step)
end

local function show(help)
  local bottom = vim.o.lines - vim.o.cmdheight
  local pages = lay_out(help.keys, vim.o.columns, math.max(bottom - top_border_rows, 1))
  help.page, help.page_count = math.min(help.page, #pages), #pages
  local columns = pages[help.page]
  local height = #columns[1].keys
  local place = {
    relative = "editor", style = "minimal", border = only_top_border, zindex = help.zindex,
    row = bottom - height - top_border_rows, col = 0, width = vim.o.columns, height = height,
    title = title_of(help),
  }
  if help.win then
    api.nvim_win_set_config(help.win, place)
  else
    help.buf = api.nvim_create_buf(false, true)
    vim.bo[help.buf].bufhidden = "wipe"
    help.win = api.nvim_open_win(help.buf, false, place)
    vim.wo[help.win][0].wrap = false
    vim.wo[help.win][0].winhighlight = ("Normal:%s,FloatBorder:%s,FloatTitle:%s"):format(
      help.colors.help_normal, help.colors.help_border, help.colors.help_border)
  end
  draw(help.buf, columns)
end

local function close()
  api.nvim_clear_autocmds({ group = events })
  if shown and api.nvim_win_is_valid(shown.win) then
    api.nvim_win_close(shown.win, true)
  end
  shown = nil
end

local function toggle(keymap, actions, colors, zindex, preview_actions, preview_mode)
  if shown and shown.page == shown.page_count then
    return close()
  elseif shown then
    shown.page = shown.page + 1
    show(shown)
    return close
  end
  shown = { keys = read_keys(keymap, actions, preview_actions, preview_mode), colors = colors, zindex = zindex, page = 1 }
  show(shown)
  api.nvim_create_autocmd("VimResized", { group = events, callback = function()
    show(shown)
  end })
  return close
end

function M.setup()
  require("fzf-lua.win.help").toggle = toggle
end

return M
