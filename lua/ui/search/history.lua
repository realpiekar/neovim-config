local fn = vim.fn
local M = {}

local kinds = { command_history = ":", search_history = "/" }
local literal_key = "\22"
local first_fzf_with_folded_entries = { 0, 53 }

local function read(kind)
  local history = { texts = {}, offsets = {} }
  for offset = 0, fn.histnr(kind) - 1 do
    local text = fn.histget(kind, -offset - 1)
    if text:find("%S") then
      table.insert(history.texts, text)
      table.insert(history.offsets, offset)
    end
  end
  return history
end

local function as_typed(text)
  return (text:gsub("%c", literal_key .. "%0"))
end

local function repeating_lines_as_typed(run, put_on_command_line, follow_up)
  return {
    desc = require("fzf-lua.config").get_action_helpstr(run),
    fn = function(rows, opts)
      if not rows[1] or not rows[1]:find("\n") then
        return run(rows, opts)
      end
      put_on_command_line({ as_typed(rows[1]) }, opts)
      vim.api.nvim_feedkeys(follow_up, "nt", false)
    end,
  }
end

local function choosing_actions(name)
  local actions = require("fzf-lua.actions")
  local run, edit = actions.ex_run_cr, actions.ex_run
  if name == "search_history" then
    run, edit = actions.search_cr, actions.search
  end
  return {
    ["enter"] = repeating_lines_as_typed(run, edit, "\r"),
    ["ctrl-e"] = repeating_lines_as_typed(edit, edit, ""),
  }
end

local function open(name, opts)
  local config, utils = require("fzf-lua.config"), require("fzf-lua.utils")
  opts = config.normalize_opts(vim.tbl_deep_extend("keep", opts or {}, { actions = choosing_actions(name) }), name)
  if not opts then
    return
  end
  local shown
  local delete = opts.actions["ctrl-x"]
  opts.actions["ctrl-x"] = vim.tbl_extend("force", delete, {
    header = "delete",
    desc = "delete",
    fn = function(rows, current)
      local offsets = vim.iter(rows):map(function(row)
        return shown.offsets[(tonumber(row) or -1) + 1]
      end):totable()
      delete.fn(offsets, current)
    end,
  })
  if utils.has(opts, "fzf", first_fzf_with_folded_entries) then
    opts.fzf_opts["--no-multi-line"] = true
  end
  require("fzf-lua.core").fzf_exec(function(_, write)
    vim.schedule(function()
      shown = read(kinds[name])
      write(shown.texts)
      write()
    end)
  end, opts)
end

function M.setup()
  local providers = require("fzf-lua.providers.nvim")
  for name in pairs(kinds) do
    providers[name] = function(opts)
      open(name, opts)
    end
  end
end

return M
