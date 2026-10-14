local background_nvim = require("background_nvim")
local editor = require("editor")
local helpers = require("helpers")
local leftovers = require("leftovers")
local replacing = require("replacing")
local samples = require("navigation_samples")
local usages = require("navigation.usages")
local tests = {}

local shop = {
  ["shop/models.py"] = [[
    class Invoice:
        def __init__(self):
            self.«total» = 0

        def pay(self):
            self.total += 1
            return self.total  # total

    class Order:
        total = 5
  ]],
  ["shop/main.py"] = [[
    from shop.models import Invoice, Order

    def run(invoice: Invoice, order: Order, something):
        order.total
        something.total
        return invoice.total
  ]],
  ["tests/test_shop.py"] = [[
    from shop.models import Invoice
    assert Invoice().total == 0
  ]],
  ["notes.md"] = [[
    The total is counted in cents.
  ]],
}

local function plain_hints(list)
  return (list.opts.fzf_opts["--header"]:gsub("\27%[[%d;]*m", ""))
end

local function list_at(files, path, name, act)
  local root, places = samples.project(files)
  local place = vim.iter(places):find(function(marked)
    return marked.path == path and marked.label == name
  end)
  editor.in_folder(root, function()
    editor.edit(path)
    vim.api.nvim_win_set_cursor(0, { place.row + 1, place.column })
    samples.with_lists(function(lists)
      usages.at_cursor()
      act(lists)
    end)
  end)
end

tests["the usages of a member come with their kinds, tests last, other owners left out"] = function()
  list_at(shop, "shop/models.py", "total", function(lists)
    helpers.equal({
      "definition shop/models.py:3: self.total = 0",
      "write shop/models.py:6: self.total += 1",
      "read ? shop/main.py:5: something.total",
      "read shop/main.py:6: return invoice.total",
      "read shop/models.py:7: return self.total # total",
      "read tests/test_shop.py:2: assert Invoice().total == 0",
      "text notes.md:1: The total is counted in cents.",
      "text shop/models.py:7: return self.total # total",
    }, samples.shown_rows(lists[1]))
    helpers.equal(" Usages of Invoice.total: 7 in 4 files | 2 definitions share the name | 1 uncertain ? ",
      lists[1].opts.usages_list:title())
  end)
end

tests["the usages of a class include its imports"] = function()
  local files = {
    ["models.ts"] = "export class «Invoice» {}",
    ["main.ts"] = [[
      import { Invoice as Stored } from "./models";
      const made = new Stored();
      let kept: Stored;
    ]],
    ["index.ts"] = [[
      export { Invoice } from "./models";
    ]],
    ["other.ts"] = [[
      class Invoice {}
      new Invoice();
    ]],
  }
  list_at(files, "models.ts", "Invoice", function(lists)
    helpers.equal({
      "definition models.ts:1: export class Invoice {}",
      'import index.ts:1: export { Invoice } from "./models";',
      'import main.ts:1: import { Invoice as Stored } from "./models";',
    }, samples.shown_rows(lists[1]))
  end)
end

tests["a type and its companion object are both shown as definitions"] = function()
  local files = {
    ["Models.scala"] = [[
      trait «Invoice:trait»
      object «Invoice:object» { val total = 1 }
    ]],
    ["Main.scala"] = [[
      object Main {
        val total = «Invoice:receiver».total
        val made: «Invoice:type» = null
      }
    ]],
  }
  for _, asked in ipairs({
    { "Main.scala", "receiver" }, { "Main.scala", "type" }, { "Models.scala", "trait" }, { "Models.scala", "object" },
  }) do
    list_at(files, asked[1], asked[2], function(lists)
      local rows = samples.shown_rows(lists[1])
      table.sort(rows)
      helpers.equal({
        "definition Models.scala:1: trait Invoice", "definition Models.scala:2: object Invoice { val total = 1 }",
        "read Main.scala:2: val total = Invoice.total", "read Main.scala:3: val made: Invoice = null",
      }, rows)
    end)
  end
end

tests["the usages of a local name stay in its scope"] = function()
  local files = {
    ["main.lua"] = [[
      local function one(«value»)
        value = value + 1
        return value
      end
      local value = 3
    ]],
    ["other.lua"] = "local value = 1",
  }
  list_at(files, "main.lua", "value", function(lists)
    helpers.equal({
      "definition main.lua:1: local function one(value)",
      "write main.lua:2: value = value + 1",
      "read main.lua:2: value = value + 1",
      "read main.lua:3: return value",
    }, samples.shown_rows(lists[1]))
  end)
end

tests["a key hides the reads and shows them again"] = function()
  list_at(shop, "shop/models.py", "total", function(lists)
    local all = samples.shown_rows(lists[1])
    replacing.with_values(require("fzf-lua"), { get_last_query = function() return "typed" end }, function()
      lists[1].opts.actions["ctrl-r"].fn()
      helpers.equal({
        "definition shop/models.py:3: self.total = 0",
        "write shop/models.py:6: self.total += 1",
        "text notes.md:1: The total is counted in cents.",
        "text shop/models.py:7: return self.total # total",
      }, samples.shown_rows(lists[2]))
      helpers.equal("typed", lists[2].opts.query)
      helpers.equal("^R Reads  ^O  Imports   ^X  Comments   ^Q Keep as list", plain_hints(lists[2]))
      assert(lists[2].opts.usages_list:title():find("| hidden: reads $"), "the title does not say what is hidden")
      lists[2].opts.actions["ctrl-r"].fn()
      helpers.equal(all, samples.shown_rows(lists[3]))
    end)
  end)
end

tests["a closed list leaves no program running"] = function()
  local files = vim.deepcopy(shop)
  for number = 1, 60 do
    files[("many/part_%d.py"):format(number)] = "total = 1"
  end
  list_at(files, "shop/models.py", "total", function(lists)
    local function programs()
      return #vim.api.nvim_get_proc_children(vim.fn.getpid())
    end
    editor.wait_for("reading programs", function()
      return programs() > 1
    end)
    lists[1].opts.winopts.on_close()
    helpers.equal(true, lists[1].is_complete)
    editor.wait_for("end of the programs", function()
      return programs() == 0
    end)
  end)
end

tests["a program that read the files leaves nothing in the temporary folder"] = function()
  local root = samples.project(shop)
  local task = { text = "total", root = root, targets = {}, paths = { "notes.md" }, runtime_path = vim.o.runtimepath }
  helpers.write(root .. "/task.json", { vim.json.encode(task) })
  local worker = vim.api.nvim_get_runtime_file("scripts/navigation/classify_usages.lua", false)[1]
  local reader = background_nvim.command({ "--clean", "--headless", "-l", worker })
  local fed_reader = vim.list_extend({ "sh", "-c", 'exec "$@" < "$0"', root .. "/task.json" }, reader)
  helpers.equal({}, leftovers.of(fed_reader))
end

return tests
