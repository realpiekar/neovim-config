local api = vim.api
local shells = require("ui.terminal.shells")
local window = require("ui.terminal.window")
local M = {}
local last = 1

function M.resume()
  local term = shells.shown()
  if term and term.buf == api.nvim_get_current_buf() then
    vim.cmd.startinsert()
  end
end

function M.show(id)
  if vim.fn.getcmdwintype() ~= "" then
    return
  end
  local previous = {}
  for _, term in ipairs(shells.list()) do
    if shells.id_of(term) == id and term:win_valid() and not term:on_current_tab() then
      term:hide()
    elseif shells.id_of(term) ~= id and term:win_valid() then
      previous[#previous + 1] = term
    end
  end
  last = id
  local term = shells.find(id)
  if term then
    shells.mark_read(term.buf)
    term:show()
    term:focus()
    vim.cmd.startinsert()
  else
    window.open(id)
  end
  if #previous > 0 then
    vim.cmd.redraw()
  end
  for _, other in ipairs(previous) do
    other:hide()
  end
  shells.watch()
end

function M.show_neighbour(id)
  local term = shells.neighbour(id)
  if term then
    M.show(shells.id_of(term))
  end
end

function M.uncover()
  local term = shells.shown()
  if term and term.win == api.nvim_get_current_win() then
    local target = window.main_window(term.win)
    term:hide()
    if target then
      api.nvim_set_current_win(target)
    end
    vim.cmd.stopinsert()
  end
end

function M.toggle()
  local count = vim.fn.mode() == "t" and 0 or vim.v.count
  if count > 0 then
    return M.show(count)
  end
  local visible = shells.shown()
  if visible and visible.buf == api.nvim_get_current_buf() then
    visible:hide()
  elseif visible then
    M.show(shells.id_of(visible))
  else
    local first = shells.list()[1]
    M.show(shells.find(last) and last or first and shells.id_of(first) or last)
  end
end

function M.new()
  local id = 1
  while shells.find(id) do
    id = id + 1
  end
  M.show(id)
end

function M.cycle(step)
  local list = shells.list()
  if #list == 0 then
    return M.new()
  end
  local index = step > 0 and 0 or 1
  for i, term in ipairs(list) do
    if shells.id_of(term) == last then
      index = i
    end
  end
  M.show(shells.id_of(list[(index - 1 + step) % #list + 1]))
end

function M.pick()
  local list = shells.list()
  if #list == 0 then
    return M.new()
  end
  vim.ui.select(list, {
    prompt = "Terminal", at = "center",
    format_item = function(term)
      return ("Terminal %d: %s"):format(shells.id_of(term), (shells.process(term.buf)))
    end,
  }, function(term)
    if term then
      M.show(shells.id_of(term))
      vim.defer_fn(M.resume, 50)
    end
  end)
end

return M
