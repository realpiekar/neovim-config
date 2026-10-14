local M = {}

local folder = vim.fn.stdpath("state")
local switches_file = folder .. "/text_search.json"
local history_file = folder .. "/grep_history"
local most_queries = 1000

local function read_lines(path)
  return vim.uv.fs_stat(path) and vim.fn.readfile(path) or {}
end

function M.switches()
  local ok, saved = pcall(vim.json.decode, table.concat(read_lines(switches_file)))
  saved = ok and type(saved) == "table" and saved or {}
  return { case = saved.case == true, word = saved.word == true, regex = saved.regex == true }
end

function M.save_switch(name, value)
  local switches = M.switches()
  switches[name] = value
  vim.fn.mkdir(folder, "p")
  vim.fn.writefile({ vim.json.encode(switches) }, switches_file)
end

function M.queries()
  return read_lines(history_file)
end

function M.add_query(query)
  if query == "" then
    return
  end
  local others = vim.tbl_filter(function(older)
    return older ~= query
  end, M.queries())
  local oldest_kept = math.max(1, #others - most_queries + 2)
  local kept = vim.list_slice(others, oldest_kept)
  vim.fn.mkdir(folder, "p")
  vim.fn.writefile(vim.list_extend(kept, { query }), history_file)
end

return M
