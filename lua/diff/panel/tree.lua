local M = {}

local function joined_folder(folder)
  local names = { folder.name }
  while #folder.children == 1 and folder.children[1].children do
    folder = folder.children[1]
    names[#names + 1] = folder.name
  end
  return folder, names
end

local function folder_label(names)
  return table.concat(vim.tbl_map(function(name)
    return (vim.fn.strtrans(name):gsub("^ ", "\\ "))
  end, names), "/") .. "/"
end

local function old_label(entry)
  if not entry.oldpath then
    return ""
  end
  local old_folder, old_name = entry.oldpath:match("^(.-)([^/]*)$")
  return vim.fn.strtrans(old_folder == entry.path:match("^(.-)[^/]*$") and old_name or entry.oldpath) .. " → "
end

local function add_row(content, node, fold)
  node.lnum = #content.lines + 1
  content.lines[node.lnum] = node.guide .. node.label
  content.folds[node.lnum] = fold
  content.rows[node.lnum] = node
  content.nodes[node.path] = node
end

local function add_file(content, file, guide, depth)
  local entry, index = file.item, #content.file_lnums + 1
  local old = old_label(entry)
  local node = {
    path = entry.path, entry = entry, first = index, last = index,
    guide = guide, old = old, label = old .. vim.fn.strtrans(file.name),
  }
  add_row(content, node, tostring(depth))
  content.file_lnums[index] = node.lnum
end

local function add_totals(node, entries)
  node.added, node.removed, node.binary = 0, 0, false
  for index = node.first, node.last do
    local entry = entries[index]
    node.added = node.added + (entry.added or 0)
    node.removed = node.removed + (entry.removed or 0)
    node.binary = node.binary or not entry.added
  end
end

local function add_rows(content, children, prefix, depth)
  for place, child in ipairs(children) do
    local last = place == #children
    local guide = depth == 0 and "" or prefix .. (last and "└╴" or "├╴")
    if child.item then
      add_file(content, child, guide, depth)
    else
      local folder, names = joined_folder(child)
      local node = {
        path = folder.path, directory = true, first = #content.file_lnums + 1,
        guide = guide, label = folder_label(names),
      }
      add_row(content, node, ">" .. depth + 1)
      add_rows(content, folder.children, depth == 0 and "" or prefix .. (last and "  " or "│ "), depth + 1)
      node.last = #content.file_lnums
      add_totals(node, content.entries)
    end
  end
end

function M.header(source)
  if source.header then
    return vim.tbl_map(vim.fn.strtrans, source.header())
  elseif source.commit then
    local sha, summary = source.commit[1]:match("^(%S+) (.*)$")
    return { sha, vim.fn.strtrans(summary) }
  end
  local compared = vim.fn.strtrans(source.revision or "working tree")
  return { "Diff: " .. compared:gsub("(" .. ("%x"):rep(8) .. ")" .. ("%x"):rep(32), "%1") }
end

function M.build(source)
  local lines = M.header(source)
  local content = {
    entries = source.entries, lines = lines, header_lines = #lines, folds = {}, rows = {}, nodes = {}, file_lnums = {},
  }
  local root = require("git.tree").nest(source.entries, function(entry)
    return entry.path
  end)
  add_rows(content, root.children, "", 0)
  if #source.entries == 0 then
    lines[#lines + 1] = "No changes"
  end
  vim.list_extend(lines, { "", source.footer or "g? help  <CR> open/fold  q close" })
  for lnum = 1, #lines do
    content.folds[lnum] = content.folds[lnum] or "0"
  end
  return content
end

return M
