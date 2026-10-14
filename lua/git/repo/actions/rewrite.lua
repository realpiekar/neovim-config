local fail = require("git.repo.task").fail
local process = require("git.repo.process")
local names = require("git.repo.names")
local messages = require("git.repo.messages")
local refs = require("git.repo.refs")
local rewrite_plan = require("git.repo.rewrite_plan")
local losses = require("git.repo.losses")
local sections = require("git.repo.losses.sections")
local M = {}

function M.preview(repo, args)
  local plan = rewrite_plan.make(repo, args)
  local pushed, keepers = losses.of_rewriting(repo, plan)
  local hashes, chain_messages = {}, {}
  for index, commit in ipairs(plan.chain) do
    hashes[index] = commit.hash
    table.insert(chain_messages, 1, messages.tidy(commit.message))
  end
  return {
    branch = names.short(plan.ref), tip = plan.tip, hashes = hashes, message = table.concat(chain_messages, "\n\n"),
    pushed = #pushed.items, lines = sections.describe({ pushed, keepers }),
    keepers = vim.tbl_map(function(item)
      return item.text
    end, keepers.items),
  }
end

local function write_commit(repo, commit, parents, message, signing)
  local args = { "-c", "i18n.commitEncoding=UTF-8", "commit-tree", signing and "-S" or nil }
  args[#args + 1] = commit.tree
  for _, parent in ipairs(parents) do
    vim.list_extend(args, { "-p", parent })
  end
  local env = { GIT_AUTHOR_NAME = commit.author, GIT_AUTHOR_EMAIL = commit.email, GIT_AUTHOR_DATE = "@" .. commit.date }
  return process.line(process.must(process.act(repo, args, { input = message, env = env })))
end

local function move_branch(repo, ref, target, expected, reason)
  if process.act(repo, { "update-ref", "-m", reason, ref, target, expected }).code ~= 0 then
    fail(names.short(ref) .. " moved at the same moment. Nothing was changed.", "changed")
  end
end

local function write_copies(repo, plan, message)
  local newest, oldest = plan.chain[1], plan.chain[#plan.chain]
  local signing = process.line(process.run(repo.root, { "config", "--type=bool", "--get", "commit.gpgsign" })) == "true"
  local joined = { tree = newest.tree, author = oldest.author, email = oldest.email, date = oldest.date }
  local copies = { [newest.hash] = write_commit(repo, joined, oldest.parents, message .. "\n", signing) }
  for _, commit in ipairs(plan.followers) do
    local parents = vim.tbl_map(function(parent)
      return copies[parent] or parent
    end, commit.parents)
    copies[commit.hash] = write_commit(repo, commit, parents, commit.message, signing)
  end
  return copies
end

function M.rewrite(repo, args)
  local plan, message = rewrite_plan.make(repo, args), messages.tidy(args.message)
  local newest, count = plan.chain[1], #plan.chain
  if message == "" then
    fail("The message is empty.")
  elseif count == 1 and message == messages.tidy(newest.message) then
    return { unchanged = true, previous = plan.tip, tip = plan.tip, commit = newest.hash }
  end
  local copies = write_copies(repo, plan, message)
  local reason = count > 1 and "squash: " .. count .. " commits" or "reword: " .. newest.hash
  move_branch(repo, plan.ref, copies[plan.tip], plan.tip, reason)
  return { previous = plan.tip, tip = copies[plan.tip], commit = copies[newest.hash], count = count }
end

function M.undo(repo, args)
  local ref = names.branch_ref(args.branch)
  rewrite_plan.refuse_busy_branch(repo, ref)
  local target = refs.resolve(repo, args.target)
  move_branch(repo, ref, target, args.expected, "undo: back to " .. args.target)
  return {}
end

return M
