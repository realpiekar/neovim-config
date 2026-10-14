local disk = require("symbols.store.disk")
local feeds = require("navigation.usages.feed")
local list_actions = require("navigation.usages.list_actions")
local searches = require("navigation.usages.search")
local titles = require("navigation.usages.title")

local M = {}

local waiting_before_streaming_ms, streaming_gap_ms = 800, 400

local List = {}
List.__index = List

local function text_at(root, place)
  local lines = vim.split(disk.read(root .. "/" .. place.path) or "", "\n", { plain = true })
  return vim.trim(lines[place.row + 1] or "")
end

local function definition_files(target)
  return vim.tbl_map(function(place)
    return { path = place.path, usages = { { kind = "definition", row = place.row, column = place.column, text = text_at(target.root, place) } } }
  end, target.targets)
end

function List:title()
  local progress = self.search and { read = #self.files, total = self.search.total } or nil
  return titles.of(self.target, self.files, self.hidden, self.problem, progress)
end

function List:show_title()
  local window = require("fzf-lua.utils").fzf_winobj()
  if window and window._o.usages_list == self then
    window:update_main_title(self:title())
  end
end

function List:stream(feed)
  if self.feed ~= feed or not self.search then
    return
  end
  feed:send_new(self.files, self.hidden)
  self:show_title()
  vim.defer_fn(function()
    self:stream(feed)
  end, streaming_gap_ms)
end

function List:finish()
  self.feed:finish(self.files, self.hidden, function()
    self.feed = nil
    self:show_title()
  end)
end

function List:start_search()
  local feed = self.feed
  self.files = {}
  feed:send(definition_files(self.target), self.hidden)
  vim.defer_fn(function()
    self:stream(feed)
  end, waiting_before_streaming_ms)
  self.search = searches.start(self.target, function(files)
    vim.list_extend(self.files, files)
  end, function(problem)
    self.search, self.problem, self.is_complete = nil, problem, true
    table.sort(self.files, function(one, other)
      return one.path < other.path
    end)
    self:finish()
  end)
end

function List:fill(write)
  if not self.is_open then
    return write()
  end
  self.feed = feeds.new(write)
  if self.is_complete then
    self:finish()
  else
    self:start_search()
  end
end

function List:stop()
  if self.search then
    self.search:stop()
  end
  if self.feed then
    self.feed:close()
  end
  self.search, self.feed = nil, nil
end

function List:open(query)
  require("fzf-lua").fzf_exec(function(_, write)
    self:fill(write)
  end, {
    cwd = self.target.root,
    query = query,
    usages_list = self,
    previewer = "builtin",
    search = "\\b" .. self.target.text .. "\\b",
    _cmd = "rg --column --line-number --case-sensitive",
    __ACT_TO = require("fzf-lua.providers.grep").live_grep,
    winopts = {
      title = self:title(),
      on_create = function()
        self:stop()
        self.is_open = true
      end,
      on_close = function()
        self:stop()
        self.is_open = false
      end,
    },
    headers = false,
    actions = list_actions.of(self),
    _resume_reload = function()
      return not self.is_complete
    end,
    fzf_opts = {
      ["--multi"] = true,
      ["--header"] = list_actions.hints(self),
      ["--tiebreak"] = "index",
      ["--delimiter"] = "[:" .. require("fzf-lua.utils").nbsp .. "]",
      ["--with-nth"] = "1,2,3,5..",
    },
  })
end

function M.open(target, files)
  setmetatable({ target = target, files = files or {}, is_complete = files ~= nil, hidden = {}, is_open = false }, List):open()
end

return M
