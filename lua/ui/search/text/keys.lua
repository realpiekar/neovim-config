local header = require("ui.search.text.header")
local mark_all_unless_marked = require("result_list").mark_all_unless_marked
local quickfix = require("ui.search.text.quickfix")
local sessions = require("ui.search.text.session")

local M = {}

local shell = vim.fn.shellescape
local stop_filtering = { nvim = "<M-C-G>", fzf = "ctrl-alt-g" }

local function nvim_key(key)
  return key:gsub("ctrl%-", "<C-") .. ">"
end

function M.map(session, buf)
  local function map(key, change)
    vim.keymap.set("t", nvim_key(key), function()
      local sent = change() or nvim_key(key)
      sessions.write(session)
      return sent
    end, { buffer = buf, expr = true })
  end
  for _, switch in ipairs(header.switches) do
    map(switch.key, function()
      sessions.flip_switch(session, switch.name)
    end)
  end
  map("ctrl-x", function()
    sessions.next_scope(session)
  end)
  if not session.purpose then
    map("ctrl-g", function()
      session.filtering = not session.filtering
      return not session.filtering and stop_filtering.nvim or nil
    end)
  end
end

local function filter_keys(session, search_again)
  local live_query = shell(session.live_query)
  return {
    ["ctrl-g"] = {
      table.concat({
        ("execute-silent(printf %%s {q} > %s)"):format(live_query), "unbind(change)", "transform-prompt(printf '%s > ' {q})",
        "clear-query", "enable-search", search_again,
      }, "+"),
      desc = "filter-results",
    },
    [stop_filtering.fzf] = table.concat({
      "disable-search", "change-prompt(> )", ("transform-query(cat %s)"):format(live_query), "rebind(change)", search_again,
    }, "+"),
  }
end

function M.fzf(session, search_command)
  local show_header = ("transform-header(cat %s %s)"):format(shell(session.header), shell(session.status))
  local search_again = ("%s+reload:%s {q}"):format(show_header, search_command)
  local keys = session.purpose and {} or filter_keys(session, search_again)
  keys.load = show_header
  keys["ctrl-x"] = { search_again, desc = "search-scope" }
  for _, switch in ipairs(header.switches) do
    keys[switch.key] = { search_again, desc = "toggle-" .. switch.name }
  end
  return keys
end

local function common_actions(own_keys)
  local actions = {}
  for key, action in pairs(require("fzf-lua.config").globals.actions.files) do
    if action and not own_keys[key] then
      actions[key] = action
    end
  end
  return actions
end

local function once_idle(action)
  vim.api.nvim_create_autocmd("SafeState", { once = true, callback = vim.schedule_wrap(action) })
end

local function purpose_actions(session)
  local actions = {}
  for _, key in ipairs(session.purpose.keys) do
    actions[key.key] = {
      fn = function(_, opts)
        once_idle(function()
          key.run(sessions.accepted(session, opts.last_query or ""))
        end)
      end,
      desc = key.name,
    }
  end
  return actions
end

function M.actions(session, own_keys)
  if session.purpose then
    return purpose_actions(session)
  end
  local actions = common_actions(own_keys)
  actions["ctrl-q"] = {
    fn = function(entries, opts)
      quickfix.open(entries, session.cwd, "Find in Files: " .. (opts.last_query or ""))
    end,
    prefix = mark_all_unless_marked,
    desc = "keep-as-list",
  }
  return actions
end

return M
