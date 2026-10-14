local child_editor = require("child_editor")
local equal = require("helpers").equal
local tests = {}

local fzf_folder = vim.fn.stdpath("data") .. "/lazy/fzf-lua"

local function run(lines, action)
  assert(vim.uv.fs_stat(fzf_folder), "fzf-lua is not installed")
  child_editor.with_screen(lines, function(editor)
    editor:run([[
      vim.opt.rtp:append(...)
      vim.o.showmode = false
      require("fzf-lua").setup(require("plugins.fzf").opts)
      require("popup.vim_ui").setup()
      answers = {}
      function ask()
        local branches = vim.tbl_map(function(number)
          return "feature/" .. number
        end, vim.fn.range(1, 40))
        vim.ui.select(branches, { prompt = "Branch:" }, function(item, index)
          table.insert(answers, { item or "nothing", index or 0 })
        end)
      end
    ]], fzf_folder)
    action(editor)
  end)
end

local function wait_for_answers(editor, count)
  editor:wait_for("answer", function()
    return editor:run("return #answers") == count
  end)
  return editor:run("return answers")
end

tests["a long list is searched by typing in a window of its own size"] = function()
  run({ "text behind" }, function(editor)
    editor:run("ask()")
    editor:wait_for_text("feature/3")
    assert(editor:screen():find("text behind", 1, true), "the list covers the whole screen")
    assert(editor:screen():find("╭ Branch ─", 1, true), "no title at the left of the border")
    editor:type("37")
    editor:wait_for_text("1/40")
    editor:type("<CR>")
    equal({ { "feature/37", 37 } }, wait_for_answers(editor, 1))
    equal(1, editor:run("return #vim.api.nvim_list_wins()"))
  end)
end

tests["leaving a long list answers once with nothing and shows the next question"] = function()
  run({}, function(editor)
    editor:run([[
      ask()
      vim.ui.input({ prompt = "New branch" }, function(name)
        table.insert(answers, { name, 0 })
      end)
    ]])
    editor:wait_for_text("feature/3")
    editor:type("<Esc>")
    editor:wait_for_text("New branch")
    editor:wait_for_mode("i")
    editor:type("fix<CR>")
    equal({ { "nothing", 0 }, { "fix", 0 } }, wait_for_answers(editor, 2))
  end)
end

tests["typing goes on after a choice from a long list"] = function()
  run({ "word" }, function(editor)
    editor:run("vim.keymap.set('i', '<F2>', ask)")
    editor:type("A<F2>")
    editor:wait_for_text("feature/3")
    editor:type("<CR>")
    equal({ { "feature/1", 1 } }, wait_for_answers(editor, 1))
    editor:wait_for_mode("i")
    editor:type("s<Esc>")
    editor:wait_for_mode("n")
    equal({ "words" }, editor:lines())
  end)
end

tests["a long list opened from a terminal answers at once and gives the keys back"] = function()
  run({}, function(editor)
    editor:run([[
      vim.keymap.set("t", "<F2>", ask)
      vim.fn.jobstart({ "cat" }, { term = true })
      vim.cmd.startinsert()
    ]])
    editor:wait_for_mode("t")
    for count = 1, 2 do
      editor:type("<F2>")
      editor:wait_for_text("feature/3")
      editor:type("<CR>")
      equal({ "feature/1", 1 }, wait_for_answers(editor, count)[count])
      editor:wait_for_mode("t")
    end
    editor:type("typed")
    editor:wait_for_text("typed")
    editor:type("<C-\\><C-n>")
    editor:wait_for_mode("nt")
  end)
end

return tests
