local uv = vim.uv
local big_files = require("big_files")
local encoding = require("replace.document.encoding")

local M = {}

local permission_bits = tonumber("7777", 8)

function M.read_bytes(path)
  local file = io.open(path, "rb")
  local bytes = file and file:read("*a")
  if file then
    file:close()
  end
  return bytes
end

function M.read(path)
  local stat = uv.fs_stat(path)
  if not stat then
    return nil, "deleted"
  elseif stat.size > big_files.max_bytes then
    return nil, "too big"
  elseif not uv.fs_access(path, "W") then
    return nil, "read-only"
  end
  local bytes = M.read_bytes(path)
  if not bytes then
    return nil, "not readable"
  end
  local text, format = encoding.decode(bytes)
  if not text then
    return nil, format
  elseif big_files.has_long_line(text) then
    return nil, "too big"
  end
  return { path = path, text = text, format = format, stat = stat, is_plain = text == bytes }
end

local function write_all(descriptor, bytes)
  local written = 0
  while written < #bytes do
    written = written + assert(uv.fs_write(descriptor, bytes:sub(written + 1), written))
  end
end

local function keep_owner(descriptor, stat)
  local own = assert(uv.fs_fstat(descriptor))
  if own.uid ~= stat.uid or own.gid ~= stat.gid then
    uv.fs_fchown(descriptor, stat.uid, stat.gid)
  end
end

local function fill(descriptor, bytes, stat)
  write_all(descriptor, bytes)
  keep_owner(descriptor, stat)
  assert(uv.fs_fchmod(descriptor, bit.band(stat.mode, permission_bits)))
  assert(uv.fs_fsync(descriptor))
end

function M.write(document, text)
  local bytes = encoding.encode(text, document.format)
  local descriptor, temporary = uv.fs_mkstemp(vim.fs.dirname(document.path) .. "/.replace-XXXXXX")
  if not descriptor then
    return temporary
  end
  local ok, problem = pcall(fill, descriptor, bytes, document.stat)
  uv.fs_close(descriptor)
  if ok then
    ok, problem = uv.fs_rename(temporary, document.path)
  end
  if not ok then
    uv.fs_unlink(temporary)
    return problem
  end
end

return M
