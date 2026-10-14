local languages = require("symbols.languages")
local sources = require("navigation.syntax.source")

local api = vim.api
local M = {}

local quiet_ms = 1500
local asked, waiting = {}, {}

local function compile_next()
  local next_query = table.remove(waiting, 1)
  if next_query then
    pcall(vim.treesitter.query.get, next_query.language, next_query.name)
    vim.defer_fn(compile_next, quiet_ms)
  end
end

local function warm_up(args)
  local language = vim.treesitter.language.get_lang(args.match)
  if vim.bo[args.buf].buftype ~= "" or asked[language] or not vim.list_contains(languages.all, language) then
    return
  end
  asked[language] = true
  local is_idle = not waiting[1]
  for _, name in ipairs(sources.query_names) do
    table.insert(waiting, { language = language, name = name })
  end
  if is_idle then
    vim.defer_fn(compile_next, quiet_ms)
  end
end

function M.setup()
  api.nvim_create_autocmd("FileType", { group = api.nvim_create_augroup("navigation", {}), callback = warm_up })
end

return M
