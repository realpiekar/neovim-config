local files = require("symbols.build.files")
local M = {}

local extractor = vim.api.nvim_get_runtime_file("scripts/symbols/extract_definitions.lua", false)[1]
local longest_parse_ms, batch_files, batch_bytes = 15000, 100, 1500 * 1000

local function batches(stale)
  local all, batch, size = {}, {}, 0
  for path, stamp in vim.spairs(stale) do
    table.insert(batch, path)
    size = size + files.size(stamp)
    if #batch == batch_files or size > batch_bytes then
      table.insert(all, batch)
      batch, size = {}, 0
    end
  end
  if batch[1] then
    table.insert(all, batch)
  end
  return all
end

local function without(batch, position)
  local rest = vim.list_slice(batch, 1, position - 1)
  return vim.list_extend(rest, batch, position + 1)
end

local function on_line(pool, worker, line)
  local answer = vim.json.decode(line)
  worker.last_answer_ms = vim.uv.now()
  if type(answer) == "number" then
    worker.position = answer
  else
    pool.on_batch(answer, vim.list_extend(worker.skipped, worker.batch))
    worker.batch = nil
    pool.assign(worker)
  end
end

local function lines_reader(handle)
  local rest = ""
  return vim.schedule_wrap(function(_, data)
    local lines = vim.split(rest .. (data or ""), "\n", { plain = true })
    rest = table.remove(lines)
    vim.iter(lines):each(handle)
  end)
end

local function recover(pool, worker)
  if worker.batch then
    assert(worker.position, "The indexing process does not start")
    table.insert(worker.skipped, worker.batch[worker.position])
    pool.retry(without(worker.batch, worker.position), worker.skipped)
  end
end

local function start_worker(pool, batch, skipped)
  local worker = { last_answer_ms = vim.uv.now(), batch = batch, skipped = skipped }
  local command = { vim.v.progpath, "--clean", "--headless", "-l", extractor, pool.root, vim.o.runtimepath, pool.directory }
  pool.running[worker] = true
  worker.process = vim.system(command, {
    stdin = true,
    stdout = lines_reader(function(line)
      on_line(pool, worker, line)
    end),
  }, vim.schedule_wrap(function()
    vim.schedule(function()
      pool.running[worker] = nil
      recover(pool, worker)
    end)
  end))
  worker.process:write(vim.json.encode(batch) .. "\n")
end

local function stop_stuck_workers(pool)
  for worker in pairs(pool.running) do
    if worker.batch and vim.uv.now() - worker.last_answer_ms > longest_parse_ms then
      worker.last_answer_ms = vim.uv.now()
      worker.process:kill("sigkill")
    end
  end
end

function M.run(root, directory, stale, workers, on_batch)
  local waiting = batches(stale)
  local pool = { root = root, directory = directory, running = {}, on_batch = on_batch }

  function pool.assign(worker)
    worker.batch, worker.position, worker.skipped = table.remove(waiting, 1), 1, {}
    worker.process:write(worker.batch and vim.json.encode(worker.batch) .. "\n" or nil)
  end

  function pool.retry(batch, skipped)
    start_worker(pool, batch, skipped)
  end

  for _ = 1, math.min(workers, #waiting) do
    start_worker(pool, table.remove(waiting, 1), {})
  end
  while next(pool.running) do
    vim.wait(1000, function()
      return next(pool.running) == nil
    end, 5)
    stop_stuck_workers(pool)
  end
end

return M
