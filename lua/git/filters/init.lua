local description = require("git.filters.description")
local pickers = require("git.filters.pickers")
local query = require("git.filters.query")
local popup = require("popup")

local M = { for_log = query.for_log, chips = description.chips, short_chips = description.short_chips }

local function choose_field(window, at)
  local items, clearing = {}, { "-" }
  for index, field in ipairs(description.fields) do
    local value = window.filter[field.name]
    items[index] = {
      label = (value and description.label_of(field, value) or field.title) .. "…", key = field.key, chosen = value ~= nil,
      action = function()
        pickers[field.name](window, at)
      end,
    }
    if value then
      clearing[#clearing + 1] = {
        label = "Clear " .. field.short_title,
        action = function()
          window:set_filter(field.name, nil)
        end,
      }
    end
  end
  clearing[#clearing + 1] = {
    label = "Clear All Filters", key = "x", enabled = next(window.filter) ~= nil,
    action = function()
      window:clear_filters()
    end,
  }
  popup.menu(vim.list_extend(items, clearing), { at = at, title = "Show only commits by" })
end

function M.open(window, name, at)
  if name == "any" then
    choose_field(window, at)
  else
    pickers[name](window, at)
  end
end

return M
