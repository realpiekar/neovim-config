local symbols = require("symbols")
local M = {}

local function in_own_window(open)
  require("fzf-lua").hide()
  open()
end

function M.new(options)
  local function show(text)
    local found = symbols.fzf_source({ root = options.root })
    local back = require("fzf-lua.shell").stringify_data(function()
      vim.schedule(function()
        in_own_window(options.go_back)
      end)
    end, {}, "{q}")
    in_own_window(function()
      require("fzf-lua").fzf_exec(found.contents, vim.tbl_deep_extend("force", found.opts or {}, {
        prompt = "# ", query = text,
        keymap = { fzf = { ["backward-eof"] = { "execute-silent:" .. back, desc = "back-to-files" } } },
      }))
    end)
  end
  return { prefix = "#", label = "Project symbols", show = show }
end

return M
