local editor = require("editor")
local helpers = require("helpers")
local with_values = require("replacing").with_values

local press = helpers.run_shortcut
local tests = {}

local function edit(lines, cursor)
  vim.cmd("enew!")
  vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
  vim.api.nvim_win_set_cursor(0, cursor)
end

tests["no shortcut asks for a language server"] = function()
  require("config.keymaps")
  require("navigation").setup()
  for _, mode in ipairs({ "n", "x", "o", "i", "s" }) do
    for _, mapping in ipairs(vim.api.nvim_get_keymap(mode)) do
      local description = (mapping.desc or ""):lower()
      assert(not description:find("vim.lsp", 1, true) and not description:find("diagnostic", 1, true), mode .. " " .. mapping.lhs)
    end
  end
end

tests["the word under the cursor is searched whole and with its case"] = function()
  require("config.keymaps")
  edit({ "Total = subTotal", "=/=" }, { 1, 0 })
  helpers.equal("/\\C\\<Total\\>\r", press("n", "*"))
  helpers.equal("?\\C\\<Total\\>\r", press("n", "#"))
  vim.api.nvim_win_set_cursor(0, { 2, 0 })
  helpers.equal("/\\C=\\/=\r", press("n", "*"))
end

tests["replacing starts with the word under the cursor"] = function()
  require("config.keymaps")
  edit({ "Total = subTotal" }, { 1, 0 })
  helpers.equal(vim.keycode("<Esc>:%s/\\V\\C\\<lt>Total\\>//g<Left><Left>"), press("n", "<leader>cR"))
end

tests["replacing without a word under the cursor only warns"] = function()
  require("config.keymaps")
  local keys, warnings = {}, {}
  local function keep(message, level)
    table.insert(warnings, { message, level })
  end
  with_values(vim, { notify = keep }, function()
    for _, level in ipairs({ 0, 1 }) do
      with_values(vim.o, { verbose = level }, function()
        for _, cursor in ipairs({ { 1, 0 }, { 2, 5 } }) do
          edit({ "", "word  " }, cursor)
          keys[#keys + 1] = select(2, pcall(press, "n", "<leader>cR"))
        end
      end)
    end
    vim.wait(1000, function()
      return #warnings == 4
    end, 5)
  end)
  helpers.equal({ "", "", "", "" }, keys)
  local warning = { "No word to replace", vim.log.levels.WARN }
  helpers.equal({ warning, warning, warning, warning }, warnings)
end

tests["a code reference names the selected lines in either direction"] = function()
  require("config.keymaps")
  edit({ "one", "two", "three" }, { 3, 0 })
  vim.api.nvim_buf_set_name(0, "/repo/numbers.txt")
  local copied = {}
  local function keep(register, text)
    table.insert(copied, register .. " " .. text)
  end
  editor.with_messages(function()
    with_values(vim.fn, { setreg = keep }, function()
      press("n", "<leader>cy")
      vim.cmd("normal! Vk")
      press("x", "<leader>cy")
    end)
  end)
  helpers.equal({ "+ /repo/numbers.txt:3", "+ /repo/numbers.txt:2-3" }, copied)
  helpers.equal("n", vim.fn.mode())
end

tests["a review comment keeps the indent and the comment style"] = function()
  local insert = require("config.review_comment").insert
  edit({ "if ready then", "  run()", "end" }, { 2, 4 })
  vim.bo.commentstring = "-- %s"
  insert()
  helpers.equal({ "if ready then", "  -- REVIEW: ", "  run()", "end" }, vim.api.nvim_buf_get_lines(0, 0, -1, false))
  edit({ "<p>" }, { 1, 0 })
  vim.bo.commentstring = "<!-- %s -->"
  insert()
  helpers.equal({ "<!-- REVIEW:  -->", "<p>" }, vim.api.nvim_buf_get_lines(0, 0, -1, false))
  edit({ "text" }, { 1, 0 })
  vim.bo.commentstring = ""
  insert()
  helpers.equal({ "# REVIEW: ", "text" }, vim.api.nvim_buf_get_lines(0, 0, -1, false))
end

tests["one recursive watch covers a repository"] = function()
  local found = helpers.await(function(done)
    require("config.disk.directories").find({ ["/repo"] = "/repo/.git" }, true, done)
  end)
  helpers.equal({
    ["/repo"] = { recursive = true, reports_created = false },
    ["/repo/.git"] = { recursive = false, reports_created = false },
  }, found)
end

tests["without recursive watches every folder with files is watched"] = function()
  local dir = helpers.empty_repo()
  helpers.write(dir .. "/.gitignore", { "build" })
  helpers.write(dir .. "/src/deep/one.lua", { "return 1" })
  helpers.write(dir .. "/src/deep/two.lua", { "return 2" })
  helpers.write(dir .. "/build/out.lua", { "return 3" })
  local found = helpers.await(function(done)
    require("config.disk.directories").find({ [dir] = dir .. "/.git" }, false, done)
  end)
  local folder = { recursive = false, reports_created = true }
  helpers.equal({
    [dir] = folder, [dir .. "/src"] = folder, [dir .. "/src/deep"] = folder,
    [dir .. "/.git"] = { recursive = false, reports_created = false },
  }, found)
end

tests["a folder created in a watched folder is reported once"] = function()
  local watchers = require("config.disk.watchers")
  local dir, count, reported = helpers.empty_repo(), 0, nil
  watchers.watch({ [dir] = { recursive = false, reports_created = true } }, function() end)
  assert(vim.wait(20000, function()
    count = count + 1
    vim.fn.mkdir(dir .. "/new" .. count)
    reported = watchers.take_created_directory()
    return reported ~= nil
  end, 100), "no folder was reported")
  assert(vim.startswith(reported, dir .. "/new"), reported)
  watchers.watch({}, function() end)
  helpers.equal(nil, watchers.take_created_directory())
end

tests["the first styled highlight colors a syntax scope"] = function()
  vim.api.nvim_set_hl(0, "Normal", { fg = 0x111111, bg = 0xffffff })
  vim.api.nvim_set_hl(0, "TestEmpty", {})
  vim.api.nvim_set_hl(0, "TestStyled", { fg = 0x00ff00, bold = true, italic = true })
  local xml = require("config.syntax_theme.tm_theme").render("sample", {
    { "comment", "TestEmpty", "TestStyled" },
    { "invalid", "TestEmpty" },
  })
  local expected = table.concat({
    "<dict>", "<key>scope</key>", "<string>comment</string>", "<key>settings</key><dict>",
    "<key>foreground</key>", "<string>#00ff00</string>", "<key>fontStyle</key>", "<string>bold italic</string>",
    "</dict>", "</dict>",
  }, "\n")
  assert(xml:find("<key>name</key><string>sample</string>", 1, true))
  assert(xml:find("<string>#ffffff</string>", 1, true))
  assert(xml:find(expected, 1, true), xml)
  assert(not xml:find("invalid", 1, true))
end

tests["HOCON files are recognised by their extension"] = function()
  require("config.options")
  for _, name in ipairs({ "application.conf", "reference.conf", "settings.hocon" }) do
    helpers.equal("hocon", vim.filetype.match({ filename = name }))
  end
end

return tests
