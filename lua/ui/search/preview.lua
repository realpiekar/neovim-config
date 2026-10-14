local api = vim.api
local M = {}

local namespace = api.nvim_create_namespace("search_preview_matches")
local output_flags = { "--only-matching", "--color=never", "--no-filename" }

function M.words_command(query)
  local patterns = {}
  for word in query:gmatch("%S+") do
    word = word:gsub("^['^]", ""):gsub("[$']$", "")
    if word ~= "" and not vim.startswith(word, "!") then
      table.insert(patterns, "-e " .. vim.fn.shellescape(word))
    end
  end
  if #patterns > 0 then
    return "rg --column --line-number --smart-case --fixed-strings " .. table.concat(patterns, " ")
  end
end

local function grep_command(opts, query)
  local grep = require("fzf-lua.providers.grep")
  local pattern
  if opts.__ACT_TO == grep.grep then
    pattern = query
  elseif opts.__ACT_TO == grep.live_grep then
    pattern = opts.search
  end
  if not pattern or not opts._cmd then
    return
  end
  if opts.rg_glob then
    pattern = require("fzf-lua.make_entry").glob_parse(pattern, opts)
  end
  if pattern ~= "" then
    return opts._cmd .. " " .. vim.fn.shellescape(pattern)
  end
end

local function match_command(opts)
  local info = require("fzf-lua").get_info()
  if opts.find_matches then
    local arguments = opts.find_matches(info.query)
    return arguments and vim.list_extend({ "rg", "--line-number", "--column", unpack(output_flags) }, arguments)
  end
  local command = info.cmd == "blines" or info.cmd == "lines"
    and M.words_command(info.query or "") or grep_command(opts, info.query)
  return command and { "sh", "-c", ("%s %s -"):format(command, table.concat(output_flags, " ")) }
end

function M.parse_matches(output)
  local matches = {}
  for line, column, text in output:gmatch("(%d+):(%d+):([^\n]*)") do
    table.insert(matches, { line = tonumber(line), column = tonumber(column), text = text })
  end
  return matches
end

local function draw_matches(buf, matches, entry)
  for _, match in ipairs(matches) do
    local current = match.line == entry.line and match.column == (entry.col or match.column)
    api.nvim_buf_set_extmark(buf, namespace, match.line - 1, match.column - 1, {
      end_col = match.column - 1 + #match.text,
      hl_group = current and "CurSearch" or "Search",
      strict = false,
    })
  end
end

local function highlight_matches(previewer, entry)
  local buf = previewer.preview_bufnr
  api.nvim_buf_clear_namespace(buf, namespace, 0, -1)
  local job = (previewer.search_preview_job or 0) + 1
  previewer.search_preview_job = job
  local command = match_command(previewer.opts)
  if not command then
    return
  end
  if previewer.ns_previewer then
    api.nvim_buf_clear_namespace(buf, previewer.ns_previewer, 0, -1)
  end
  local tick = api.nvim_buf_get_changedtick(buf)
  local function up_to_date()
    return job == previewer.search_preview_job and api.nvim_buf_is_valid(buf)
      and api.nvim_buf_get_changedtick(buf) == tick
  end
  vim.system(
    command,
    { stdin = api.nvim_buf_get_lines(buf, 0, -1, false) },
    vim.schedule_wrap(function(result)
      if up_to_date() then
        draw_matches(buf, M.parse_matches(result.stdout), entry)
      end
    end)
  )
end

function M.setup()
  local Previewer = require("fzf-lua.previewer.builtin").buffer_or_file
  local set_cursor_hl = Previewer.set_cursor_hl
  function Previewer:set_cursor_hl(entry)
    set_cursor_hl(self, entry)
    highlight_matches(self, entry)
  end
end

return M
