local chunks = require("git.chunks")
local tree = require("git.tree")
local words = require("text")
local M = {}

local folder_icon = "\u{e5ff}"
local boxes = { on = "\u{f0132}", off = "\u{f0131}", mixed = "\u{f0375}" }
local folded_group = 200
local status_groups = {
  A = "ChangeAdd", D = "ChangeDelete", ["?"] = "ChangeUntracked", U = "GitWindowConflicts",
}

local function folders_first(left, right)
  for i = 1, math.min(#left, #right) do
    if (i < #left) ~= (i < #right) then
      return i < #left
    elseif left[i] ~= right[i] then
      return left[i] < right[i]
    end
  end
  return #left < #right
end

local function sorted(files)
  local parts, result = {}, {}
  for index, file in ipairs(files) do
    result[index], parts[file] = file, vim.split(file.path, "/", { plain = true })
  end
  table.sort(result, function(a, b)
    return folders_first(parts[a], parts[b])
  end)
  return result
end

local function file_marks(file)
  local row = file.binary and { { "Bin", "GitWindowMuted" } } or chunks.counts(file.added, file.removed)
  row[#row + 1] = { "  " .. file.status .. " ", status_groups[file.status] or "ChangeModify" }
  return row
end

local function file_icon(path)
  local icon, group = require("nvim-web-devicons").get_icon(vim.fs.basename(path), nil, { default = true })
  return { icon .. " ", group }
end

local function old_name(file)
  if not file.old_path then
    return ""
  end
  local same_folder = vim.fs.dirname(file.old_path) == vim.fs.dirname(file.path)
  return words.clean(same_folder and vim.fs.basename(file.old_path) or file.old_path) .. " → "
end

function M.box(state, target)
  if not state then
    return { "  " }
  end
  return { boxes[state] .. " ", state == "off" and "GitWindowMuted" or "GitWindowCheck", target, "GitWindowCheckHover" }
end

local function files_in(node, found)
  found = found or {}
  found[#found + 1] = node.item
  for _, child in ipairs(node.children or {}) do
    files_in(child, found)
  end
  return found
end

local function check_box(opts, files)
  return opts.state_of and M.box(opts.state_of(files), { check = files }) or { "" }
end

local function file_row(opts, guide, node)
  local file = node.item
  local row = tree.line(opts.width, {
    guide, check_box(opts, { file }), file_icon(file.path), { old_name(file), "GitWindowMuted" },
    { words.clean(node.name), file.status == "D" and "GitWindowMuted" or "GitWindowSubject" },
  }, file_marks(file))
  row.key, row.files, row.target = file.path, { file }, { kind = "file", item = file }
  return row
end

local function join_single_folders(node)
  local names = { node.name }
  while #node.children == 1 and node.children[1].children do
    node = node.children[1]
    names[#names + 1] = node.name
  end
  return node, table.concat(names, "/")
end

local function folder_row(opts, guide, node, name)
  local key, files = opts.prefix .. node.path, files_in(node)
  local open = opts.folds[key] ~= false
  local hidden = open and {} or { { words.plural(#files, "file") .. " ", "GitWindowMuted" } }
  local row = tree.line(opts.width, {
    guide, check_box(opts, files), { folder_icon .. " ", "Directory" }, { words.clean(name), "Directory" },
  }, hidden)
  row.key, row.files, row.target = key, files, { kind = "path", path = node.path }
  row.fold, row.open = key, open
  return row
end

local function add_rows(rows, opts, node, guides, depth)
  for index, child in ipairs(node.children) do
    local last = index == #node.children
    local branch = depth == 0 and "" or guides .. (last and "└╴" or "├╴")
    local guide = { opts.indent .. branch, "ReviewTreeGuide" }
    local row, folder, name
    if child.item then
      row = file_row(opts, guide, child)
    else
      folder, name = join_single_folders(child)
      row = folder_row(opts, guide, folder, name)
    end
    row.depth = depth
    rows[#rows + 1] = row
    if row.open then
      add_rows(rows, opts, folder, depth == 0 and "" or guides .. (last and "  " or "│ "), depth + 1)
    end
  end
end

local function file_rows(files, opts)
  local rows = {}
  local root = tree.nest(sorted(files), function(file)
    return (file.path:gsub("/$", ""))
  end)
  add_rows(rows, opts, root, "", 0)
  return rows
end

function M.rows(files, width, folds)
  return file_rows(files, { width = width, folds = folds, prefix = "files/", indent = " " })
end

local function group_row(opts, title, files)
  local key = "group/" .. title
  local open = opts.folds[key]
  if open == nil then
    open = #files <= folded_group
  end
  local row = tree.line(opts.width, {
    { " " }, check_box(opts, files), { title, "GitWindowSection" },
  }, { { words.plural(#files, "file") .. " ", "GitWindowMuted" } })
  row.key, row.depth, row.files, row.target = key, -1, files, { kind = "group" }
  row.fold, row.open = key, open
  return row
end

local function group_rows(title, files, opts)
  if #files == 0 then
    return {}
  end
  local header = group_row(opts, title, files)
  return vim.list_extend({ header }, header.open and file_rows(files, opts) or {})
end

function M.choices(files, width, folds, state_of)
  local tracked, untracked = {}, {}
  for _, file in ipairs(files) do
    table.insert(file.untracked and untracked or tracked, file)
  end
  local opts = { width = width, folds = folds, state_of = state_of, prefix = "files/", indent = " " }
  if #untracked == 0 then
    return file_rows(files, opts)
  end
  opts.indent = "   "
  local rows = group_rows("Changes", tracked, opts)
  opts.prefix = "files/?/"
  return vim.list_extend(rows, group_rows("Not tracked", untracked, opts))
end

function M.summary(files, title)
  local added, removed = 0, 0
  for _, file in ipairs(files) do
    added = added + (file.added or 0)
    removed = removed + (file.removed or 0)
  end
  local row = { { (title or " " .. words.plural(#files, "file")) .. "  ", "GitWindowTool" } }
  return vim.list_extend(row, chunks.counts(added, removed))
end

return M
