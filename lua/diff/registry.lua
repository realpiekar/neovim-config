local api = vim.api
local M = {}
local panels = {}
local panelless = {}
local sources = {}

function M.current_panel(tab)
  tab = tab or api.nvim_get_current_tabpage()
  for buf, panel in pairs(panels) do
    if not api.nvim_buf_is_valid(buf) then
      panels[buf] = nil
    elseif panel.tab == tab then
      return panel
    end
  end
end

function M.add_panelless(comparison)
  panelless[comparison.tab] = comparison
end

function M.remove_panelless(comparison)
  panelless[comparison.tab] = nil
end

function M.current_comparison(tab)
  return panelless[tab or api.nvim_get_current_tabpage()] or M.current_panel(tab)
end

function M.is_side(comparison, win)
  return win == comparison.left_win or win == comparison.right_win
end

function M.comparison_at(win)
  local comparison = M.current_comparison(api.nvim_win_get_tabpage(win))
  return comparison and M.is_side(comparison, win) and comparison or nil
end

function M.panels()
  return vim.tbl_values(panels)
end

function M.roots()
  local roots = {}
  for _, panel in pairs(panels) do
    if not panel.target then
      roots[panel.origin.folder] = panel.origin.id
    end
  end
  return roots
end

local function changed()
  if M.on_change then
    vim.schedule(M.on_change)
  end
end

function M.add(panel)
  panels[panel.buf] = panel
  changed()
end

function M.remove(panel)
  panels[panel.buf] = nil
  for buf, users in pairs(sources) do
    users[panel.buf] = nil
    sources[buf] = next(users) and users
  end
  changed()
end

function M.side_path(entry, side)
  return side == "base" and entry.oldpath or entry.path
end

function M.track_source(panel, entry, side, buf)
  sources[buf] = sources[buf] or {}
  sources[buf][panel.buf] = { side = side, path = M.side_path(entry, side) }
end

function M.listed_index(panel, buf)
  local source, name = (sources[buf] or {})[panel.buf], api.nvim_buf_get_name(buf)
  for index, entry in ipairs(panel.entries) do
    if source and M.side_path(entry, source.side) == source.path
      or not panel.target and name == panel.origin.folder .. "/" .. entry.path then
      return index
    end
  end
end

function M.blocks_in(panel, side, path)
  return vim.tbl_filter(function(block)
    return block[side].path == path
  end, panel.moved or {})
end

function M.block_at(panel, side, path, lnum)
  for _, block in ipairs(M.blocks_in(panel, side, path)) do
    if lnum >= block[side].lnum and lnum < block[side].lnum + block[side].count then
      return block
    end
  end
end

function M.moved_label(block, side)
  local other = side == "base" and "target" or "base"
  local place = block[other].path == block[side].path and "line " .. block[other].lnum
    or block[other].path .. ":" .. block[other].lnum
  return (side == "base" and "  → moved to " or "  ← moved from ") .. place
end

function M.moved_lines(tab)
  local panel = M.current_panel(tab)
  local entry = panel and panel.entries[panel.current_file]
  local lines = { old = {}, new = {}, blocks = {} }
  for name, side in pairs(entry and { old = "base", new = "target" } or {}) do
    for _, block in ipairs(M.blocks_in(panel, side, M.side_path(entry, side))) do
      table.insert(lines.blocks, block)
      for lnum = block[side].lnum, block[side].lnum + block[side].count - 1 do
        lines[name][lnum] = true
      end
    end
  end
  return lines.blocks[1] and lines or nil
end

function M.moved_label_at(buf, lnum)
  for id, source in pairs(sources[buf] or {}) do
    local block = panels[id] and M.block_at(panels[id], source.side, source.path, lnum)
    if block then
      return true, block[source.side].lnum == lnum and M.moved_label(block, source.side) or ""
    end
  end
end

return M
