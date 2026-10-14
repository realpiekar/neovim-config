local helpers = require("helpers")
local leftovers = require("leftovers")
local update_runner = require("symbols.update_runner")
local picker = require("symbols.picker")
local rows = require("symbols.rows")

local tests = {}

vim.opt.rtp:append({ vim.fn.stdpath("data") .. "/site", vim.fn.stdpath("data") .. "/lazy/fzf-lua" })
vim.env.XDG_CACHE_HOME = vim.fn.tempname()

local function new_project(files)
  local root = vim.fn.tempname()
  vim.fn.mkdir(root .. "/.git", "p")
  for path, lines in pairs(files) do
    helpers.write(root .. "/" .. path, lines)
  end
  return vim.uv.fs_realpath(root)
end

local function listed(command)
  local result = helpers.await(function(done)
    vim.system({ "sh", "-c", command }, { text = true }, vim.schedule_wrap(done))
  end)
  assert(result.code == 0, result.stderr)
  return vim.tbl_map(function(line)
    local row = assert(rows.parse(line), "not a row: " .. line)
    return row.kind .. " " .. row.name
  end, vim.split(result.stdout, "\n", { trimempty = true }))
end

local function replace(owner, name, value, action)
  local original = owner[name]
  owner[name] = value
  local ok, problem = pcall(action)
  owner[name] = original
  assert(ok, problem)
end

local function sent_to_fzf(query)
  local arguments = require("symbols.picker.query").binding()
  local binding = vim.system({ "sh", "-c", "printf %s " .. arguments }, { text = true }):wait().stdout
  local command = assert(binding:match("^%-%-bind=start,change:%+transform:(.*)$"))
  return vim.trim(vim.system({ "sh", "-c", command }, { text = true, env = { FZF_QUERY = query } }):wait().stdout)
end

tests["a row gives back the definition it was made of"] = function()
  for _, name in ipairs({ "pay", "Zażółć", "Order Lines", "operator+", ("long"):rep(20) }) do
    local definition = { kind = "function", name = name, container = "Order", row = 4, column = 2 }
    local parsed = rows.parse(rows.format(definition, "src/my file:1.py"))
    definition.path, definition.end_column = "src/my file:1.py", 2 + #name
    helpers.equal(definition, parsed)
  end
end

tests["the list shows types first and can hold types only"] = function()
  local root = new_project({ ["pay.py"] = { "def pay(): pass", "class Invoice:", "    def run(self): pass" } })
  local source = picker.source({ root = root })
  helpers.equal({ "class Invoice", "function pay", "method run" }, listed(source.contents))
  helpers.equal({ "class Invoice" }, listed(picker.source({ root = root, only_types = true }).contents))
end

tests["a list opened during the first indexing gets every row once"] = function()
  local files = {}
  for number = 1, 450 do
    files[("part_%d.py"):format(number)] = { ("class Part_%03d: pass"):format(number) }
  end
  local found = listed(picker.source({ root = new_project(files) }).contents)
  table.sort(found)
  helpers.equal(450, #found)
  helpers.equal({ "class Part_001", "class Part_450" }, { found[1], found[450] })
end

tests["a killed list leaves nothing in the temporary folder"] = function()
  local editor_folder = vim.fs.dirname(vim.fn.tempname())
  local function count_sockets()
    return #vim.fn.glob(editor_folder .. "/nvim.*", true, true)
  end
  replace(update_runner, "check", function() end, function()
    local list_of_waiting_index = picker.source({ root = new_project({}) }).contents
    local sockets_before = count_sockets()
    helpers.equal({}, leftovers.of({ "sh", "-c", list_of_waiting_index }, {
      kill_when = function()
        return count_sockets() > sockets_before
      end,
    }))
  end)
end

tests["the query decides where to search"] = function()
  helpers.equal("change-nth(2)+search:invServ", sent_to_fzf("invServ"))
  helpers.equal("change-nth(2,3)+search:Invoice pay", sent_to_fzf("Invoice.pay"))
  helpers.equal("change-nth(2,3)+search:Invoice pay", sent_to_fzf("Invoice::pay"))
  helpers.equal("change-nth(2,3,4,1)+search:pay billing", sent_to_fzf("pay billing"))
  helpers.equal("change-nth(2,3,4,1)+search:pay src/app.py", sent_to_fzf("pay src/app.py"))
  helpers.equal("change-nth(2)+search:$HOME;'*\\n", sent_to_fzf("$HOME;'*\\n"))
end

tests["a key switches between all symbols and types and keeps the query"] = function()
  local fzf = require("fzf-lua")
  local root = new_project({ ["pay.py"] = { "class Invoice: pass" } })
  local opened = {}
  replace(fzf, "get_last_query", function() return "inv" end, function()
    replace(fzf, "fzf_exec", function(_, opts) table.insert(opened, opts) end, function()
      picker.open({ root = root })
      opened[1].actions["ctrl-g"].fn()
      opened[2].actions["ctrl-g"].fn()
    end)
  end)
  local titles = vim.tbl_map(function(opts)
    return { vim.trim(opts.winopts.title):match("^Project %a+"), opts.query }
  end, opened)
  helpers.equal({ { "Project Symbols" }, { "Project Types", "inv" }, { "Project Symbols", "inv" } }, titles)
end

tests["the home folder is not searched"] = function()
  local home, messages = vim.env.HOME, {}
  vim.env.HOME = vim.uv.fs_realpath(vim.fs.dirname(vim.fn.tempname()))
  replace(vim, "notify", function(message) table.insert(messages, message) end, function()
    picker.open({ root = vim.env.HOME })
  end)
  local indexing = update_runner.status(vim.env.HOME).indexing
  vim.env.HOME = home
  helpers.equal({ { "Open a project folder to search its symbols" }, false }, { messages, indexing })
end

return tests
