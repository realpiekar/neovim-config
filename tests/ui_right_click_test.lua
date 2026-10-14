local child_editor = require("child_editor")
local equal = require("helpers").equal
local tests = {}

local function run(lines, action)
  child_editor.with_screen(lines, function(editor)
    editor:run([[
      vim.g.clipboard = {
        name = "test", copy = { ["+"] = function() end, ["*"] = function() end },
        paste = {
          ["+"] = function()
            return { { "pasted" }, "v" }
          end,
          ["*"] = function() end,
        },
      }
      require("config.popup_menu")
      require("ui.terminal.mouse").setup()
    ]])
    action(editor)
  end)
end

local function choose(editor, item, key)
  editor:wait_for_text(item)
  editor:type(key)
  editor:wait_for("closed menu", function()
    return editor:run("return #vim.api.nvim_list_wins()") == 1
  end)
end

local function wait_for_lines(editor, expected)
  vim.wait(2000, function()
    return vim.deep_equal(expected, editor:lines())
  end, 10)
  equal(expected, editor:lines())
end

tests["a right click puts the cursor there and offers what fits the place"] = function()
  run({ "one", "two" }, function(editor)
    editor:click("right", 2, 2)
    editor:wait_for_text("Select All")
    equal({ 2, 1 }, editor:run("return vim.api.nvim_win_get_cursor(vim.fn.win_getid(vim.fn.winnr('#')))"))
    for _, unavailable in ipairs({ "Stage Hunk", "Copy Path", "Next Change", "Cut" }) do
      equal(nil, editor:screen():find(unavailable, 1, true))
    end
    choose(editor, "Paste", "p")
    wait_for_lines(editor, { "one", "tpastedwo" })
  end)
end

tests["a right click on the selection keeps it and one beside it drops it"] = function()
  run({ "one two", "three" }, function(editor)
    editor:type("wve")
    editor:wait_for_mode("v")
    editor:click("right", 1, 6)
    choose(editor, "Delete", "d")
    wait_for_lines(editor, { "one ", "three" })
    editor:type("0ve")
    editor:wait_for_mode("v")
    editor:click("right", 2, 3)
    editor:wait_for_text("Inspect")
    equal(nil, editor:screen():find("Cut", 1, true))
    editor:type("<Esc>")
    editor:wait_for_mode("n")
  end)
end

tests["a right click while typing pastes and lets one type on"] = function()
  run({ "one two" }, function(editor)
    editor:type("i")
    editor:wait_for_mode("i")
    editor:click("right", 1, 4)
    choose(editor, "Paste", "p")
    wait_for_lines(editor, { "onepasted two" })
    editor:type("!")
    wait_for_lines(editor, { "onepasted! two" })
    equal("i", editor:mode())
  end)
end

tests["a right click in a terminal opens the menu unless the program wants it"] = function()
  run({}, function(editor)
    editor:run("vim.fn.jobstart({ 'cat' }, { term = true })")
    editor:type("i")
    editor:wait_for_mode("t")
    editor:click("right", 5, 5)
    choose(editor, "Paste", "p")
    editor:wait_for_mode("t")
    editor:wait_for_text("pasted")
    editor:run("vim.cmd('enew!'); vim.fn.jobstart({ 'sh', '-c', [[printf '\\033[?1000hready'; cat]] }, { term = true })")
    editor:wait_for_text("ready")
    editor:type("i")
    editor:wait_for_mode("t")
    editor:click("right", 5, 5)
    editor:type("typed on")
    editor:wait_for_text("typed on")
    equal({ "t", 1 }, { editor:mode(), editor:run("return #vim.api.nvim_list_wins()") })
  end)
end

tests["the menu still opens when Neovim has no search for web addresses"] = function()
  run({ "one" }, function(editor)
    editor:run("require('vim.ui')._get_urls = nil")
    editor:click("right", 1, 2)
    editor:wait_for_text("Select All")
    equal(nil, editor:screen():find("Open in Web Browser", 1, true))
  end)
end

return tests
