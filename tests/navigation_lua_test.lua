local samples = require("navigation_samples")
local tests = {}

tests["Lua: required modules and their functions"] = function()
  samples.check({
    ["lua/shop/pay.lua"] = [[
      local M = {}
      local «limit» = 3

      function M.«pay»(«amount»)
        return ‹amount› + ‹limit›
      end

      M.«names» = {}

      return M
    ]],
    ["lua/shop/init.lua"] = [[
      local pay = require("shop.pay")
      local names = require("shop.pay").‹names›

      pay.‹pay›(1)
      print(pay.‹names›)
      require("shop.pay").‹pay›(2)
      string.‹format:nothing›("a")
    ]],
    ["lua/zoo.lua"] = [[
      local M = {}
      function M.pay() end
      M.names = 1
      return M
    ]],
  })
end

tests["Lua: classes made of tables"] = function()
  samples.check({
    ["lua/invoice.lua"] = [[
      local Invoice = {}
      Invoice.__index = Invoice

      function Invoice.new()
        return setmetatable({ «lines» = {} }, Invoice)
      end

      function Invoice:«pay»()
        self.‹lines› = {}
        self:‹save›()
      end

      function Invoice:«save»() end

      return Invoice
    ]],
    ["lua/main.lua"] = [[
      local Invoice = require("invoice")
      local made = Invoice.new()
      made:‹pay›()
    ]],
    ["lua/other.lua"] = [[
      local Other = {}
      function Other:pay() end
      function Other:save() end
      return Other
    ]],
  })
end

tests["Lua: a name declared again is the last one before it"] = function()
  samples.check({
    ["main.lua"] = [[
      local «total:first» = 1
      print(‹total:first›)
      local «total:second» = ‹total:first› + 1
      print(‹total:second›)
    ]],
  })
end

return tests
