local helpers = require("helpers")
local project_symbols = require("ui.search.everywhere.sources.project_symbols")
local symbols = require("symbols")
local with_values = require("replacing").with_values
local tests = {}

local function with_recorded_picker(action)
  local steps = {}
  local function record(name)
    return function(...)
      table.insert(steps, { name = name, arguments = { ... } })
    end
  end
  local function fzf_source(options)
    return { contents = "rows of " .. options.root, opts = { fzf_opts = { ["--nth"] = "2" }, fzf_cli_args = "--bind=x" } }
  end
  with_values(package.loaded, {
    ["fzf-lua"] = { hide = record("hide"), fzf_exec = record("open") },
    ["fzf-lua.shell"] = { stringify_data = function(run)
      steps.go_back = run
      return "back"
    end },
  }, function()
    with_values(symbols, { fzf_source = fzf_source }, function()
      action(steps, record)
    end)
  end)
end

tests["project symbols keep the typed text and the options of the index"] = function()
  with_recorded_picker(function(steps)
    project_symbols.new({ root = "/project" }).show("scene")
    helpers.equal({ "hide", "open" }, { steps[1].name, steps[2].name })
    local contents, opts = unpack(steps[2].arguments)
    helpers.equal({ "rows of /project", "scene", { ["--nth"] = "2" }, "--bind=x" },
      { contents, opts.query, opts.fzf_opts, opts.fzf_cli_args })
  end)
end

tests["leaving project symbols closes them before the files open again"] = function()
  with_recorded_picker(function(steps, record)
    project_symbols.new({ root = "/project", go_back = record("files") }).show("")
    steps.go_back()
    assert(vim.wait(1000, function()
      return #steps == 4
    end))
    helpers.equal({ "hide", "files" }, { steps[3].name, steps[4].name })
  end)
end

return tests
