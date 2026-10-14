local names = require("git.flows.names")
local runner = require("git.flows.runner")
local popup = require("popup")
local words = require("text")
local M = {}

local function files_in_the_way(problem)
  local files = {}
  for file in problem:gmatch("\n[ \t]+([^\n]+)") do
    files[#files + 1] = "  " .. file
  end
  if #files == 0 then
    return vim.split(problem, "\n")
  end
  return { "It would overwrite the changes you have not committed in:", unpack(files) }
end

local function smart_checkout(window, args, name, problem)
  runner.offer({
    title = "Your changes are in the way of " .. words.shorten(name, 40),
    text = vim.list_extend(files_in_the_way(problem), { "", "Smart Checkout puts them aside, switches, and brings them back." }),
    verb = "Smart Checkout", preferred = true,
    action = function()
      runner.act(window, "smart_checkout", args, {
        doing = "Switching to " .. name, failed = "Smart Checkout did not work", question = "Leave these commits behind?",
        verb = "Checkout",
        done = function()
          return "Now on " .. name .. ", with your changes"
        end,
      })
    end,
  })
end

function M.checkout(window, ref, name)
  local args = { ref = ref }
  runner.perform(window, "checkout", args, {
    doing = "Switching to " .. name, failed = "Cannot check out " .. name, question = "Leave these commits behind?", verb = "Checkout",
    done = function(result)
      return "Now on " .. (result.branch or name)
    end,
    on = {
      local_changes = function(problem)
        smart_checkout(window, args, name, problem)
      end,
    },
  })
end

local function create_branch(window, args)
  runner.perform(window, "create_branch", args, {
    doing = "Creating " .. args.name, failed = "Cannot create " .. args.name, question = "Leave these commits behind?",
    verb = "Create Branch",
    done = function()
      return (args.checkout and "Now on the new branch " or "Created ") .. args.name
    end,
    on = {
      local_changes = function(problem)
        runner.offer({
          title = "Your changes are in the way",
          text = vim.list_extend(files_in_the_way(problem), { "", "The branch can be created without switching to it." }),
          verb = "Create Only", preferred = true,
          action = function()
            create_branch(window, { name = args.name, start = args.start })
          end,
        })
      end,
    },
  })
end

function M.new_branch(window, start, name)
  popup.prompt({
    title = "New branch from " .. words.shorten(name, 40),
    label = "Name. The new branch is checked out at once.",
    default = "",
    check = function(text)
      return names.problem_with(window, text, names.branch_named)
    end,
    submit = function(text)
      create_branch(window, { name = text, start = start, checkout = true })
    end,
  })
end

function M.rename_branch(window, branch)
  local old = branch.name
  popup.prompt({
    title = "Rename " .. words.shorten(old, 40), label = "New name", default = old,
    check = function(name)
      return name ~= old and names.problem_with(window, name, names.branch_named) or nil
    end,
    submit = function(name)
      if name == old then
        return
      end
      runner.act(window, "rename_branch", { name = old, new_name = name, expected = branch.hash }, {
        failed = "Cannot rename " .. old,
        done = function()
          return "Renamed " .. old .. " to " .. name
        end,
      })
    end,
  })
end

function M.new_tag(window, target)
  popup.prompt({
    title = "New tag on " .. names.name_of(target), label = "Name",
    check = function(name)
      return names.problem_with(window, name, names.tag_named)
    end,
    submit = function(name)
      runner.act(window, "create_tag", { name = name, target = target.item.hash }, {
        failed = "Cannot create the tag",
        done = function()
          return "Created the tag " .. name
        end,
      })
    end,
  })
end

local function restore(window, kind, args)
  return {
    label = "Restore",
    action = function()
      runner.act(window, kind, args, {
        failed = "Cannot restore " .. args.name,
        done = function()
          return "Restored " .. args.name
        end,
      })
    end,
  }
end

function M.delete_branch(window, branch)
  runner.perform(window, "delete_branch", { name = branch.name, expected = branch.hash }, {
    question = "Delete " .. words.shorten(branch.name, 40) .. " and lose this work?", verb = "Delete",
    failed = "Cannot delete " .. branch.name,
    done = function(result)
      return ("Deleted %s, it was at %s"):format(branch.name, result.hash:sub(1, 8)),
        restore(window, "create_branch", { name = branch.name, start = result.hash, settings = result.settings })
    end,
  })
end

function M.delete_tag(window, tag)
  runner.perform(window, "delete_tag", { name = tag.name, expected = tag.hash }, {
    question = "Delete the tag " .. tag.name .. " and lose this work?", verb = "Delete",
    failed = "Cannot delete " .. tag.name,
    done = function(result)
      return ("Deleted the tag %s, it was at %s"):format(tag.name, tag.hash:sub(1, 8)),
        restore(window, "create_tag", { name = tag.name, target = result.hash })
    end,
  })
end

return M
