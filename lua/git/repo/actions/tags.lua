local fail = require("git.repo.task").fail
local process = require("git.repo.process")
local names = require("git.repo.names")
local refs = require("git.repo.refs")
local M = {}

function M.create(repo, args)
  local name, target = names.valid(args.name), args.target or "HEAD"
  local revision = vim.startswith(target, "refs/") and refs.resolve(repo, target) or names.plain(target, "revision")
  local message = args.message and args.message ~= "" and { "--annotate", "--message=" .. args.message } or {}
  process.must(process.act(repo, vim.list_extend(vim.list_extend({ "tag" }, message), { name, revision })))
  return { tag = name }
end

function M.delete(repo, args)
  local ref = names.tag_ref(args.name)
  local object = process.line(process.run(repo.root, { "rev-parse", "--quiet", "--verify", ref }))
  if not object then
    fail("The tag " .. args.name .. " does not exist any more.", "changed")
  elseif refs.hash_of(repo, object) ~= args.expected then
    fail("The tag " .. args.name .. " moved at the same moment. It was not deleted.", "changed")
  end
  process.must(process.act(repo, { "update-ref", "-d", ref, object }), "changed")
  return { hash = object }
end

return M
