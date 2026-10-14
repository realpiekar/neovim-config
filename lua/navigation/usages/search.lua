local background_nvim = require("background_nvim")
local time_slices = require("time_slices")

local M = {}

local classifier = vim.api.nvim_get_runtime_file("scripts/navigation/classify_usages.lua", false)[1]
local most_workers, files_per_worker = 4, 12

local function list_command(text)
  return {
    "rg", "--no-config", "--files-with-matches", "--null", "--word-regexp", "--fixed-strings", "--hidden", "--glob=!.git",
    "--no-messages", "--color=never", "--max-filesize=10M", "--regexp", text, "./",
  }
end

local function paths_in(output)
  local paths = {}
  for path in output:gmatch("%./([^%z]+)%z") do
    table.insert(paths, path)
  end
  table.sort(paths)
  return paths
end

local function dealt(paths)
  local hands = {}
  local count = math.min(most_workers, math.ceil(#paths / files_per_worker))
  for index, path in ipairs(paths) do
    local hand = (index - 1) % count + 1
    hands[hand] = hands[hand] or {}
    table.insert(hands[hand], path)
  end
  return hands
end

local function problem_in(result, name)
  if result.signal ~= 0 then
    return ("%s stopped with signal %d"):format(name, result.signal)
  elseif result.code ~= 0 and result.stderr ~= "" then
    return ("%s failed: %s"):format(name, vim.split(vim.trim(result.stderr), "\n")[1])
  end
end

local Search = {}
Search.__index = Search

function Search:run(command, opts, on_exit)
  opts = vim.tbl_extend("error", { cwd = self.target.root }, opts)
  local started, process = pcall(vim.system, command, opts, vim.schedule_wrap(function(result)
    if not self.stopped then
      on_exit(result)
    end
  end))
  if started then
    table.insert(self.processes, process)
  else
    vim.schedule(function()
      on_exit({ code = 1, signal = 0, stdout = "", stderr = process })
    end)
  end
end

local function decode_lines(text)
  local files = {}
  for line in text:gmatch("[^\n]+") do
    table.insert(files, vim.json.decode(line))
    time_slices.pause()
  end
  return files
end

function Search:read_answers()
  if self.is_reading or self.stopped then
    return
  end
  local text = table.concat(self.unread)
  self.unread = {}
  if text == "" and self.running == 0 then
    self.stopped = true
    return self.on_end(self.problem)
  elseif text == "" then
    return
  end
  self.is_reading = true
  self.reading = time_slices.run(function()
    return decode_lines(text)
  end, function(files)
    self.is_reading = false
    for _, file in ipairs(files) do
      self.problem = self.problem or file.problem
    end
    self.on_files(files)
    vim.schedule(function()
      self:read_answers()
    end)
  end)
end

function Search:answer_reader()
  local rest = ""
  return function(_, data)
    local whole, part = (rest .. (data or "")):match("^(.*\n)(.*)$")
    rest = part or rest .. (data or "")
    if whole then
      table.insert(self.unread, whole)
      vim.schedule(function()
        self:read_answers()
      end)
    end
  end
end

function Search:classify(paths)
  local hands = dealt(paths)
  self.running, self.total = #hands, #paths
  for _, hand in ipairs(hands) do
    local task = vim.tbl_extend("error", { paths = hand, runtime_path = vim.o.runtimepath }, self.target)
    local command = background_nvim.command({ "--clean", "--headless", "-l", classifier })
    self:run(command, { stdin = vim.json.encode(task) .. "\n", stdout = self:answer_reader() }, function(result)
      self.problem = self.problem or problem_in(result, "Reading the files")
      self.running = self.running - 1
      self:read_answers()
    end)
  end
  self:read_answers()
end

function Search:stop()
  self.stopped = true
  if self.reading then
    self.reading.stop()
  end
  for _, process in ipairs(self.processes) do
    if not process:is_closing() then
      process:kill("sigterm")
    end
  end
end

function M.start(target, on_files, on_end)
  local search = setmetatable({
    target = target, on_files = on_files, on_end = on_end, processes = {}, unread = {}, running = 0, total = 0,
  }, Search)
  search:run(list_command(target.text), {}, function(result)
    search.problem = problem_in(result, "ripgrep")
    search:classify(paths_in(result.stdout))
  end)
  return search
end

return M
