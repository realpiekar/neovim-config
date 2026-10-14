local task = require("git.repo.task")
local process = require("git.repo.process")
local parse = require("git.repo.parse")
local plain = require("git.repo.names").plain
local M = {}

local batch_pause = 10

local function moment(option, value, clock)
  if type(value) == "number" then
    return (option == "--since=" and "--max-age=" or "--min-age=") .. value
  end
  return option .. value .. (value:find("^%d%d%d%d%-%d%d?%-%d%d?$") and " " .. clock or "")
end

local function log_command(filter)
  local args = { "log", "-z", "--date-order", "--format=" .. parse.log_format, "--regexp-ignore-case", "--fixed-strings" }
  local function add(value, option)
    if value and value ~= "" then
      args[#args + 1] = option
    end
  end
  add(filter.limit, "--max-count=" .. (filter.limit or 0) + 1)
  add(filter.skip, "--skip=" .. (filter.skip or 0))
  add(filter.text, "--grep=" .. (filter.text or ""))
  add(filter.user, "--author=" .. (filter.user or ""))
  add(filter.since, filter.since and moment("--since=", filter.since, "00:00:00"))
  add(filter.until_, filter.until_ and moment("--until=", filter.until_, "23:59:59"))
  add(filter.path, "--parents")
  for _, ref in ipairs(filter.refs or {}) do
    args[#args + 1] = plain(ref, "revision")
  end
  if not filter.refs or #filter.refs == 0 then
    vim.list_extend(args, { "--exclude=refs/*", "--all", "--branches", "--remotes", "--tags" })
  end
  args[#args + 1] = "--"
  add(filter.path, filter.path)
  return args
end

function M.stream(repo, filter, on_commits)
  local limit = filter.limit or math.huge
  local next_chunk = process.stream(process.command(repo.root, log_command(filter)))
  local count, batch, rest = 0, {}, ""
  local chunk, result
  local function add(commit)
    count = count + 1
    if count <= limit then
      batch[#batch + 1] = commit
    end
  end
  repeat
    chunk, result = next_chunk()
    rest = rest .. chunk
    rest = rest:sub(parse.log(rest, add))
    if #batch > 0 then
      local commits = batch
      batch = {}
      task.report(function()
        on_commits(commits)
      end)
      task.pause(batch_pause)
    end
  until result
  process.output(result)
  return { count = math.min(count, limit), more = count > limit }
end

local function show_command(hash)
  return {
    "show", "-z", "--raw", "--numstat", "--find-renames", "--diff-merges=first-parent", "--format=" .. parse.commit_format,
    hash .. "^{commit}", "--",
  }
end

local function containing_command(hash)
  return { "for-each-ref", "--contains=" .. hash, "--format=" .. parse.containing_format, "refs/heads", "refs/remotes" }
end

function M.details(repo, hash)
  return parse.commit(process.read(repo, show_command(hash)))
end

function M.branches_with(repo, hash)
  return parse.containing(process.read(repo, containing_command(hash)))
end

function M.commit(repo, hash)
  local results = process.gather({
    process.command(repo.root, show_command(hash)), process.command(repo.root, containing_command(hash)),
  })
  local commit = parse.commit(process.output(results[1]))
  commit.branches = parse.containing(process.output(results[2]))
  return commit
end

function M.merge_base(repo, one, other)
  return process.line(process.run(repo.root, { "merge-base", one, other }))
end

function M.distance(repo, base, tip)
  return parse.distance(process.read(repo, { "rev-list", "--left-right", "--count", base .. "..." .. tip }))
end

return M
