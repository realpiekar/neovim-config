local api = vim.api
local git_changes = require("git.changes")
local registry = require("diff.registry")
local revision_buffer = require("diff.revision_buffer")
local file_change = require("diff.panel.file_change")
local M = {}

local symlink, submodule = "120000", "160000"

function M.release(panel)
  for buf in pairs(panel.retained) do
    revision_buffer.release(buf)
  end
  panel.retained = {}
end

local function retain(panel, buf, created, loaded)
  if not panel.retained[buf] then
    revision_buffer.retain(buf, created, loaded)
    panel.retained[buf] = true
  end
  if panel.closed then
    M.release(panel)
  end
end

function M.scratch_buffer(panel, key, lines)
  local buf = panel.scratch[key]
  local loaded = buf ~= nil and api.nvim_buf_is_loaded(buf)
  if not loaded then
    buf = api.nvim_create_buf(false, true)
    panel.scratch[key] = buf
    vim.bo[buf].bufhidden = "wipe"
    vim.bo[buf].endofline = false
  end
  if not vim.deep_equal(api.nvim_buf_get_lines(buf, 0, -1, false), lines) then
    vim.bo[buf].modifiable = true
    api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.bo[buf].modified = false
  end
  vim.bo[buf].modifiable = false
  retain(panel, buf, not loaded, loaded)
  return buf, loaded
end

local function checked_out_commit(dir, listed)
  local repo = git_changes.repo(dir)
  if not repo or repo.toplevel ~= dir then
    return listed
  end
  local head = git_changes.run(dir, { "rev-parse", "--verify", "--quiet", "HEAD" })
  return head.code == 0 and vim.trim(head.stdout) or "(unborn)"
end

local function placeholder_lines(entry, side, file)
  local mode = file_change.mode(entry, side)
  if not file_change.exists(entry, side) then
    return { "" }
  elseif mode == submodule then
    local listed = side == "base" and entry.old_oid or entry.oid
    return { "Subproject commit " .. (file and checked_out_commit(file, listed) or listed) }
  elseif not entry.added and vim.startswith(mode, "100") then
    return { "Binary file" }
  elseif mode == symlink and file then
    return vim.split(vim.uv.fs_readlink(file) or "", "\n", { plain = true })
  end
end

local function file_buffer(panel, file)
  local buf = vim.fn.bufadd(file)
  local loaded = api.nvim_buf_is_loaded(buf)
  vim.fn.bufload(buf)
  vim.bo[buf].buflisted = true
  retain(panel, buf, false, loaded)
  return buf, loaded
end

local function committed_buffer(panel, revision, path)
  local buf, created, loaded = revision_buffer.open(panel.origin, revision, path)
  vim.b[buf].repo_root = panel.origin.folder
  retain(panel, buf, created, loaded)
  return buf, loaded
end

function M.open(panel, entry, side)
  local revision, path = panel[side], registry.side_path(entry, side)
  local file = not revision and panel.origin.folder .. "/" .. path
  local lines = placeholder_lines(entry, side, file)
  local buf, loaded
  if lines then
    local key = table.concat({ revision or "", file_change.mode(entry, side), path }, "\0")
    buf, loaded = M.scratch_buffer(panel, key, lines)
  elseif file then
    buf, loaded = file_buffer(panel, file)
  else
    buf, loaded = committed_buffer(panel, revision, path)
  end
  registry.track_source(panel, entry, side, buf)
  if panel.on_side_opened then
    panel.on_side_opened(buf, entry, side)
  end
  return buf, loaded
end

return M
