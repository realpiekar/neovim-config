local language, parser_file = arg[1], arg[2]
local query_files = vim.list_slice(arg, 3)
local report = { misfits = {}, checked = #query_files }

local function first_line(problem)
  return (tostring(problem):gsub("^[^\n]-%.lua:%d+: ", ""):match("^[^\n]*"):gsub(":$", ""))
end

local ok, loaded, reason = pcall(vim.treesitter.language.add, language, { path = parser_file })
if ok and loaded then
  for _, file in ipairs(query_files) do
    local fits, problem = pcall(vim.treesitter.query.parse, language, vim.fn.readblob(file))
    if not fits then
      table.insert(report.misfits, { file = file, reason = first_line(problem) })
    end
  end
else
  report.parser_problem = first_line(reason or loaded)
end
io.stdout:write(vim.json.encode(report))
