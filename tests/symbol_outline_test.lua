local helpers = require("helpers")
local outline = require("symbols.outline")
local tests = {}

vim.opt.rtp:append(vim.fn.stdpath("data") .. "/site")
vim.treesitter.language.register("tsx", "typescriptreact")

local function outline_of(filetype, lines)
  vim.cmd.enew()
  vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
  vim.cmd("noautocmd setlocal filetype=" .. filetype)
  assert(outline.is_available(0), "no outline for " .. filetype)
  local found = vim.tbl_map(function(definition)
    local container = definition.container == "" and "" or definition.container .. "."
    return ("%s%s %s%s"):format(("  "):rep(definition.depth), definition.kind, container, definition.name)
  end, outline.read(0))
  vim.cmd("bwipeout!")
  return found
end

tests["functions inside functions are shown, parameters and local variables are not"] = function()
  helpers.equal({ "function App", "  function App.handleClick", "  function App.reset" }, outline_of("typescriptreact", {
    "function App(props: Props) {",
    "  const count = 1",
    "  const handleClick = () => { const next = count + 1 }",
    "  function reset() {}",
    "  return <button onClick={handleClick} />",
    "}",
  }))
end

tests["members are shown under their class"] = function()
  helpers.equal({ "class Invoice", "  field Invoice.total", "  method Invoice.pay", "    function Invoice.pay.retry" },
    outline_of("python", {
      "class Invoice:", "    total = 0", "    def pay(self, client):", "        paid = True", "        def retry(): pass",
    }))
end

tests["a Lua module shows its functions"] = function()
  helpers.equal({ "variable limit", "function read", "function M.open" }, outline_of("lua", {
    "local M = {}", "local limit = 1", "local function read(path) local file = path end", "function M.open() end", "return M",
  }))
end

tests["a file of an unknown language has no outline"] = function()
  vim.cmd.enew()
  helpers.equal(false, outline.is_available(0))
  vim.cmd("bwipeout!")
end

return tests
