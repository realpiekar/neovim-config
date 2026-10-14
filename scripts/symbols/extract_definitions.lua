local config_root = vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(vim.fs.abspath(arg[0]))))
vim.opt.rtp:prepend(config_root)

local disk = require("symbols.store.disk")
local content = require("symbols.build.content")
local extract = require("symbols.build.extract")
local kinds = require("symbols.kinds")
local languages = require("symbols.languages")
local rows = require("symbols.rows")
local segments = require("symbols.build.segments")

local function is_in_test_module(language, definition)
  return language == "rust" and definition.container:find("^tests?%f[%z.]") ~= nil
end

local function add_file(sections, root, path)
  local language = languages.of_file(root .. "/" .. path)
  local source = language and disk.read(root .. "/" .. path)
  if not source or content.is_generated(source) then
    return
  end
  local is_test_file = content.is_test(path)
  local ok, definitions = pcall(extract.definitions, source, language)
  for _, definition in ipairs(ok and definitions or {}) do
    local section = kinds.section(definition.kind, is_test_file or is_in_test_module(language, definition))
    segments.add(sections, section, rows.format(definition, path))
  end
end

local function reply(value)
  assert(io.stdout:write(vim.json.encode(value), "\n"))
  io.stdout:flush()
end

vim.o.runtimepath = config_root .. "," .. arg[2]
for line in io.stdin:lines() do
  local sections = segments.empty()
  for index, path in ipairs(vim.json.decode(line)) do
    reply(index)
    add_file(sections, arg[1], path)
  end
  reply(segments.write(arg[3], sections))
end
