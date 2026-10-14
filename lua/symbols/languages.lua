local M = {}

local by_extension = {
  py = "python", pyi = "python", swift = "swift", rs = "rust", go = "go",
  ts = "typescript", mts = "typescript", cts = "typescript", tsx = "tsx",
  js = "javascript", mjs = "javascript", cjs = "javascript", jsx = "javascript",
  scala = "scala", sc = "scala", sbt = "scala", lua = "lua", sh = "bash", bash = "bash", sql = "sql",
}

local by_interpreter = { bash = "bash", sh = "bash", zsh = "bash", python = "python", node = "javascript", lua = "lua" }

M.all = { "bash", "go", "javascript", "lua", "python", "rust", "scala", "sql", "swift", "tsx", "typescript" }

function M.of_path(path)
  local extension = path:match("%.([^./]+)$")
  return extension and by_extension[extension:lower()]
end

function M.may_be_script(path)
  return not path:find("%.[^/]*$")
end

function M.of_first_line(line)
  local command = line:match("^#!%s*(%S+)")
  if command and command:match("[^/]+$") == "env" then
    command = line:match("^#!%s*%S+%s+%-S%s+(%S+)") or line:match("^#!%s*%S+%s+(%S+)")
  end
  return command and by_interpreter[command:match("[^/]+$"):gsub("[%d.]+$", "")]
end

function M.of_file(path)
  local language = M.of_path(path)
  if language or not M.may_be_script(path) then
    return language
  end
  local file = io.open(path)
  local line = file and file:read(200)
  if file then
    file:close()
  end
  return line and M.of_first_line(line:match("^[^\r\n]*"))
end

return M
