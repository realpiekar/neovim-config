local M = {}

local MARGIN = 5

local function index_of(list, file)
  for idx = 1, list:count() do
    if list:get(idx).file == file then
      return idx
    end
  end
end

local function nearest_index(picker, path)
  local cwd = picker:cwd()
  local idx = index_of(picker.list, path)
  while not idx and vim.startswith(path, cwd .. "/") do
    path = vim.fs.dirname(path)
    idx = index_of(picker.list, path)
  end
  return idx
end

local function margin(list)
  return math.min(MARGIN, math.floor(list:height() / 4))
end

local function current_top(list)
  local target = list.target
  return target and (target.first and index_of(list, target.first) or target.top) or list.top
end

local function comfortable_top(list, idx, top)
  local height, space = list:height(), margin(list)
  local lowest, highest = idx - height + 1 + space, idx - space
  local parent = list:get(idx).parent
  local parent_idx = parent and index_of(list, parent.file)
  if parent_idx and parent_idx >= lowest then
    highest = math.min(highest, parent_idx)
  end
  if top < lowest or top > highest then
    top = math.max(lowest, math.min(idx - math.floor(height / 2), highest))
  end
  return math.max(1, math.min(top, list:count() - height + 1))
end

local function resolve(list)
  local target = list.target
  local idx
  if target.reveal then
    idx = nearest_index(list.picker, target.file)
  else
    idx = index_of(list, target.file)
  end
  if not idx then
    return { cursor = target.cursor, top = target.top }
  end
  local top = current_top(list)
  if target.reveal or idx - top ~= target.cursor - target.top then
    top = comfortable_top(list, idx, top)
  end
  return { cursor = idx, top = top }
end

local function reveal(picker, path)
  if picker.closed then
    return
  end
  local list = picker.list
  local idx = nearest_index(picker, path)
  if idx then
    local top = comfortable_top(list, idx, current_top(list))
    list.target = nil
    list:view(idx, top)
    return true
  end
end

function M.attach(picker)
  local list = picker.list
  local set_target, move, render = list.set_target, list.move, list.render
  list.set_target = function(self, cursor, top, opts)
    local kept = self.target
    set_target(self, cursor, top, opts)
    local item, first = self:current(), self:get(self.top)
    if not cursor and self.target ~= kept and item and first then
      self.target.file, self.target.first = item.file, first.file
    end
  end
  list.move = function(self, to, ...)
    if to == 0 then
      return move(self, to, ...)
    end
    self.state.scrolloff = margin(self)
    move(self, to, ...)
    self.state.scrolloff = 0
  end
  list.render = function(self)
    local target = self.target
    if not (target and target.file and self.picker and self.win:valid()) then
      return render(self)
    end
    self.target = resolve(self)
    render(self)
    if self.picker:is_active() then
      self.target = target
    end
  end
end

function M.setup()
  local Actions = require("snacks.explorer.actions")
  local update = Actions.update
  Actions.reveal = reveal
  Actions.update = function(picker, opts)
    update(picker, opts)
    local target = picker.list.target
    if target and opts and type(opts.target) == "string" then
      target.file, target.reveal = opts.target, true
    end
  end
end

return M
