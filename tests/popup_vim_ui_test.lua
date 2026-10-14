local child_editor = require("child_editor")
local equal = require("helpers").equal
local tests = {}

local prepare = [[
  vim.o.showmode = false
  require("popup.vim_ui").setup()
  answers = {}
  function answer(...)
    table.insert(answers, { count = select("#", ...), value = vim.inspect((...)), index = (select(2, ...)) })
  end
  function ask(items, prompt)
    vim.ui.select(items, { prompt = prompt or "Indent with:" }, answer)
  end
]]

local cancelled = { count = 2, value = "nil" }

local function chosen(value, index)
  return { count = 2, value = vim.inspect(value), index = index }
end

local function typed(value)
  return { count = 1, value = vim.inspect(value) }
end

local function run(lines, action)
  child_editor.with_screen(lines, function(editor)
    editor:run(prepare)
    action(editor)
  end)
end

local function expect_answers(editor, expected)
  editor:wait_for(#expected .. " answers", function()
    return editor:run("return #answers") >= #expected
  end)
  equal(expected, editor:run("return answers"))
end

local function wait_until_closed(editor)
  editor:wait_for("closed popup", function()
    return editor:run("return #vim.api.nvim_list_wins()") == 1
  end)
end

local function press_in_popup(editor, text, keys)
  editor:wait_for_text(text)
  editor:type(keys)
  wait_until_closed(editor)
end

tests["a number, a letter and Enter choose from a short list"] = function()
  run({}, function(editor)
    for _, keys in ipairs({ "2", "s", "S", "j<CR>", "<Up><CR>" }) do
      editor:run("ask({ 'tabs', 'spaces' })")
      press_in_popup(editor, "╭ Indent with ─", keys == "S" and "k<Down>s" or keys)
    end
    local spaces = chosen("spaces", 2)
    expect_answers(editor, { spaces, spaces, spaces, spaces, spaces })
  end)
end

tests["choices with the same first letter are visited one after another"] = function()
  run({}, function(editor)
    editor:run("ask({ 'main', 'master', 'develop' })")
    press_in_popup(editor, "master", "m<CR>")
    editor:run("ask({ 'main', 'master', 'develop' })")
    press_in_popup(editor, "master", "mm<CR>")
    expect_answers(editor, { chosen("master", 2), chosen("main", 1) })
  end)
end

tests["leaving a list or a field answers once with nothing"] = function()
  run({}, function(editor)
    for _, keys in ipairs({ "<Esc>", "q", "<C-c>" }) do
      editor:run("ask({ 'tabs', 'spaces' })")
      press_in_popup(editor, "tabs", keys)
    end
    editor:run("ask({})")
    editor:run("vim.ui.input({ prompt = 'Name: ' }, answer)")
    press_in_popup(editor, "Name", "typed<Esc>")
    expect_answers(editor, { cancelled, cancelled, cancelled, cancelled, typed(nil) })
  end)
end

tests["items are shown with their own format and returned as they are"] = function()
  run({}, function(editor)
    editor:run([[
      vim.ui.select({ { size = 2 }, { size = 4 } }, {
        prompt = "Tab size\nUsed in new files",
        format_item = function(item)
          return item.size .. " columns\nwide"
        end,
      }, answer)
    ]])
    editor:wait_for_text("Used in new files")
    press_in_popup(editor, "4 columns wide", "2")
    expect_answers(editor, { chosen({ size = 4 }, 2) })
  end)
end

tests["a question with two answers starts at the safe one"] = function()
  run({}, function(editor)
    for _, keys in ipairs({ "<CR>", "y", "<Left><CR>", "<Esc>" }) do
      editor:run("ask({ 'Yes', 'No' }, 'Delete the file?')")
      press_in_popup(editor, "Delete the file?", keys)
    end
    expect_answers(editor, { chosen("No", 2), chosen("Yes", 1), chosen("Yes", 1), cancelled })
  end)
end

tests["calls in a row are answered one after another"] = function()
  run({}, function(editor)
    editor:run([[
      ask({ "a1", "a2" }, "First")
      vim.ui.input({ prompt = "Second" }, answer)
      ask({ "b1", "b2" }, "Third")
    ]])
    editor:wait_for_text("╭ First ─")
    editor:type("2")
    editor:wait_for_text("Second")
    editor:wait_for_mode("i")
    editor:type("name<CR>")
    editor:wait_for_mode("n")
    editor:wait_for_text("╭ Third ─")
    equal({ 1, 0 }, editor:run("local place = vim.api.nvim_win_get_config(0) return { place.row, place.col }"))
    press_in_popup(editor, "╭ Third ─", "1")
    expect_answers(editor, { chosen("a2", 2), typed("name"), chosen("b1", 1) })
  end)
end

tests["a long list without fzf is a menu that scrolls"] = function()
  run({}, function(editor)
    editor:run("ask(vim.fn.range(1, 40), 'Number')")
    press_in_popup(editor, "╭ Number ─", ("j"):rep(34) .. "<CR>")
    expect_answers(editor, { chosen(35, 35) })
  end)
end

tests["a field keeps blanks and an empty answer"] = function()
  run({}, function(editor)
    editor:run("vim.ui.input({ prompt = 'Separator: ', default = ', ' }, answer)")
    press_in_popup(editor, "Separator", " <CR>")
    editor:run("vim.ui.input({ default = 'x' }, answer)")
    press_in_popup(editor, "Input", "<BS><CR>")
    expect_answers(editor, { typed(",  "), typed("") })
  end)
end

tests["renaming a file starts with its name selected without the extension"] = function()
  run({}, function(editor)
    for _, case in ipairs({ "new", "<BS>new", "<End>x", "<Right>_old", "<Home>my_", "<C-w>new" }) do
      editor:run("vim.ui.input({ prompt = 'New File Name: ', default = 'src/a.test.lua', completion = 'file' }, answer)")
      editor:wait_for_mode("s")
      press_in_popup(editor, "New File Name", case .. "<CR>")
    end
    expect_answers(editor, {
      typed("src/new.lua"), typed("src/new.lua"), typed("src/a.test.luax"), typed("src/a.test_old.lua"),
      typed("src/my_a.test.lua"), typed("src/new.lua"),
    })
    equal("", editor:run("return vim.fn.getreg('\"')"))
  end)
end

tests["pasted text replaces the selected name"] = function()
  run({}, function(editor)
    editor:run("vim.ui.input({ prompt = 'Name', default = 'old.lua', completion = 'file' }, answer)")
    editor:wait_for_mode("s")
    editor:run("vim.api.nvim_paste('pasted', true, -1)")
    editor:wait_for_mode("i")
    press_in_popup(editor, "pasted.lua", "_1<CR>")
    expect_answers(editor, { typed("pasted_1.lua") })
  end)
end

tests["Tab goes through the completions and back to the typed text"] = function()
  run({}, function(editor)
    editor:run("vim.ui.input({ prompt = 'Command', completion = 'command' }, answer)")
    editor:wait_for_text("Command")
    editor:type("tabn<Tab>")
    editor:wait_for_text("1 of 2")
    editor:type("<Tab>")
    editor:wait_for_text("tabnext")
    editor:type("<S-Tab><S-Tab>")
    press_in_popup(editor, "tabn ", "!<CR>")
    editor:run("vim.ui.input({ prompt = 'Command', completion = 'custom,Missing' }, answer)")
    press_in_popup(editor, "Command", "edit<Tab>!<CR>")
    expect_answers(editor, { typed("tabn!"), typed("edit!") })
  end)
end

return tests
