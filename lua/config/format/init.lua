local edits = require("config.format.edits")
local prettier = require("config.format.prettier")
local selection = require("editing.selection")

local api = vim.api
local M = {}

local running = {}

local function notify(message, level)
  vim.notify(require("text").fit(message, vim.o.columns - 12), level)
end

local function file_name(buf)
  local name = api.nvim_buf_get_name(buf)
  if name == "" or vim.bo[buf].buftype ~= "" then
    return vim.fs.joinpath(vim.fn.getcwd(), "unnamed.md")
  end
  return name
end

local function gets_final_newline(buf)
  local options = vim.bo[buf]
  return not options.endofline and options.fixendofline and not options.binary
end

local function apply(job, output)
  local text, stripped = output:gsub("\n$", "")
  if not text:find("%S") and table.concat(job.lines):find("%S") then
    return notify("prettier returned no text", vim.log.levels.ERROR)
  end
  local changes, reaches_end = edits.between(job.lines, vim.split(text, "\n", { plain = true }), job.range)
  if stripped > 0 and reaches_end and gets_final_newline(job.buf) then
    table.insert(changes, edits.mark_modified(job.lines))
  end
  vim.lsp.util.apply_text_edits(changes, job.buf, "utf-8")
end

local function finish(job, result)
  if running[job.buf] ~= job then
    return
  end
  running[job.buf] = nil
  if not api.nvim_buf_is_loaded(job.buf) then
    return
  elseif result.code ~= 0 or result.signal ~= 0 then
    notify("prettier: " .. prettier.failure_message(result), vim.log.levels.ERROR)
  elseif api.nvim_buf_get_changedtick(job.buf) ~= job.changedtick then
    notify("Not formatted: the buffer has changed in the meantime", vim.log.levels.WARN)
  else
    apply(job, (result.stdout:gsub("\r\n", "\n")))
  end
end

local function stop(buf)
  local job = running[buf]
  running[buf] = nil
  if job and not job.process:is_closing() then
    job.process:kill("sigterm")
  end
end

local function start(buf, range)
  local job = {
    buf = buf, range = range,
    lines = api.nvim_buf_get_lines(buf, 0, -1, false), changedtick = api.nvim_buf_get_changedtick(buf),
  }
  local file = file_name(buf)
  local directory = vim.fs.dirname(file)
  local program = prettier.find_program(directory)
  local ok, process = pcall(vim.system, { program, "--stdin-filepath", file }, {
    cwd = prettier.find_root(directory),
    stdin = table.concat(job.lines, "\n") .. (vim.bo[buf].endofline and "\n" or ""),
  }, vim.schedule_wrap(function(result)
    finish(job, result)
  end))
  if ok then
    job.process, running[buf] = process, job
  elseif vim.fn.executable(program) == 0 then
    notify("prettier is not installed", vim.log.levels.ERROR)
  else
    notify("prettier: " .. (process:match("E%u+: .*") or process), vim.log.levels.ERROR)
  end
end

local function format(range)
  local buf = api.nvim_get_current_buf()
  local filetype = vim.bo[buf].filetype
  if filetype ~= "markdown" then
    notify("No formatter for " .. (filetype == "" and "a file of unknown type" or filetype), vim.log.levels.WARN)
  elseif not vim.bo[buf].modifiable then
    notify("Buffer is not modifiable", vim.log.levels.WARN)
  else
    stop(buf)
    start(buf, range)
  end
end

function M.setup()
  vim.keymap.set({ "n", "x" }, "<leader>cf", function()
    format(selection.is_active() and { selection.lines() } or nil)
  end, { desc = "Format" })
  api.nvim_create_user_command("Format", function(args)
    format(args.range > 0 and { args.line1, args.line2 } or nil)
  end, { range = true })
end

return M
