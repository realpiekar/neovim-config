local child_editor = require("child_editor")
local equal = require("helpers").equal
local tests = {}

local function run(action)
  child_editor.with_screen({ "one", "two", "three" }, function(editor)
    editor:run([[
      vim.g.mapleader = " "
      vim.o.ruler, vim.o.showcmd = false, false
      require("config.notifications").setup()
      require("editing").setup()
    ]])
    action(editor)
  end)
end

local function bottom_line(editor)
  return (editor:screen():match("([^\n]*)$"):gsub("%s+$", ""))
end

local function wait_for_bottom_line(editor, expected)
  vim.wait(2000, function()
    return bottom_line(editor) == expected
  end, 10)
  equal(expected, bottom_line(editor))
end

local selections = {
  { name = "characters", key = "v", label = "-- VISUAL --" },
  { name = "lines", key = "V", label = "-- VISUAL LINE --" },
  { name = "columns", key = "<C-v>", label = "-- VISUAL BLOCK --" },
}

for _, selection in ipairs(selections) do
  tests["a warning stays visible while " .. selection.name .. " are selected"] = function()
    run(function(editor)
      editor:run("vim.bo.modifiable = false")
      for _, keys in ipairs({ "<M-S-Down>", " cd" }) do
        editor:type(selection.key)
        wait_for_bottom_line(editor, selection.label)
        editor:type(keys)
        wait_for_bottom_line(editor, "Buffer is not modifiable")
        editor:type("l")
        equal("Buffer is not modifiable", bottom_line(editor))
        editor:type("<Esc>")
      end
      equal(true, editor:run("return vim.o.showmode"))
    end)
  end
end

for key, label in pairs({ V = "-- VISUAL LINE --", i = "-- INSERT --" }) do
  tests["a late notification is not covered by " .. label] = function()
    run(function(editor)
      editor:type(key)
      wait_for_bottom_line(editor, label)
      editor:run("vim.defer_fn(function() vim.notify('late') end, 20)")
      wait_for_bottom_line(editor, "late")
      editor:run("vim.defer_fn(function() vim.notify('later') end, 20)")
      wait_for_bottom_line(editor, "later")
      editor:type("<Esc>" .. key)
      wait_for_bottom_line(editor, label)
    end)
  end
end

tests["another kind of selection shows its name after a warning"] = function()
  run(function(editor)
    editor:type("v")
    editor:run("vim.notify('warning')")
    wait_for_bottom_line(editor, "warning")
    editor:type("V")
    wait_for_bottom_line(editor, "-- VISUAL LINE --")
    editor:run("vim.notify('warning')")
    editor:type("<C-v>")
    wait_for_bottom_line(editor, "-- VISUAL BLOCK --")
  end)
end

tests["a selection shows its name when its change is not announced"] = function()
  run(function(editor)
    editor:type("v")
    editor:run("vim.notify('warning')")
    wait_for_bottom_line(editor, "warning")
    editor:run("vim.o.eventignore = 'ModeChanged'")
    editor:type("V")
    wait_for_bottom_line(editor, "-- VISUAL LINE --")
    equal(true, editor:run("return vim.o.showmode"))
  end)
end

tests["a warning stays on the screen after the selection ends"] = function()
  run(function(editor)
    editor:type("V")
    editor:run("vim.notify('warning')")
    editor:type("<Esc>")
    wait_for_bottom_line(editor, "warning")
  end)
end

tests["a hidden mode name stays hidden"] = function()
  run(function(editor)
    editor:run("vim.o.showmode = false")
    editor:type("V")
    editor:run("vim.notify('warning')")
    editor:type("<Esc>")
    equal(false, editor:run("return vim.o.showmode"))
  end)
end

return tests
