local api = vim.api
local M = {}

local without_profile = false

function M.match_color(background)
  local red = math.floor(background / 0x10000)
  local green = math.floor(background / 0x100) % 0x100
  local blue = background % 0x100
  return ("match:bg:0x%02x,0x%02x,0x%02x"):format(red, green, blue)
end

local function recolor(owner, match_color)
  for key, value in pairs(owner) do
    owner[key] = type(value) == "string" and value:gsub("match:bg:[%xx,]+", match_color) or value
  end
end

local function close_hidden_picker()
  local picker = require("fzf-lua.utils").fzf_winobj()
  if picker and picker:hidden() then
    api.nvim_buf_delete(picker._hidden_fzf_bufnr, { force = true })
  end
end

local function restyle_last_picker(match_color)
  local resumed = require("fzf-lua.config").__resume_data
  if not resumed.contents then
    return
  end
  local opts = resumed.opts
  opts.fzf_opts["--color"] = nil
  opts._fzf_cli_args = vim.tbl_filter(function(arg)
    return not vim.startswith(arg, "--color=")
  end, opts._fzf_cli_args)
  for _, owner in ipairs({ resumed, opts, opts.__call_opts }) do
    recolor(owner, match_color)
  end
  close_hidden_picker()
end

local function sync_match_color()
  local match_color = M.match_color(api.nvim_get_hl(0, { name = "Search", link = false }).bg)
  require("fzf-lua").setup({
    without_profile,
    grep = {
      rg_opts = "--column --line-number --no-heading --color=always --smart-case --max-columns=4096 "
        .. "--glob='!.git' "
        .. "--colors=match:none --colors=" .. match_color .. " -e",
    },
  }, true)
  restyle_last_picker(match_color)
end

function M.setup()
  sync_match_color()
  api.nvim_create_autocmd("ColorScheme", { callback = sync_match_color })
end

return M
