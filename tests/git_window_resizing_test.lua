local child_editor = require("child_editor")
local helpers = require("helpers")
local equal = helpers.equal
local tests = {}

local function resize(editor, columns, lines)
  vim.rpcrequest(editor.channel, "nvim_ui_try_resize", columns, lines)
  editor:settle()
end

local function message(editor)
  return editor:run("return table.concat(vim.api.nvim_buf_get_lines(window.editor.buf, 0, -1, false), '\\n')")
end

local function state(editor)
  return editor:run([[
    return { vim.api.nvim_get_current_win() == window.editor.win, vim.api.nvim_get_mode().mode, window.shape.details or "none" }
  ]])
end

local function with_message_field(columns, lines, action)
  local repo = helpers.sample_repo()
  child_editor.with_screen({ "" }, function(editor)
    resize(editor, columns, lines)
    editor:run("package.loaded['nvim-web-devicons'] = { get_icon = function() return 'x', 'Normal' end }")
    editor:run("require('git.window').open(..., nil, function(opened) window = opened end)", repo)
    editor:wait_for("loaded log", function()
      return editor:run("return window ~= nil and window.picture ~= nil and not window.loading and not window.reading_worktrees")
    end)
    editor:run("window:open_commit(window:here())")
    editor:wait_for_mode("i")
    action(editor)
  end)
end

local sizes = {
  { from = { 150, 40 }, to = { 103, 26 }, details = "below" },
  { from = { 130, 40 }, to = { 150, 40 }, details = "right" },
  { from = { 120, 40 }, to = { 110, 29 }, details = "below" },
  { from = { 150, 40 }, to = { 145, 40 }, details = "right" },
}

for _, size in ipairs(sizes) do
  local name = ("a resize from %dx%d to %dx%d leaves the cursor in the commit message"):format(
    size.from[1], size.from[2], size.to[1], size.to[2])
  tests[name] = function()
    with_message_field(size.from[1], size.from[2], function(editor)
      editor:type("abc<Left>")
      resize(editor, size.to[1], size.to[2])
      equal({ true, "i", size.details }, state(editor))
      editor:type("xyz")
      equal("abxyzc", message(editor))
      resize(editor, size.from[1], size.from[2])
      editor:type("!")
      equal("abxyz!c", message(editor))
    end)
  end
end

return tests
