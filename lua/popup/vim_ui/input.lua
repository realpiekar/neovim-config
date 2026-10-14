local caption = require("popup.vim_ui.caption")
local prompt = require("popup.prompt")
local selected_text = require("popup.selected_text")
local M = {}

local function renamed_part(opts)
  if opts.completion == "file" and opts.default and opts.default:find("[^/]") then
    return selected_text.file_name(opts.default)
  end
end

function M.ask(opts, on_confirm)
  local title, label = caption.read(opts.prompt, "Input")
  prompt.ask({
    title = title, label = label, default = opts.default and tostring(opts.default), keeps_blanks = true,
    completion = opts.completion, selected_text = renamed_part(opts), resumes_mode = true,
    submit = on_confirm,
    on_cancel = function()
      on_confirm(nil)
    end,
  })
end

return M
