local fn = vim.fn
local keys = require("popup.keys")
local M = {}

local function start(prompt)
  local typed = prompt:text()
  local found, matches = pcall(fn.getcompletion, typed, prompt.completion)
  return { choices = vim.list_extend({ typed }, found and matches or {}), index = 1 }
end

local function step(prompt, delta)
  local cycle = prompt.completed or start(prompt)
  if cycle.choices[cycle.index] ~= prompt:text() then
    cycle = start(prompt)
  end
  cycle.index = (cycle.index - 1 + delta) % #cycle.choices + 1
  prompt:replace_text(cycle.choices[cycle.index])
  local only_match = #cycle.choices == 2
  prompt.completed = not only_match and cycle or nil
end

function M.hint(prompt)
  local cycle = prompt.completed
  if cycle and cycle.index > 1 and cycle.choices[cycle.index] == prompt:text() then
    return ("%d of %d"):format(cycle.index - 1, #cycle.choices - 1)
  end
end

function M.bind(prompt)
  for key, delta in pairs({ ["<Tab>"] = 1, ["<S-Tab>"] = -1 }) do
    keys.bind(prompt.field.buf, { "i", "s" }, { key }, function()
      step(prompt, delta)
    end)
  end
end

return M
