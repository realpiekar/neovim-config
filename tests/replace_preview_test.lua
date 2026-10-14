local api = vim.api
local apply = require("replace.apply")
local editor = require("editor")
local helpers = require("helpers")
local preview = require("replace.preview")
local review = require("diff.review")
local registry = require("diff.registry")
local samples = require("replace_samples")

require("config.options")
local press = editor.press

local tests = {}

local function open_preview(folder, query, replacement)
  local accepted
  local plan = samples.plan(folder, query, replacement)
  preview.open(plan, {
    folder = folder, title = query .. " → " .. replacement,
    on_accept = function(steps)
      accepted = steps
    end,
  })
  return plan, function()
    press("<C-s>")
    return accepted and helpers.await(function(done)
      apply.start(accepted, done)
    end)
  end
end

local function shown_rows()
  local panel = registry.current_panel()
  return vim.list_slice(api.nvim_buf_get_lines(panel.buf, 0, -1, false), 1, 2)
end

local function go_to(panel, path)
  api.nvim_win_set_cursor(panel.panel_win, { panel.nodes[path].lnum, 0 })
  api.nvim_set_current_win(panel.panel_win)
end

local function open_file(panel, path)
  go_to(panel, path)
  press("<CR>")
  editor.wait_for("diff of " .. path, function()
    return panel.shown.entry and panel.shown.entry.path == path and api.nvim_get_current_win() == panel.right_win
  end)
end

local function project()
  return samples.project({
    ["a.txt"] = "old one\r\nold two old\r\n", ["b.txt"] = "old", ["run.sh"] = "old żółw\n", ["sub/c.txt"] = "old\nlast old",
  })
end

local function texts(folder)
  return vim.iter({ "a.txt", "b.txt", "run.sh", "sub/c.txt" }):map(function(name)
    return samples.read_bytes(folder .. "/" .. name)
  end):totable()
end

local untouched = { "old one\r\nold two old\r\n", "old", "old żółw\n", "old\nlast old" }

tests["a rejected change and a rejected file stay as they were, the rest is written"] = function()
  local folder = project()
  vim.uv.fs_chmod(folder .. "/run.sh", tonumber("755", 8))
  local _, accept = open_preview(folder, "old", "$1 ŁÓŚ\\&%/")
  local panel = registry.current_panel()
  helpers.equal({ "old → $1 ŁÓŚ\\&%/", "7 changes in 4 files" }, shown_rows())
  helpers.equal({ "Only changes from Git can be marked as reviewed" }, editor.with_messages(review.toggle_reviewed))
  helpers.equal(untouched, texts(folder))
  open_file(panel, "a.txt")
  press("2G$x")
  go_to(panel, "b.txt")
  press("x")
  helpers.equal("5 changes in 3 files, 2 rejected", shown_rows()[2])
  local result = accept()
  helpers.equal({
    "$1 ŁÓŚ\\&%/ one\r\n$1 ŁÓŚ\\&%/ two old\r\n", "old", "$1 ŁÓŚ\\&%/ żółw\n", "$1 ŁÓŚ\\&%/\nlast $1 ŁÓŚ\\&%/",
  }, texts(folder))
  helpers.equal({ 5, 3, {} }, { result.changes, result.files, result.left_out })
  helpers.equal(tonumber("755", 8), vim.uv.fs_stat(folder .. "/run.sh").mode % 4096)
  helpers.equal(nil, registry.current_panel())
  editor.close_everything()
end

tests["a rejected change is brought back by the same key, in the list and in both sides"] = function()
  local plan = open_preview(project(), "old", "new")
  local panel = registry.current_panel()
  go_to(panel, "sub/")
  press("x")
  helpers.equal({ 0, "5 changes in 3 files, 2 rejected" }, { plan.by_path["sub/c.txt"].entry.choice.kept, shown_rows()[2] })
  press("x")
  helpers.equal("7 changes in 4 files", shown_rows()[2])
  open_file(panel, "a.txt")
  press("ggVGx")
  helpers.equal("4 changes in 3 files, 3 rejected", shown_rows()[2])
  press("ggx")
  helpers.equal("5 changes in 4 files, 2 rejected", shown_rows()[2])
  press("X")
  helpers.equal("4 changes in 3 files, 3 rejected", shown_rows()[2])
  press("X")
  helpers.equal("7 changes in 4 files", shown_rows()[2])
  editor.close_everything()
end

local function help_shown_by_key()
  local win = api.nvim_get_current_win()
  press("g?")
  local help = api.nvim_get_current_win()
  local shown = help ~= win and vim.iter(api.nvim_list_wins()):any(function(other)
    local text = table.concat(api.nvim_buf_get_lines(api.nvim_win_get_buf(other), 0, -1, false), "\n")
    return text:find("Reject or bring back (X: whole file in the diff)", 1, true) ~= nil
  end)
  press("<Esc>")
  helpers.equal(win, api.nvim_get_current_win())
  return shown
end

tests["the help opens in the list and in both sides"] = function()
  local columns = vim.o.columns
  vim.o.columns = 200
  open_preview(project(), "old", "new")
  local panel = registry.current_panel()
  open_file(panel, "a.txt")
  for _, win in ipairs({ panel.panel_win, panel.left_win, panel.right_win }) do
    api.nvim_set_current_win(win)
    helpers.equal(true, help_shown_by_key())
  end
  press("q")
  editor.close_everything()
  vim.o.columns = columns
end

tests["a side that stays open after the preview loses its keys"] = function()
  open_preview(project(), "old", "new")
  local panel = registry.current_panel()
  open_file(panel, "a.txt")
  local buf = api.nvim_get_current_buf()
  local function keys()
    local mapped = vim.list_extend(api.nvim_buf_get_keymap(buf, "n"), api.nvim_buf_get_keymap(buf, "x"))
    return vim.iter(mapped):map(function(key) return key.mode .. key.lhs end):totable()
  end
  assert(vim.list_contains(keys(), "nx"), "the side has no keys")
  vim.cmd("tab split | tabprevious")
  press("q")
  helpers.equal({ nil, {}, buf }, { registry.current_panel(), keys(), api.nvim_get_current_buf() })
  editor.close_everything()
end

tests["closing the preview writes nothing and applying nothing keeps it open"] = function()
  local folder = project()
  local _, accept = open_preview(folder, "old", "new")
  local panel = registry.current_panel()
  api.nvim_set_current_win(panel.panel_win)
  for _, path in ipairs({ "a.txt", "b.txt", "run.sh", "sub/" }) do
    go_to(panel, path)
    press("x")
  end
  local messages = editor.with_messages(function()
    helpers.equal(nil, accept())
  end)
  helpers.equal({ "Every change is rejected, q closes the preview" }, messages)
  press("q")
  helpers.equal({ nil, untouched }, { registry.current_panel(), texts(folder) })
  editor.close_everything()
end

tests["what changed since the preview is left alone and named"] = function()
  local folder = project()
  vim.cmd.edit(folder .. "/b.txt")
  local _, accept = open_preview(folder, "old", "new")
  samples.write_bytes(folder .. "/a.txt", "old and mine\r\n")
  vim.uv.fs_unlink(folder .. "/sub/c.txt")
  api.nvim_buf_set_lines(vim.fn.bufnr(folder .. "/b.txt"), 0, 0, false, { "mine" })
  local result = accept()
  helpers.equal({
    { path = "a.txt", reason = "changed in the meantime" }, { path = "b.txt", reason = "changed in the meantime" },
    { path = "sub/c.txt", reason = "deleted" },
  }, result.left_out)
  helpers.equal({ "old and mine\r\n", "old", "new żółw\n" }, {
    samples.read_bytes(folder .. "/a.txt"), samples.read_bytes(folder .. "/b.txt"), samples.read_bytes(folder .. "/run.sh"),
  })
  editor.close_everything()
end

tests["the whole replacement is taken back at once, except for what was edited later"] = function()
  local folder = project()
  vim.cmd.edit(folder .. "/b.txt")
  api.nvim_buf_set_lines(0, 1, 1, false, { "mine old" })
  local buf = api.nvim_get_current_buf()
  local _, accept = open_preview(folder, "old", "")
  local result = accept()
  helpers.equal({ { "b.txt" }, { "", "mine " } }, { result.unsaved, api.nvim_buf_get_lines(buf, 0, -1, false) })
  samples.write_bytes(folder .. "/run.sh", "mine\n")
  helpers.equal(true, apply.can_undo())
  local undone = helpers.await(apply.undo)
  helpers.equal({ { { path = "run.sh", reason = "changed in the meantime" } }, 3 }, { undone.left_out, undone.files })
  helpers.equal({ untouched[1], "old", "mine\n", untouched[4] }, texts(folder))
  helpers.equal({ "old", "mine old" }, api.nvim_buf_get_lines(buf, 0, -1, false))
  helpers.equal(false, apply.can_undo())
  editor.close_everything()
end

return tests
