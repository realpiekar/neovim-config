local M = {}

function M.read(path)
  local file = io.open(path, "rb")
  if file then
    local content = file:read("*a")
    file:close()
    return content
  end
end

function M.write(path, content)
  local file = assert(io.open(path, "wb"))
  file:write(content)
  file:close()
end

return M
