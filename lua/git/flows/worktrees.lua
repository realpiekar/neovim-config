local names = require("git.flows.names")
local runner = require("git.flows.runner")
local popup = require("popup")
local words = require("text")
local M = {}

local function default_folder(window, branch)
  local root = window.repo.main_root or window.repo.root
  local suffix = (branch or "copy"):match("[^/]+$")
  return vim.fs.dirname(root) .. "/" .. vim.fs.basename(root):gsub("%.git$", "") .. "-" .. suffix
end

local function folder_problem(path)
  if path == "" then
    return "The folder is empty"
  elseif vim.uv.fs_stat(path) and (vim.fn.isdirectory(path) == 0 or #vim.fn.readdir(path) > 0) then
    return "This folder already exists"
  end
end

local function add_worktree(window, args, name)
  popup.prompt({
    title = "Folder for the worktree of " .. words.shorten(name, 40),
    default = default_folder(window, args.new_branch or args.branch),
    check = function(text)
      return folder_problem(vim.fs.normalize(text))
    end,
    submit = function(text)
      args.path = vim.fs.normalize(text)
      runner.act(window, "worktree_add", args, {
        doing = "Creating the worktree", failed = "Cannot create the worktree",
        done = function(result)
          return "Created " .. vim.fs.basename(result.path), {
            label = "Open",
            action = function()
              window:open_worktree(result.path)
            end,
          }
        end,
      })
    end,
  })
end

function M.new_worktree(window, target)
  local branch = target.kind == "branch" and target.item
  local free = branch and not branch.worktree and branch.name or nil
  local optional = not branch
  popup.prompt({
    title = "New worktree from " .. words.shorten(names.name_of(target), 40),
    label = free and "Branch. Keep this name to check it out there, or write a new one to start a new branch."
      or "Name of the new branch for this worktree." .. (optional and " Empty: no branch." or ""),
    default = free,
    check = function(name)
      if name == "" and optional or name == free then
        return
      end
      return names.problem_with(window, name, names.branch_named)
    end,
    submit = function(name)
      if name == free then
        add_worktree(window, { branch = name }, name)
      elseif name == "" then
        add_worktree(window, { start = names.revision_of(target) }, names.name_of(target))
      else
        add_worktree(window, { start = names.revision_of(target), new_branch = name }, name)
      end
    end,
  })
end

function M.remove_worktree(window, tree)
  runner.perform(window, "worktree_remove", { path = tree.path, expected = tree.hash }, {
    always_ask = true, question = "Remove the worktree " .. words.shorten(tree.name, 40) .. "?", verb = "Remove",
    doing = "Removing " .. tree.name, failed = "Cannot remove " .. tree.name,
    text = function(lines)
      local text = { "Deletes the folder " .. vim.fn.fnamemodify(tree.path, ":~") }
      if tree.branch then
        text[2] = "The branch " .. tree.branch .. " stays."
      end
      local ignored = lines.ignored or {}
      if #ignored > 0 then
        text[#text + 1] = ("Files ignored by Git go too (%d): %s"):format(#ignored, table.concat(vim.list_slice(ignored, 1, 5), ", "))
      end
      return text
    end,
    done = function()
      return "Removed the worktree " .. tree.name
    end,
  })
end

function M.lock_worktree(window, tree)
  popup.prompt({
    title = "Lock " .. tree.name, label = "Why, can be empty. A locked worktree cannot be removed.",
    submit = function(text)
      runner.act(window, "worktree_lock", { path = tree.path, reason = text }, {
        failed = "Cannot lock " .. tree.name,
        done = function()
          return "Locked " .. tree.name
        end,
      })
    end,
  })
end

function M.unlock_worktree(window, tree)
  runner.act(window, "worktree_unlock", { path = tree.path }, {
    failed = "Cannot unlock " .. tree.name,
    done = function()
      return "Unlocked " .. tree.name
    end,
  })
end

function M.prune_worktrees(window)
  runner.perform(window, "worktree_prune", {}, {
    question = "Forget missing worktrees and lose this work?", verb = "Prune", failed = "Cannot prune the worktrees",
    done = function(result)
      return "Forgot " .. words.plural(#result.removed, "missing worktree")
    end,
  })
end

return M
