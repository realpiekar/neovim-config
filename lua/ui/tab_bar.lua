local api, fn = vim.api, vim.fn
local words = require("text")
local buffer_names = require("ui.buffer_names")
local M = {}
local longest_name = 40

function M.visible(labels, active, width)
  local first, final, used = active, active, labels[active].width
  local grown = true
  while grown do
    grown = false
    if labels[final + 1] and used + labels[final + 1].width <= width then
      final = final + 1
      used, grown = used + labels[final].width, true
    end
    if labels[first - 1] and used + labels[first - 1].width <= width then
      first = first - 1
      used, grown = used + labels[first].width, true
    end
  end
  return first, final
end

local function windows(tab)
  local number = api.nvim_tabpage_get_number(tab)
  local wins = { api.nvim_tabpage_get_win(tab), fn.win_getid(fn.tabpagewinnr(number, "#"), number) }
  return vim.tbl_filter(function(win)
    return win ~= 0 and api.nvim_win_get_config(win).relative == ""
  end, vim.list_extend(wins, api.nvim_tabpage_list_wins(tab)))
end

local function find_buffer(tab, matches)
  for _, win in ipairs(windows(tab)) do
    local buf = api.nvim_win_get_buf(win)
    if matches(buf, api.nvim_buf_get_name(buf)) then
      return buf
    end
  end
end

local function outside(root)
  local cwd = fn.getcwd(-1, -1)
  return root and cwd ~= root and not vim.startswith(cwd, root .. "/")
end

local function with_place(name, root)
  return outside(root) and name .. " · " .. vim.fs.basename(root) or name
end

local function diff_name(tab, buf)
  local title, subtitle = unpack(api.nvim_buf_get_lines(buf, 0, 2, false))
  title = title or ""
  local revision = title:match("^Diff: (.*)$")
  local name = vim.b[buf].tab_title
  if not name and revision then
    name = revision == "working tree" and "Changes" or "Diff " .. buffer_names.short_hashes(revision)
  elseif not name then
    name = buffer_names.short_hashes(title) .. " " .. (subtitle or "")
  end
  local panel = require("diff.registry").current_panel(tab)
  return with_place(words.fit(name, longest_name), panel and panel.origin.folder)
end

local function describe(tab)
  if vim.t[tab].tab_title then
    return { name = words.fit(vim.t[tab].tab_title, longest_name) }
  end
  local panel = find_buffer(tab, function(buf)
    return vim.bo[buf].filetype == "change-list"
  end)
  if panel then
    return { name = diff_name(tab, panel) }
  end
  local number = api.nvim_tabpage_get_number(tab)
  local dir = fn.getcwd(-1, number)
  local root = fn.haslocaldir(-1, number) == 1 and dir or nil
  local file = find_buffer(tab, function(buf, name)
    return name ~= "" and (vim.bo[buf].buftype == "" or vim.startswith(name, "changes://") or vim.b[buf].markdown_source)
  end)
  if file then
    file = vim.b[file].markdown_source or file
    local shown = buffer_names.revision(file) or { path = api.nvim_buf_get_name(file) }
    return { path = shown.path, version = shown.version, root = root, modified = vim.bo[file].modified }
  end
  local special = find_buffer(tab, function(buf)
    return buffer_names.special(buf) ~= nil
  end)
  return { name = special and buffer_names.special(special) or vim.fs.basename(dir) .. "/" }
end

local function tail(path, depth)
  local parts = vim.split(path, "/", { plain = true, trimempty = true })
  return table.concat(parts, "/", math.max(1, #parts - depth + 1)), depth >= #parts
end

local function file_name(item, items)
  local depth = 0
  local name, whole, clash
  repeat
    depth = depth + 1
    name, whole = tail(item.path, depth)
    clash = vim.iter(items):any(function(other)
      return other.path and other.path ~= item.path and tail(other.path, depth) == name
    end)
  until not clash or whole
  name = words.shorten(name, longest_name)
  return with_place(item.version and name .. " @ " .. item.version or name, item.root)
end

function M.names()
  local items = vim.tbl_map(describe, api.nvim_list_tabpages())
  return vim.tbl_map(function(item)
    local name = item.path and file_name(item, items) or item.name
    return { text = words.clean(name), modified = item.modified }
  end, items)
end

function M.render()
  local labels, total, active = {}, 0, fn.tabpagenr()
  for index, name in ipairs(M.names()) do
    labels[index] = {
      width = words.width(name.text) + 4,
      text = ("%%#%s#%%%dT %s %%%dX%s %%X"):format(
        index == active and "TabLineSel" or "TabLine", index, name.text:gsub("%%", "%%%%"), index, name.modified and "●" or "×"
      ),
    }
    total = total + labels[index].width
  end
  local width = vim.o.columns
  local first, final = M.visible(labels, active, total <= width and width or width - 6)
  local parts = {}
  if first > 1 then
    parts[1] = ("%%#TabLine#%%%dT ‹ "):format(first - 1)
  end
  for index = first, final do
    parts[#parts + 1] = labels[index].text
  end
  if final < #labels then
    parts[#parts + 1] = ("%%#TabLine#%%%dT › "):format(final + 1)
  end
  return table.concat(parts) .. "%#TabLineFill#%T"
end

return M
