local helpers = require("helpers")
local explorer_actions = require("ui.explorer.actions")
local explorer_window = require("ui.explorer.window")
local search_colors = require("ui.search.colors")
local search_preview = require("ui.search.preview")

local tests = {}

local function with_modules(modules, action)
  local previous = {}
  for name, module in pairs(modules) do
    previous[name] = package.loaded[name]
    package.loaded[name] = module
  end
  local ok, problem = pcall(action)
  for name in pairs(modules) do
    package.loaded[name] = previous[name]
  end
  assert(ok, problem)
end

local function directory(name, children)
  return { file = name, dir = true, children = children or {} }
end

local function open_directory(node)
  local expanded, refreshed = {}, false
  local tree = {
    node = function() return node end,
    filter = function() return function(child) return not child.hidden end end,
    expand = function(_, opened) table.insert(expanded, opened.file) end,
  }
  local explorer = { update = function(_, opts) refreshed = opts.refresh end }
  with_modules({ ["snacks.explorer.tree"] = tree, ["snacks.explorer.actions"] = explorer }, function()
    explorer_actions.open_chain({ input = { filter = { meta = {} } } }, node)
  end)
  assert(refreshed)
  return expanded
end

tests["opening a directory goes on through directories with a single visible entry"] = function()
  local last = directory("c", { directory("d"), { file = "e" } })
  local node = directory("a", { directory("b", { last }), { file = ".hidden", hidden = true } })
  helpers.equal({ "a", "b", "c" }, open_directory(node))
  assert(last.open and not last.children[1].open)
end

tests["opening a directory stops at a single file"] = function()
  helpers.equal({ "a" }, open_directory(directory("a", { { file = "b" } })))
end

tests["the explorer is as wide as its longest row within limits"] = function()
  local parent = { file = "/p", parent = { file = "/" } }
  local long = { file = "/p/" .. ("x"):rep(50), parent = parent }
  helpers.equal(40, explorer_window.fitting_width({ parent }, 200))
  helpers.equal(2 * 2 + 3 + 50 + 3, explorer_window.fitting_width({ parent, long }, 200))
  helpers.equal(48, explorer_window.fitting_width({ parent, long }, 120))
end

tests["the fuzzy query becomes one pattern per word"] = function()
  helpers.equal(
    "rg --column --line-number --smart-case --fixed-strings -e 'one' -e 'two' -e 'three'",
    search_preview.words_command("^one  two$ !four 'three")
  )
  helpers.equal(nil, search_preview.words_command(" !one "))
end

tests["the matches keep colons inside the text"] = function()
  helpers.equal(
    { { line = 3, column = 7, text = "a:b" }, { line = 12, column = 1, text = "c" } },
    search_preview.parse_matches("3:7:a:b\n12:1:c\n")
  )
end

tests["the match color is written in the ripgrep format"] = function()
  helpers.equal("match:bg:0x0a,0xff,0x01", search_colors.match_color(0x0aff01))
end

local function missing_in(plugin, functions)
  local folder = vim.fn.stdpath("data") .. "/lazy/" .. plugin
  assert(vim.uv.fs_stat(folder), plugin .. " is not installed in " .. folder)
  local script = vim.fn.tempname() .. ".lua"
  helpers.write(script, {
    "vim.opt.runtimepath:append(arg[1])",
    "io.stdout:write(vim.json.encode(vim.tbl_filter(function(expression)",
    "  local ok, value = pcall(assert(load('return ' .. expression)))",
    "  return not ok or not vim.is_callable(value)",
    "end, vim.list_slice(arg, 2))))",
  })
  local command = { vim.v.progpath, "--clean", "--headless", "-l", script, folder }
  local answer = vim.system(vim.list_extend(command, functions), { text = true }):wait(20000)
  local ok, missing = pcall(vim.json.decode, answer.stdout)
  assert(ok, answer.stdout .. answer.stderr)
  return missing
end

tests["the installed snacks still has the functions that this config wraps"] = function()
  helpers.equal({}, missing_in("snacks.nvim", {
    'require("snacks").scratch', 'require("snacks").picker.scratch',
    'require("snacks.picker.source.scratch").actions.scratch_delete', 'require("snacks.indent").on_win',
    'require("snacks.bufdelete").delete', 'require("snacks.explorer.actions").actions.explorer_copy',
    'require("snacks.explorer.actions").get_trash_cmds', 'require("snacks.explorer.actions").trash',
    'require("snacks.explorer.actions").update', 'require("snacks.explorer.tree").open',
    'require("snacks.explorer.tree").refresh',
    'require("snacks.picker.util").copy_path', 'require("snacks.picker.util").path',
    'require("snacks.rename").rename_file', 'require("snacks.rename")._rename',
  }))
end

tests["the installed fzf-lua still has the inner functions that this config calls"] = function()
  helpers.equal({}, missing_in("fzf-lua", {
    'require("fzf-lua").fzf_exec', 'require("fzf-lua").fzf_live', 'require("fzf-lua").get_info',
    'require("fzf-lua").get_last_query',
    'require("fzf-lua.actions").file_edit', 'require("fzf-lua.actions").file_sel_to_qf',
    'require("fzf-lua.actions").file_split', 'require("fzf-lua.actions").file_tabedit',
    'require("fzf-lua.actions").file_vsplit', 'require("fzf-lua.actions").toggle_hidden',
    'require("fzf-lua.actions").toggle_ignore', 'require("fzf-lua.actions").vimcmd_entry',
    'require("fzf-lua.config").get_action_helpstr', 'require("fzf-lua.config").resume_set',
    'require("fzf-lua.config").normalize_opts', 'require("fzf-lua.core").fzf_exec',
    'require("fzf-lua.providers.nvim").command_history', 'require("fzf-lua.providers.nvim").search_history',
    'require("fzf-lua.utils").has', 'require("fzf-lua.utils").neovim_bind_to_fzf', 'require("fzf-lua.win.help").toggle',
    'require("fzf-lua.devicons").get_devicon', 'require("fzf-lua.devicons").load', 'require("fzf-lua.devicons").set_state',
    'require("fzf-lua.devicons").state', 'require("fzf-lua.make_entry").glob_parse', 'require("fzf-lua.path").entry_to_file',
    'require("fzf-lua.previewer.builtin").buffer_or_file.extend', 'require("fzf-lua.previewer.builtin").buffer_or_file.new',
    'require("fzf-lua.previewer.builtin").buffer_or_file.parse_entry',
    'require("fzf-lua.previewer.builtin").buffer_or_file.set_cursor_hl', 'require("fzf-lua.providers.files").get_files_cmd',
    'require("fzf-lua.providers.grep").grep', 'require("fzf-lua.providers.grep").live_grep',
    'require("fzf-lua.shell").stringify_data', 'require("fzf-lua.utils").ansi_from_hl',
    'require("fzf-lua.utils").ansi_codes.green', 'require("fzf-lua.utils").ansi_codes.magenta',
    'require("fzf-lua.utils").ansi_from_rgb', 'require("fzf-lua.utils").fzf_winobj',
    'require("fzf-lua.utils").termopen',
    'require("fzf-lua.win").SIGWINCH', 'require("fzf-lua.win").on_SIGWINCH', 'require("fzf-lua.win").update_main_title',
  }))
end

tests["a function that a plugin no longer has is found"] = function()
  helpers.equal({ 'require("fzf-lua").no_such_function', 'require("no_such_module").call' }, missing_in("fzf-lua", {
    'require("fzf-lua").fzf_exec', 'require("fzf-lua").no_such_function', 'require("no_such_module").call',
  }))
end

return tests
