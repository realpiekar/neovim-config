local marker = require("ui.todo.marker")
local search = require("ui.todo.search")

local M = {}

local history_file = vim.fn.stdpath("state") .. "/todo_history"
local late_keys = vim.api.nvim_create_namespace("todo_late_keys")
local typing_pause_ms, longest_drop_ms = 500, 1500

function M.row_format()
  local utils = require("fzf-lua.utils")
  local path_color, line_color = utils.ansi_codes.magenta, utils.ansi_codes.green
  local prefixes = {}
  for _, kind in ipairs(marker.kinds) do
    prefixes[kind] = utils.ansi_from_hl(marker.group(kind), ("%-6s"):format(kind)) .. utils.nbsp
  end
  return function(found)
    local text = found.text:gsub("%c", " "):gsub(utils.nbsp, " ")
    local path, line = path_color(found.path), line_color(tostring(found.line))
    return ("%s%s:%s:%d: %s"):format(prefixes[found.kind], path, line, found.column, text)
  end
end

local function kind_before_text(row)
  local row_parts = "^(%u+) *" .. require("fzf-lua.utils").nbsp .. "(.-:%d+:%d+:)(.*)$"
  local kind, place, text = row:match(row_parts)
  return kind and place .. vim.trim(kind .. text) or row
end

local function markers_highlighted_in_preview()
  return {
    search = search.pattern,
    _cmd = "rg --column --line-number",
    __ACT_TO = require("fzf-lua.providers.grep").live_grep,
  }
end

local function drop_keys_until_typing_stops()
  local last_key = vim.uv.now()
  local deadline = last_key + longest_drop_ms
  vim.on_key(function()
    last_key = vim.uv.now()
    return ""
  end, late_keys)
  local function check()
    local now = vim.uv.now()
    if now < deadline and now - last_key < typing_pause_ms then
      vim.defer_fn(check, 50)
    else
      vim.on_key(nil, late_keys)
    end
  end
  check()
end

local function close_with_message(directory, problem)
  require("fzf-lua").hide()
  drop_keys_until_typing_stops()
  vim.defer_fn(function()
    if problem then
      vim.notify(problem, vim.log.levels.ERROR)
    else
      vim.notify("No REVIEW, FIXME or TODO comments in " .. vim.fn.fnamemodify(directory, ":~"))
    end
  end, 10)
end

local function new_list(directory)
  local list = { open = false, complete = false }
  local function stop_search() end

  function list.add_rows(_, write)
    if not list.open then
      write()
      return
    end
    local cancel = search.start(directory, M.row_format(), function(rows, problem)
      write(rows)
      write()
      list.complete = #rows > 0
      if not list.complete then
        close_with_message(directory, problem)
      end
    end)
    stop_search = function()
      cancel()
      write()
    end
  end

  function list.on_create()
    stop_search()
    list.open = true
  end

  function list.on_close()
    stop_search()
    list.open = false
  end

  return list
end

function M.open()
  local directory = vim.fn.getcwd()
  local list = new_list(directory)
  vim.fn.mkdir(vim.fs.dirname(history_file), "p")
  require("fzf-lua").fzf_exec(list.add_rows, vim.tbl_extend("error", markers_highlighted_in_preview(), {
    cwd = directory,
    previewer = "builtin",
    winopts = { title = " TODO / REVIEW Comments ", on_create = list.on_create, on_close = list.on_close },
    actions = vim.deepcopy(require("fzf-lua.config").globals.actions.files),
    kept_row = kind_before_text,
    _resume_reload = function()
      return not list.complete
    end,
    fzf_opts = {
      ["--multi"] = true,
      ["--tiebreak"] = "index",
      ["--delimiter"] = "[:" .. require("fzf-lua.utils").nbsp .. "]",
      ["--with-nth"] = "1,2,3,5..",
      ["--history"] = history_file,
    },
  }))
end

return M
