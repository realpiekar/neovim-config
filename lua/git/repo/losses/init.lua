local process = require("git.repo.process")
local parse = require("git.repo.parse")
local names = require("git.repo.names")
local files = require("git.repo.files")
local messages = require("git.repo.messages")
local refs = require("git.repo.refs")
local status = require("git.repo.status")
local stashes = require("git.repo.stashes")
local worktrees = require("git.repo.worktrees")
local operation = require("git.repo.operation")
local conflicts = require("git.repo.conflicts")
local overwrites = require("git.repo.overwrites")
local push_target = require("git.repo.push_target")
local rewrite_plan = require("git.repo.rewrite_plan")
local sections = require("git.repo.losses.sections")
local M = {}

local function only_on_the_right(repo, range)
  local hashes = {}
  for hash in process.read(repo, { "rev-list", "--right-only", "--cherry-pick", range, "--" }):gmatch("%x+") do
    hashes[hash] = true
  end
  return hashes
end

local lost_by = {}

function lost_by.checkout(repo, args)
  local head = refs.head(repo)
  if head.ref or not head.hash then
    return {}
  end
  local target = refs.resolve(repo, args.ref)
  return { sections.lost_commits(repo, head.hash, { paths = { repo.root }, also = { target } }) }
end

lost_by.smart_checkout = lost_by.checkout

function lost_by.create_branch(repo, args)
  return args.checkout and lost_by.checkout(repo, { ref = args.start or "HEAD" }) or {}
end

local function commits_behind(repo, ref)
  return { sections.lost_commits(repo, refs.existing(repo, ref), { ref = ref }) }
end

function lost_by.delete_branch(repo, args)
  return commits_behind(repo, names.branch_ref(args.name))
end

function lost_by.delete_tag(repo, args)
  return commits_behind(repo, names.tag_ref(args.name))
end

function lost_by.delete_remote_branch(repo, args)
  return commits_behind(repo, "refs/remotes/" .. names.plain(args.name, "branch"))
end

function lost_by.rebase(repo, args)
  local onto = refs.resolve(repo, args.onto)
  local range = onto .. "..HEAD"
  local merges = sections.commit_items(repo, { "--merges", range })
  if #merges == 0 and process.line(process.run(repo.root, { "merge-base", onto, "HEAD" })) == onto then
    return {}
  end
  local unknown_there = {}
  for _, item in ipairs(sections.commit_items(repo, { range, "--not", "--remotes" })) do
    unknown_there[item.hash] = true
  end
  local pushed = vim.tbl_filter(function(item)
    return not unknown_there[item.hash]
  end, sections.commit_items(repo, { "--no-merges", range }))
  return {
    {
      items = merges, one = "merge is not copied, changes made in the merge itself are lost:",
      many = "merges are not copied, changes made in the merges themselves are lost:",
    },
    sections.copied_commits(pushed),
  }
end

local function mixed_reset(repo)
  local twice_changed = vim.tbl_filter(function(file)
    return file.staged and file.modified
  end, status.changes(repo.root))
  return { sections.lost_files(repo.root, twice_changed,
    "file with a staged version different from the one in the folder:",
    "files with a staged version different from the one in the folder:") }
end

local function hard_reset(repo, args)
  local head, target = refs.head(repo), refs.resolve(repo, args.target)
  local changed = vim.tbl_filter(function(file)
    return not file.untracked and not (file.submodule and not file.staged)
  end, status.changes(repo.root))
  local arriving = {}
  local listing = process.read(repo, {
    "diff-index", "--cached", "-z", "--name-only", "--no-renames", "--diff-filter=D", target, "--",
  })
  for path in parse.tokens(listing) do
    arriving[#arriving + 1] = path
  end
  local commits = sections.lost_commits(repo, head.hash, { ref = head.ref, paths = { repo.root }, also = { target } })
  local overwritten = vim.tbl_map(function(path)
    return { path = path, status = "?" }
  end, overwrites.untracked(repo.root, arriving))
  return {
    commits,
    sections.lost_files(repo.root, changed),
    sections.lost_files(repo.root, overwritten, "untracked file that would be overwritten:",
      "untracked files that would be overwritten:"),
  }
end

function lost_by.reset(repo, args)
  if args.mode == "soft" then
    return {}
  end
  return args.mode == "mixed" and mixed_reset(repo) or hard_reset(repo, args)
end

function lost_by.push(repo, args)
  local target = args.force and not args.tag and push_target.find(repo, args)
  if not target or not target.expected or target.other_name then
    return {}
  end
  local lost = sections.lost_commits(repo, target.expected, { ref = target.ref })
  local different = only_on_the_right(repo, target.hash .. "..." .. target.expected)
  local gone, rewritten = {}, {}
  for _, item in ipairs(lost.items) do
    table.insert(different[item.hash] and gone or rewritten, item)
  end
  local place = " on " .. target.name
  return {
    {
      items = gone, one = "commit" .. place .. " exists nowhere else:",
      many = "commits" .. place .. " exist nowhere else:",
    },
    {
      items = rewritten, one = "commit" .. place .. " is replaced by a copy with the same changes:",
      many = "commits" .. place .. " are replaced by copies with the same changes:",
    },
  }
end

function lost_by.stash_drop(repo, args)
  local stash = stashes.show(repo, names.plain(args.hash, "stash"))
  local section = sections.lost_files(repo.root, stash.files, "file in this stash:", "files in this stash:")
  for i, item in ipairs(section.items) do
    item.mark = stash.hash .. i
  end
  return { section }
end

local function submodule_clones(tree)
  local items = {}
  for name in vim.fs.dir(tree.git_dir .. "/modules") do
    items[#items + 1] = { mark = name, text = messages.readable(name) }
  end
  return {
    items = items, one = "submodule with its own local commits:", many = "submodules with their own local commits:",
  }
end

function lost_by.worktree_remove(repo, args)
  local tree = worktrees.find(repo, args.path)
  local lost = {}
  if tree.detached and tree.hash then
    lost[1] = sections.lost_commits(repo, tree.hash, { paths = { tree.path } })
  end
  if not tree.missing and not tree.bare then
    lost[#lost + 1] = sections.lost_files(tree.path, status.changes(tree.path))
    lost[#lost + 1] = submodule_clones(tree)
    lost.ignored = status.ignored_paths(tree.path)
  end
  return lost
end

function lost_by.worktree_prune(repo)
  local gone = vim.tbl_filter(function(tree)
    return tree.missing and not tree.locked
  end, worktrees.list(repo))
  local paths = vim.tbl_map(function(tree)
    return tree.path
  end, gone)
  local lost = {}
  for _, tree in ipairs(gone) do
    if tree.detached and tree.hash then
      lost[#lost + 1] = sections.lost_commits(repo, tree.hash, { paths = paths })
    end
  end
  return lost
end

function lost_by.mark_resolved(repo, args)
  local items = {}
  for _, path in ipairs(args.paths) do
    local full = repo.root .. "/" .. path
    if conflicts.has_markers(full) then
      items[#items + 1] = { mark = path .. files.stamp(full), text = messages.readable(path) }
    end
  end
  return { {
    items = items, one = "file still has conflict markers inside:", many = "files still have conflict markers inside:",
  } }
end

local function commits_made_during(repo, current, original)
  local made = only_on_the_right(repo, original .. "...HEAD")
  local lost = sections.lost_commits(repo, "HEAD", { paths = { repo.root }, ref = refs.head(repo).ref })
  return {
    items = vim.tbl_filter(function(item)
      return made[item.hash]
    end, lost.items),
    one = "commit made during this " .. current .. ":", many = "commits made during this " .. current .. ":",
  }
end

function lost_by.abort_operation(repo)
  local current = operation.current(repo)
  if not current or current == "bisect" then
    return {}
  end
  local edited = sections.lost_files(repo.root, conflicts.edited_since_stop(repo, current),
    "file you changed since it stopped:", "files you changed since it stopped:")
  local original = conflicts.original_head(repo, current)
  return original and { commits_made_during(repo, current, original), edited } or { edited }
end

local function pushed_commits(repo, plan)
  local args = vim.list_extend({ "rev-list", plan.tip, "--not", "--remotes" }, plan.excluded)
  local unknown_there = {}
  for hash in process.read(repo, vim.list_extend(args, { "--" })):gmatch("%x+") do
    unknown_there[hash] = true
  end
  local items = {}
  for _, commits in ipairs({ plan.chain, plan.followers }) do
    for _, commit in ipairs(commits) do
      if not unknown_there[commit.hash] then
        local time, subject = commit.date:match("^%d+"), commit.message:match("^[^\n]*")
        items[#items + 1] = sections.commit_item(commit.hash, commit.author, time, subject)
      end
    end
  end
  return items
end

local function keepers_of_old_commits(repo, plan)
  local oldest = plan.chain[#plan.chain].hash
  local listing = process.read(repo, {
    "for-each-ref", "--format=%(refname) %(objectname)", "--contains=" .. oldest, "refs/heads/", "refs/tags/",
  })
  local items = {}
  for ref, hash in listing:gmatch("(%S+) (%x+)") do
    if ref ~= plan.ref then
      items[#items + 1] = { mark = ref .. hash, text = names.short(ref) }
    end
  end
  return items
end

function M.of_rewriting(repo, plan)
  local pushed = sections.copied_commits(pushed_commits(repo, plan))
  local keepers = {
    items = keepers_of_old_commits(repo, plan), one = "other branch or tag keeps the old commits:",
    many = "other branches and tags keep the old commits:",
  }
  return pushed, keepers
end

function lost_by.rewrite(repo, args)
  return { M.of_rewriting(repo, rewrite_plan.make(repo, args)) }
end

function lost_by.commit_files(repo, args)
  local hash = args.amend and worktrees.find(repo, args.path).hash
  if not hash or process.read(repo, { "rev-list", "--max-count=1", hash, "--not", "--remotes", "--" }) ~= "" then
    return {}
  end
  return { sections.copied_commits(sections.commit_items(repo, { "--max-count=1", hash })) }
end

function M.of(repo, kind, args)
  return sections.describe(lost_by[kind] and lost_by[kind](repo, args) or {})
end

return M
