local fail = require("git.repo.task").fail
local M = {}

function M.without(text, prefix)
  return vim.startswith(text, prefix) and text:sub(#prefix + 1) or nil
end

function M.short(ref)
  return M.without(ref, "refs/heads/") or M.without(ref, "refs/remotes/") or M.without(ref, "refs/tags/") or ref
end

function M.problem(name)
  if not name or name == "" then
    return "The name is empty"
  elseif name:sub(1, 1) == "-" then
    return "A name cannot start with a dash"
  elseif name:find("[%c ~^:?*%[\\\127]") then
    return "A name cannot contain spaces or any of ~ ^ : ? * [ \\"
  elseif name:find("..", 1, true) or name:find("@{", 1, true) or name:find("//", 1, true) then
    return "A name cannot contain .. or @{ or //"
  elseif name:find("^/") or name:find("[/.]$") then
    return "A name cannot start with / or end with / or a dot"
  elseif ("/" .. name):find("/.", 1, true) then
    return "No part of a name can start with a dot"
  elseif (name .. "/"):find(".lock/", 1, true) then
    return "No part of a name can end with .lock"
  elseif name == "@" or name == "HEAD" then
    return "This name is reserved by Git"
  end
end

function M.valid(name)
  local problem = M.problem(name)
  if problem then
    fail(problem .. ".", "name")
  end
  return name
end

function M.plain(value, what)
  if type(value) ~= "string" or value == "" then
    fail("No " .. what .. " was given.")
  elseif value:sub(1, 1) == "-" then
    fail("A " .. what .. " cannot start with a dash: " .. value, "name")
  end
  return value
end

function M.branch_ref(name)
  return "refs/heads/" .. M.plain(name, "branch")
end

function M.tag_ref(name)
  return "refs/tags/" .. M.plain(name, "tag")
end

function M.split_remote(name, remotes)
  local found
  for _, remote in ipairs(remotes) do
    if vim.startswith(name, remote .. "/") and (not found or #remote > #found) then
      found = remote
    end
  end
  found = found or name:match("^[^/]+")
  return found, name:sub(#found + 2)
end

return M
