local editor = require("editor")
local git_changes = require("git.changes")
local helpers = require("helpers")
local origins = require("diff.origin")
local revision_buffer = require("diff.revision_buffer")
local samples = require("navigation_samples")

local api = vim.api
local tests = {}

require("navigation").setup()

local shop = {
  ["models.py"] = [[
    class Invoice:
        def pay(self): pass

    class Order:
        def pay(self): pass
  ]],
  ["main.py"] = [[
    from models import Invoice

    def run(first, second):
        Invoice()
        first.pay()
        missing()
        return second
  ]],
  ["other.py"] = [[
    def compute(request):
        request.Invoice()
        return Invoice()
  ]],
  ["conf.ini"] = [[
    limit = 3
    other = limit
  ]],
}

local function in_shop(path, act)
  editor.in_folder((samples.project(shop)), function()
    editor.edit(path)
    act()
  end)
end

local function cursor_place()
  local row, column = unpack(api.nvim_win_get_cursor(0))
  return ("%s:%d:%d"):format(vim.fs.basename(api.nvim_buf_get_name(0)), row, column)
end

local function press_at(row, column, keys)
  api.nvim_win_set_cursor(0, { row, column })
  editor.press(keys)
end

tests["gd opens the definition and Ctrl+O comes back"] = function()
  in_shop("main.py", function()
    press_at(4, 5, "gd")
    helpers.equal("models.py:1:6", cursor_place())
    editor.press("<C-o>")
    helpers.equal("main.py:4:5", cursor_place())
    press_at(7, 11, "gd")
    helpers.equal("main.py:3:15", cursor_place())
    editor.press("<C-o>")
    helpers.equal("main.py:7:11", cursor_place())
  end)
end

tests["gd on a definition lists its usages"] = function()
  in_shop("models.py", function()
    samples.with_lists(function(lists)
      press_at(1, 6, "gd")
      helpers.equal({
        "definition models.py:1: class Invoice:", "read main.py:4: Invoice()", "import main.py:1: from models import Invoice",
      }, samples.shown_rows(lists[1]))
    end)
  end)
end

tests["gd shows a list when several definitions are equally good"] = function()
  in_shop("main.py", function()
    samples.with_lists(function(lists)
      press_at(5, 10, "gd")
      helpers.equal(" 2 Definitions of pay ", lists[1].opts.winopts.title)
      helpers.equal(2, #lists[1].rows)
      helpers.equal("main.py:5:10", cursor_place())
    end)
  end)
end

tests["gd says that there is no definition"] = function()
  in_shop("main.py", function()
    helpers.equal({ "No definition of missing in this project" }, editor.with_messages(function()
      press_at(6, 4, "gd")
    end))
    helpers.equal("main.py:6:4", cursor_place())
  end)
end

tests["gd on a keyword does not move the cursor"] = function()
  in_shop("main.py", function()
    helpers.equal({ "No definition of return in this project" }, editor.with_messages(function()
      press_at(7, 4, "gd")
    end))
    helpers.equal("main.py:7:4", cursor_place())
  end)
end

tests["a name of another file that is not imported is explained"] = function()
  in_shop("other.py", function()
    helpers.equal({ "Invoice is defined in models.py, but not imported here" }, editor.with_messages(function()
      press_at(3, 11, "gd")
    end))
    samples.with_lists(function(lists)
      editor.press("grr")
      samples.shown_rows(lists[1])
      local target = lists[1].opts.usages_list
      helpers.equal(" Usages of Invoice: 4 in 2 files | defined elsewhere, not imported here ", target:title())
    end)
    helpers.equal({ "No definition of Invoice in this project" }, editor.with_messages(function()
      press_at(2, 13, "gd")
    end))
  end)
end

tests["a file without a parser is read as text"] = function()
  in_shop("conf.ini", function()
    press_at(2, 9, "gd")
    helpers.equal("conf.ini:1:0", cursor_place())
    samples.with_lists(function(lists)
      editor.press("grr")
      helpers.equal({ "definition conf.ini:1: limit = 3", "text conf.ini:2: other = limit" }, samples.shown_rows(lists[1]))
    end)
  end)
end

tests["an older version keeps its own names and opens the present version of other files"] = function()
  local root = samples.project(shop)
  helpers.empty_repo(root)
  local commit = helpers.commit(root, "Add the shop")
  helpers.write(root .. "/models.py", { "import os", "", "class Invoice:", "    pass" })
  editor.in_folder(root, function()
    local buf = helpers.await(function(done)
      git_changes.start(function()
        done((revision_buffer.open(origins.from_git(git_changes.repo(root)), commit, "main.py")))
      end)
    end)
    vim.b[buf].repo_root = root
    api.nvim_win_set_buf(0, buf)
    press_at(7, 11, "gd")
    helpers.equal({ buf, { 3, 15 } }, { api.nvim_get_current_buf(), api.nvim_win_get_cursor(0) })
    press_at(4, 5, "gd")
    helpers.equal(root .. "/models.py", api.nvim_buf_get_name(0))
    helpers.equal({ 3, 6 }, api.nvim_win_get_cursor(0))
  end)
end

tests["windows without a file are left alone"] = function()
  editor.close_everything()
  api.nvim_buf_set_lines(0, 0, -1, false, { "word word" })
  vim.bo.buftype = "nofile"
  for _, key in ipairs({ "gd", "grr" }) do
    editor.with_messages(function()
      editor.press(key)
    end)
    helpers.equal(1, #api.nvim_list_wins())
    helpers.equal({ "word word" }, api.nvim_buf_get_lines(0, 0, -1, false))
  end
end

return tests
