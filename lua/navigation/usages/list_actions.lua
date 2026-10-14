local mark_all_unless_marked = require("result_list").mark_all_unless_marked
local opening = require("navigation.opening")
local search_hints = require("ui.search.hints")

local M = {}

local keep_key = "ctrl-q"
local filters = {
  { key = "ctrl-r", kind = "read", name = "Reads" },
  { key = "ctrl-o", kind = "import", name = "Imports" },
  { key = "ctrl-x", kind = "text", name = "Comments" },
}

local function toggle(list, filter)
  return {
    fn = function()
      list.hidden[filter.kind] = not list.hidden[filter.kind]
      list:open(require("fzf-lua").get_last_query())
    end,
    header = false,
    desc = "toggle-" .. filter.name:lower(),
  }
end

local function quickfix(list)
  return {
    fn = function(selected, opts)
      require("fzf-lua.actions").file_sel_to_qf(selected, opts)
      vim.fn.setqflist({}, "a", { title = "Usages of " .. list.target.label })
    end,
    prefix = mark_all_unless_marked,
    header = false,
    desc = "to-quickfix",
  }
end

local function hint(key, label, is_on)
  return { key = "^" .. key:match(".$"):upper(), label = label, on = is_on }
end

function M.hints(list)
  local hints = vim.tbl_map(function(filter)
    return hint(filter.key, filter.name, not list.hidden[filter.kind])
  end, filters)
  table.insert(hints, hint(keep_key, "Keep as list"))
  return search_hints.line(hints, search_hints.colors({}))
end

function M.of(list)
  local globals = require("fzf-lua.config").globals.actions.files
  local actions = vim.tbl_extend("force", {}, globals, opening.list_actions())
  actions[keep_key] = quickfix(list)
  for _, filter in ipairs(filters) do
    actions[filter.key] = toggle(list, filter)
  end
  return actions
end

return M
