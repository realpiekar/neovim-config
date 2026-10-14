vim.opt.rtp:prepend(vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(vim.fs.abspath(arg[0])))))

local classify = require("navigation.usages.classify")
local disk = require("symbols.store.disk")
local ownership = require("navigation.usages.ownership")
local resolve = require("navigation.resolve")
local sources = require("navigation.syntax.source")

local budget_s, patience_s, most_kept_sources = 3, 0.3, 60

local function plain_source(root, path)
  local text = disk.read(root .. "/" .. path)
  return text and { lines = vim.split(text, "\n", { plain = true }), path = path }
end

local task = vim.json.decode(io.stdin:read("*l"))
vim.o.runtimepath = vim.o.runtimepath .. "," .. task.runtime_path
local context = resolve.new_context(task.root, { only_reads = true }, patience_s)
local owner_of = ownership.new(context, task.targets, budget_s)
for index, path in ipairs(task.paths) do
  local source = sources.of_file(task.root, path) or plain_source(task.root, path)
  local ok, usages = pcall(classify.usages, source or { lines = {}, path = path }, task, owner_of)
  io.stdout:write(vim.json.encode({ path = path, usages = ok and usages or {}, problem = not ok and usages or nil }), "\n")
  io.stdout:flush()
  if index % most_kept_sources == 0 then
    context:forget_sources()
  end
end
