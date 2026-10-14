local api = vim.api
local valid = require("diff.window").valid
local M = {}
local ns = api.nvim_create_namespace("review_strip")
local separator = "│"

local function open(config, background)
  local buf = api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  config = vim.tbl_extend("error", config, { style = "minimal", focusable = false, zindex = 10, noautocmd = true })
  local win = api.nvim_open_win(buf, false, config)
  for name, value in pairs({
    wrap = false, foldenable = false, winbar = "",
    winhighlight = ("Normal:%s,NormalFloat:%s,EndOfBuffer:%s"):format(background, background, background),
  }) do
    api.nvim_set_option_value(name, value, { scope = "local", win = win })
  end
  return { win = win, buf = buf, owner = config.win }
end

local function draw(strip, rows)
  local key = table.concat(vim.tbl_map(function(row)
    return table.concat(row, ",")
  end, rows), ";")
  if strip.key == key then
    return
  end
  strip.key = key
  local lines, marks = {}, {}
  for index, row in ipairs(rows) do
    local line = ""
    for _, group in ipairs(row) do
      local from = #line
      line = line .. (group == "WinSeparator" and separator or " ")
      if group ~= "" then
        marks[#marks + 1] = { row = index - 1, from = from, to = #line, group = group }
      end
    end
    lines[index] = line
  end
  api.nvim_buf_set_lines(strip.buf, 0, -1, false, lines)
  api.nvim_buf_clear_namespace(strip.buf, ns, 0, -1)
  for _, mark in ipairs(marks) do
    api.nvim_buf_set_extmark(strip.buf, ns, mark.row, mark.from, { end_col = mark.to, hl_group = mark.group })
  end
end

function M.height(win)
  return api.nvim_win_get_height(win) - (vim.wo[win].winbar ~= "" and 1 or 0)
end

function M.show(panel, name, col, rows, background)
  local config = { relative = "win", win = panel.right_win, row = 0, col = col, width = #rows[1], height = #rows }
  local strip = panel.review.strips[name]
  if not strip then
    strip = open(config, background)
    panel.review.strips[name] = strip
  elseif strip.height ~= config.height or strip.col ~= config.col then
    api.nvim_win_set_config(strip.win, config)
  end
  strip.height, strip.col = config.height, config.col
  draw(strip, rows)
end

function M.close(panel, name)
  local strip = panel.review.strips[name]
  if strip and valid(strip.win) then
    pcall(api.nvim_win_close, strip.win, true)
  end
  panel.review.strips[name] = nil
end

function M.close_all(panel)
  for name in pairs(panel.review.strips) do
    M.close(panel, name)
  end
end

function M.close_stale(panel)
  for name, strip in pairs(panel.review.strips) do
    if strip.owner ~= panel.right_win or not valid(strip.win) then
      M.close(panel, name)
    end
  end
end

return M
