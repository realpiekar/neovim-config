local description = require("git.filters.description")
local query = require("git.filters.query")
local popup = require("popup")
local words = require("text")
local M = {}

local shown_choices = 12
local recent_days = { { "Last 24 hours", 1 }, { "Last 7 days", 7 }, { "Last 30 days", 30 }, { "Last 365 days", 365 } }

local function text_or_nil(text)
  return text ~= "" and text or nil
end

function M.text(window)
  popup.prompt({
    title = "Find commits",
    label = "Words from the message, or a commit hash to go to",
    default = window.filter.text,
    submit = function(text)
      if not query.looks_like_hash(text) then
        return window:set_filter("text", text_or_nil(text))
      end
      window.repo:resolve(text, function(hash)
        if not window:alive() then
          return
        elseif hash then
          window:show_hash(hash)
        else
          window:set_filter("text", text)
        end
      end)
    end,
  })
end

local function choose_from_all(window, choice)
  vim.ui.select(choice.values, { prompt = choice.title }, function(value)
    if value and window:alive() then
      window:set_filter(choice.name, choice.to_filter(value))
    end
  end)
end

local function choose(window, at, choice)
  local active = window.filter[choice.name]
  local chosen = active and description.value_of(choice.name, active)
  local items = {}
  for index, value in ipairs(vim.list_slice(choice.values, 1, shown_choices)) do
    items[index] = {
      label = words.shorten(value, 50), chosen = value == chosen,
      action = function()
        window:set_filter(choice.name, choice.to_filter(value))
      end,
    }
  end
  if #choice.values > shown_choices then
    vim.list_extend(items, { "-", {
      label = "Choose from all " .. #choice.values .. "…", key = "a",
      action = function()
        choose_from_all(window, choice)
      end,
    } })
  end
  popup.menu(items, { at = at, title = choice.title })
end

function M.branch(window, at)
  local names, by_name = query.branches(window.refs)
  choose(window, at, {
    name = "branch", title = "Branch", values = names,
    to_filter = function(name)
      return by_name[name]
    end,
  })
end

function M.user(window, at)
  choose(window, at, {
    name = "user", title = "User", values = query.authors(window.all_commits),
    to_filter = function(name)
      return name
    end,
  })
end

local function ask_days(window)
  popup.prompt({
    title = "Commits between two days",
    label = "First and last day, for example 2026-01-31 2026-02-15",
    check = query.days_problem,
    submit = function(text)
      window:set_filter("date", query.days(text))
    end,
  })
end

function M.date(window, at)
  local items = {}
  for index, choice in ipairs(recent_days) do
    local label, count = unpack(choice)
    items[index] = {
      label = label, chosen = window.filter.date ~= nil and window.filter.date.label == label,
      action = function()
        window:set_filter("date", query.last_days(label, count))
      end,
    }
  end
  vim.list_extend(items, { "-", {
    label = "Days…", key = "d",
    action = function()
      ask_days(window)
    end,
  } })
  popup.menu(items, { at = at, title = "Date" })
end

local function ask_path(window)
  popup.prompt({
    title = "Commits that changed a file or folder",
    label = "Path from the top of the repository",
    default = window.filter.path,
    submit = function(text)
      window:set_filter("path", text_or_nil(query.clean_path(text)))
    end,
  })
end

function M.path(window, at)
  local file = window.origin_file
  if not file then
    return ask_path(window)
  end
  local function item(path, label)
    return {
      label = label,
      action = function()
        window:set_filter("path", path)
      end,
    }
  end
  local items, folder = { item(file, words.shorten(file, 60)) }, vim.fs.dirname(file)
  if folder ~= "." then
    items[2] = item(folder, words.shorten(folder, 60) .. "/")
  end
  vim.list_extend(items, { "-", {
    label = "Another Path…", key = "p",
    action = function()
      ask_path(window)
    end,
  } })
  popup.menu(items, { at = at, title = "Path" })
end

return M
