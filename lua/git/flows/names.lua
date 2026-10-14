local git_repo = require("git.repo")
local words = require("text")
local M = {}

function M.current(window)
  return window.refs.head.branch or "HEAD"
end

function M.name_of(target)
  return target.item.name or target.item.hash:sub(1, 8)
end

function M.revision_of(target)
  return target.item.ref or target.item.hash
end

function M.hashes_of(target)
  return vim.tbl_map(function(commit)
    return commit.hash
  end, target.items or { target.item })
end

function M.quoted(name)
  return "'" .. words.shorten(name, 30) .. "'"
end

local function named(entries, name)
  return vim.iter(entries):find(function(entry)
    return entry.name == name
  end)
end

function M.branch_named(window, name)
  return named(window.refs.locals, name)
end

function M.tag_named(window, name)
  return named(window.refs.tags, name)
end

function M.problem_with(window, name, find)
  return git_repo.name_error(name) or find(window, name) and "There is already one called " .. name or nil
end

return M
