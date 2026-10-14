local child_editor = require("child_editor")
local equal = require("helpers").equal
local tests = {}

local function run(lines, action)
  child_editor.with_screen(lines, function(editor)
    editor:run([[
      vim.o.showmode = false
      require("popup.vim_ui").setup()
      function ask()
        vim.ui.select({ "tabs", "spaces" }, { prompt = "Indent" }, function(item)
          answer = item or "nothing"
        end)
      end
      vim.keymap.set({ "n", "i", "x", "s", "t", "c" }, "<F2>", ask)
    ]])
    action(editor)
  end)
end

local function ask_from(editor, keys, mode, answer)
  editor:type(keys)
  editor:wait_for_mode(mode)
  editor:type("<F2>")
  editor:wait_for_text("╭ Indent ─")
  equal("n", editor:mode())
  editor:type(answer)
  editor:wait_for_mode(mode)
end

tests["letters typed at once replace the selected name"] = function()
  run({ "word" }, function(editor)
    editor:run([[
      vim.keymap.set("n", "<F3>", function()
        require("popup").prompt({
          title = "New name", default = "old", selected_text = { first = 0, last = 3 },
          submit = function(text) answer = text end,
        })
      end)
    ]])
    editor:type("<F3>sumx<CR>")
    editor:wait_for_mode("n")
    equal("sumx", editor:run("return answer"))
    equal({ "word" }, editor:lines())
  end)
end

tests["typing goes on where the question interrupted it"] = function()
  run({ "word", "last" }, function(editor)
    ask_from(editor, "A", "i", "s")
    editor:type("s<Left><Left>")
    ask_from(editor, "", "i", "<Esc>")
    editor:type("-<Esc>")
    editor:wait_for_mode("n")
    equal({ "wor-ds", "last" }, editor:lines())
    equal("nothing", editor:run("return answer"))
  end)
end

tests["the selection is there again after the question"] = function()
  run({ "one two", "three" }, function(editor)
    ask_from(editor, "ve", "v", "s")
    editor:type("d")
    editor:wait_for_mode("n")
    equal({ " two", "three" }, editor:lines())
    ask_from(editor, "V", "V", "q")
    editor:type("d")
    editor:wait_for_mode("n")
    equal({ "three" }, editor:lines())
  end)
end

tests["a terminal takes the keys again after the question"] = function()
  run({}, function(editor)
    editor:run("vim.fn.jobstart({ 'cat' }, { term = true })")
    ask_from(editor, "i", "t", "s")
    editor:type("typed later<CR>")
    editor:wait_for_text("typed later")
    editor:run([[
      vim.ui.input({ prompt = "One" }, function() end)
      vim.ui.input({ prompt = "Two" }, function() end)
    ]])
    editor:wait_for_text("One")
    editor:wait_for_mode("i")
    editor:type("<CR>")
    editor:wait_for_text("Two")
    editor:wait_for_mode("i")
    editor:type("<Esc>")
    editor:wait_for_mode("t")
  end)
end

tests["a question asked over the command line waits for its end"] = function()
  run({}, function(editor)
    editor:type(":let g:typed = 1")
    editor:wait_for_mode("c")
    editor:type("<F2>")
    editor:type("<CR>")
    editor:wait_for_text("╭ Indent ─")
    equal(1, editor:run("return vim.g.typed"))
    editor:type("t")
    editor:wait_for("answer", function()
      return editor:run("return answer") == "tabs"
    end)
  end)
end

tests["questions asked while leaving Neovim are answered before the end"] = function()
  local answers = vim.fn.tempname()
  run({ "text" }, function(editor)
    editor:run([[
      local path = ...
      vim.fn.input = function()
        return "typed"
      end
      vim.api.nvim_create_autocmd("ExitPre", {
        callback = function()
          vim.ui.select({ "stay", "leave" }, { prompt = "Really" }, function(item)
            local given
            vim.ui.input({}, function(text)
              given = text
            end)
            vim.fn.writefile({ item, given or "nothing" }, path)
          end)
        end,
      })
    ]], answers)
    editor:type(":qall<CR>")
    editor:wait_for_text("╭ Really ─")
    editor:type_last("j<CR>")
    editor:wait_for("answer", function()
      return vim.fn.filereadable(answers) == 1
    end)
  end)
  equal({ "leave", "typed" }, vim.fn.readfile(answers))
end

return tests
