local uv = vim.uv
local task = require("git.repo.task")
local process = require("git.repo.process")
local names = require("git.repo.names")
local refs = require("git.repo.refs")
local log = require("git.repo.log")
local operation = require("git.repo.operation")
local stashes = require("git.repo.stashes")
local status = require("git.repo.status")
local worktrees = require("git.repo.worktrees")
local push_target = require("git.repo.push_target")
local losses = require("git.repo.losses")
local actions = require("git.repo.actions")
local rewrite = require("git.repo.actions.rewrite")
local M = {}
local Repo = {}
Repo.__index = Repo

local acting = 0

M.name_error = names.problem

function Repo:refs(cb)
  return task.start(function()
    return refs.read(self)
  end, cb)
end

function Repo:head(cb)
  return task.start(function()
    return vim.tbl_extend("error", refs.head(self), { operation = operation.current(self) })
  end, cb)
end

function Repo:quick_overview(cb)
  return task.start(function()
    return worktrees.quick_overview(self)
  end, cb)
end

function Repo:worktrees(cb)
  return task.start(function()
    return worktrees.overview(self)
  end, cb)
end

function Repo:log(filter, on_commits, cb)
  return task.start(function()
    return log.stream(self, filter or {}, on_commits)
  end, cb)
end

function Repo:commit(hash, cb)
  return task.start(function()
    return log.commit(self, names.plain(hash, "commit"))
  end, cb)
end

function Repo:commit_details(hash, cb)
  return task.start(function()
    return log.details(self, names.plain(hash, "commit"))
  end, cb)
end

function Repo:branches_with(hash, cb)
  return task.start(function()
    return log.branches_with(self, names.plain(hash, "commit"))
  end, cb)
end

function Repo:resolve(text, cb)
  return task.start(function()
    return (refs.resolve(self, text))
  end, cb)
end

function Repo:merge_base(one, other, cb)
  return task.start(function()
    return log.merge_base(self, names.plain(one, "commit"), names.plain(other, "commit"))
  end, cb)
end

function Repo:stash_show(hash, cb)
  return task.start(function()
    return stashes.show(self, names.plain(hash, "stash"))
  end, cb)
end

function Repo:changes(path, cb)
  return task.start(function()
    return status.changes(path)
  end, cb)
end

function Repo:signature(cb)
  return task.start(function()
    return worktrees.signature(self)
  end, cb)
end

function Repo:push_target(args, cb)
  return task.start(function()
    return push_target.compare(self, args)
  end, cb)
end

function Repo:losses(kind, args, cb)
  return task.start(function()
    if not actions.kinds[kind] then
      task.fail("There is no action called " .. tostring(kind) .. ".")
    end
    return losses.of(self, kind, args or {})
  end, cb)
end

function Repo:rewrite_plan(args, cb)
  return task.start(function()
    return rewrite.preview(self, args)
  end, cb)
end

for kind in pairs(actions.kinds) do
  Repo[kind] = function(self, args, cb)
    acting = acting + 1
    task.start(function()
      return actions.run(self, kind, args or {})
    end, function(...)
      acting = acting - 1
      cb(...)
    end)
  end
end

function M.is_acting()
  return acting > 0
end

local function main_root(repo)
  if repo.git_dir == repo.common_dir and repo.root and not repo.bare then
    return repo.root
  elseif vim.fs.basename(repo.common_dir) == ".git" then
    return vim.fs.dirname(repo.common_dir)
  end
  return process.line(process.run(repo.common_dir, { "rev-parse", "--show-toplevel" }))
end

local function read_places(dir)
  local results = process.gather({
    process.command(dir, { "rev-parse", "--absolute-git-dir" }),
    process.command(dir, { "rev-parse", "--path-format=absolute", "--git-common-dir" }),
    process.command(dir, { "rev-parse", "--is-bare-repository" }),
    process.command(dir, { "rev-parse", "--show-toplevel" }),
  })
  process.output(results[1])
  return {
    git_dir = process.line(results[1]), common_dir = process.line(results[2]), root = process.line(results[4]),
    bare = process.line(results[3]) == "true",
  }
end

function M.open(dir, cb)
  return task.start(function()
    local stat = uv.fs_stat(dir)
    dir = stat and stat.type ~= "directory" and vim.fs.dirname(dir) or dir
    process.read_version(dir)
    local repo = setmetatable(read_places(dir), Repo)
    repo.main_root = main_root(repo)
    repo.root = repo.root or repo.bare and repo.git_dir or repo.main_root
    return repo
  end, cb)
end

return M
