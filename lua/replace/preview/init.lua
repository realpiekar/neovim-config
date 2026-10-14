local api = vim.api
local comparison_tab = require("diff.comparison_tab")
local panels = require("diff.panel")
local rejected = require("replace.preview.rejected")
local report = require("replace.report")
local selection = require("editing.selection")

local M = {}

local side_names = { base = "before", target = "after" }
local opened_previews = 0

local Preview = {}
Preview.__index = Preview

function Preview:show_choice()
  for buf, shown in pairs(self.sides) do
    if api.nvim_buf_is_loaded(buf) then
      rejected.paint(buf, shown.file, shown.side)
    end
  end
  self.panel:show_choice()
end

function Preview:switch_entries(entries)
  self.plan:switch_files(vim.tbl_map(function(entry)
    return self.plan.by_path[entry.path]
  end, entries))
  self:show_choice()
end

function Preview:switch_edits(shown, indexes)
  if #indexes == 0 then
    report.warn("No change on this line")
    return
  end
  shown.file:switch(indexes)
  self:show_choice()
end

function Preview:switch_at_cursor(shown)
  local lnum, column = unpack(api.nvim_win_get_cursor(0))
  local under_cursor = shown.file:edit_at(shown.side, lnum - 1, column)
  self:switch_edits(shown, under_cursor and { under_cursor } or shown.file:edits_in_rows(shown.side, lnum - 1, lnum - 1))
end

function Preview:switch_selected(shown)
  local first, last = selection.lines()
  vim.cmd("normal! \27")
  self:switch_edits(shown, shown.file:edits_in_rows(shown.side, first - 1, last - 1))
end

function Preview:apply()
  local steps = self.plan:steps()
  if #steps == 0 then
    report.warn("Every change is rejected, q closes the preview")
    return
  end
  api.nvim_set_current_tabpage(self.panel.tab)
  comparison_tab.close()
  self.on_accept(steps)
end

function Preview:keys_in(shown)
  return {
    { "n", "x", function() self:switch_at_cursor(shown) end, "Reject or Bring Back Change" },
    { "x", "x", function() self:switch_selected(shown) end, "Reject or Bring Back Selected Changes" },
    { "n", "X", function() self:switch_entries({ shown.file.entry }) end, "Reject or Bring Back File" },
    { "n", "<C-s>", function() self:apply() end, "Apply Changes" },
    { "n", "g?", function() self.panel:show_help() end, "Show Available Keys" },
  }
end

function Preview:map_keys(buf, shown)
  for _, key in ipairs(self:keys_in(shown)) do
    vim.keymap.set(key[1], key[2], key[3], { buffer = buf, nowait = true, desc = key[4] })
  end
end

function Preview:forget_keys()
  for buf, shown in pairs(self.sides) do
    for _, key in ipairs(api.nvim_buf_is_loaded(buf) and self:keys_in(shown) or {}) do
      vim.keymap.del(key[1], key[2], { buffer = buf })
    end
  end
end

function Preview:on_side_opened(buf, entry, side)
  local shown = self.sides[buf] or { file = self.plan.by_path[entry.path], side = side_names[side] }
  if not self.sides[buf] then
    self.sides[buf] = shown
    self:map_keys(buf, shown)
  end
  rejected.paint(buf, shown.file, shown.side)
end

function M.open(plan, options)
  opened_previews = opened_previews + 1
  local preview = setmetatable({ plan = plan, on_accept = options.on_accept, sides = {} }, Preview)
  preview.panel = panels.open_texts({
    folder = options.folder, name = "replace-" .. opened_previews, title = options.title, entries = plan:entries(),
    names = { base = "Now", target = "After" }, footer = "x reject  ^S apply  g? help  q close",
    header = function()
      return { options.title, report.summary(plan:totals()) }
    end,
    read = function(side, path)
      return plan.by_path[path]:text_of(side)
    end,
    keys = {
      { "x", "Reject or bring back (X: whole file in the diff)", function(entries) preview:switch_entries(entries) end },
      { "<C-s>", "Apply the changes that are left", function() preview:apply() end },
    },
    on_side_opened = function(buf, entry, side)
      preview:on_side_opened(buf, entry, side)
    end,
  })
  api.nvim_create_autocmd("BufWipeout", {
    buffer = preview.panel.buf, once = true,
    callback = function()
      preview:forget_keys()
    end,
  })
end

return M
