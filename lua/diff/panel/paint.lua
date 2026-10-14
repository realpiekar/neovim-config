local api = vim.api
local chunks = require("git.chunks")
local review = require("diff.review")
local file_change = require("diff.panel.file_change")
local M = { folder_icon = "\u{e5ff} " }

local ns = api.nvim_create_namespace("change_list")
local kind_groups = {
  A = "ChangeAdd", D = "ChangeDelete", M = "ChangeModify",
  R = "ChangeModify", C = "ChangeModify", ["?"] = "ChangeUntracked",
}

function M.counts(added, removed, binary)
  local row = chunks.counts(added, removed)
  if binary then
    row[#row + 1] = { (#row > 0 and " " or "") .. "Bin", "Comment" }
  end
  return row
end

local function mark(panel, lnum, col, options)
  api.nvim_buf_set_extmark(panel.buf, ns, lnum - 1, col, options)
end

local function paint_line(panel, lnum, from, group)
  mark(panel, lnum, from, { end_row = lnum, end_col = 0, hl_group = group })
end

local function paint_text(panel, lnum, from, text, group)
  mark(panel, lnum, from, { end_col = from + #text, hl_group = group })
end

local function annotate(panel, lnum, col, icon, right)
  if icon then
    mark(panel, lnum, col, { virt_text = { icon }, virt_text_pos = "inline" })
  end
  mark(panel, lnum, col, { virt_text = right, virt_text_pos = "right_align" })
  local text = api.nvim_buf_get_lines(panel.buf, lnum - 1, lnum, false)[1]
  panel.widest = math.max(panel.widest, api.nvim_strwidth(text) + chunks.width({ icon }) + chunks.width(right))
end

local function paint_header(panel)
  paint_line(panel, api.nvim_buf_line_count(panel.buf), 0, "Comment")
  if panel.header then
    paint_line(panel, 1, 0, "Title")
    paint_text(panel, 2, 0, api.nvim_buf_get_lines(panel.buf, 1, 2, false)[1], "Comment")
  elseif panel.commit then
    paint_line(panel, 1, 0, "Identifier")
    paint_line(panel, 2, 0, "Title")
  end
  local reviewed = review.load_reviewed(panel)
  if panel.origin.repo and #panel.entries > 0 then
    annotate(panel, 1, 0, nil, {
      { ("%d/%d reviewed"):format(reviewed, #panel.entries), reviewed > 0 and "ChangeAdd" or "Comment" },
    })
  end
end

local function name_group(entry, kind, staged, done)
  if entry.choice and entry.choice.kept == 0 then
    return "ReviewRejected"
  elseif staged and not done then
    return "ChangeStagedName"
  end
  return (done or kind == "D") and "Comment" or nil
end

local function state_chunk(entry, kind, staged)
  local choice = entry.choice
  if choice and choice.kept == 0 then
    return { "✗", "ChangeDelete" }
  elseif choice and choice.kept < choice.total then
    return { choice.kept .. "/" .. choice.total, "ChangeModify" }
  end
  return { kind, staged and kind_groups[kind]:gsub("^Change", "ChangeStaged") or kind_groups[kind] }
end

local function paint_file(panel, node)
  local entry, start, done = node.entry, #node.guide, panel.reviewed[node.first]
  local kind = file_change.kind(entry, panel.target ~= nil)
  local staged = not panel.target and file_change.is_staged(entry)
  if node.old ~= "" then
    paint_text(panel, node.lnum, start, node.old, "Comment")
  end
  local group = name_group(entry, kind, staged, done)
  if group then
    paint_text(panel, node.lnum, start + #node.old, node.label:sub(#node.old + 1), group)
  end
  local right = M.counts(entry.added, entry.removed, not entry.added)
  local state, state_group = unpack(state_chunk(entry, kind, staged))
  vim.list_extend(right, {
    { (#right > 0 and "  " or "") .. state, state_group },
    { done and " ✓" or "  ", "ChangeAdd" },
  })
  local devicons = require("nvim-web-devicons")
  local icon, icon_group = devicons.get_icon(vim.fs.basename(entry.path), nil, { default = true })
  annotate(panel, node.lnum, start, { icon .. " ", icon_group }, right)
end

function M.paint(panel)
  api.nvim_buf_clear_namespace(panel.buf, ns, 0, -1)
  panel.widest = 0
  paint_header(panel)
  for lnum, node in pairs(panel.rows) do
    if node.guide ~= "" then
      paint_text(panel, lnum, 0, node.guide, "ReviewTreeGuide")
    end
    if node.directory then
      paint_line(panel, lnum, #node.guide, "Directory")
      annotate(panel, lnum, #node.guide, { M.folder_icon, "Directory" }, {})
    else
      paint_file(panel, node)
    end
  end
end

return M
