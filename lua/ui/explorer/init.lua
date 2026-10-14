local actions = require("ui.explorer.actions")
local naming = require("ui.explorer.naming")
local removing = require("ui.explorer.removing")

local api = vim.api
local M = {}

local keys = {
  ["<LeftRelease>"] = "click_confirm",
  ["<CR>"] = "open_chain",
  ["l"] = "open_chain",
  ["<2-LeftMouse>"] = "open_chain",
  ["<leader>/"] = { "fzf_grep", desc = "Grep in Selected Dir" },
  ["<leader>gh"] = { "git_history", desc = "Git History of Selected Path" },
}

function M.current_picker()
  return Snacks.picker.get({ source = "explorer" })[1]
end

local function on_show(picker)
  require("ui.explorer.view").attach(picker)
  require("ui.explorer.window").attach(picker)
end

function M.source(show_history)
  local function git_history(_, item)
    if item then
      show_history(item.file)
    end
  end
  return {
    win = { list = { keys = keys } },
    actions = vim.tbl_extend("error", actions, naming, removing, { git_history = git_history }),
    on_show = on_show,
  }
end

function M.open_file_list()
  if vim.fn.getcmdwintype() ~= "" then
    return
  end
  local panel = require("diff.panel").find()
  if panel then
    api.nvim_set_current_win(vim.fn.bufwinid(panel))
  else
    Snacks.explorer()
  end
end

function M.leave()
  local picker = M.current_picker()
  if picker and picker:is_focused() and api.nvim_win_is_valid(picker.main) then
    api.nvim_set_current_win(picker.main)
  end
end

local function reveal(buf, file)
  if api.nvim_get_current_buf() ~= buf then
    return
  end
  local picker = M.current_picker()
  if not picker or picker.closed or not picker:on_current_tab() then
    return
  end
  local item = picker:current()
  if not (item and item.file == vim.fs.normalize(file)) then
    require("snacks.explorer.actions").update(picker, { target = file })
  end
end

function M.follow_current_file()
  api.nvim_create_autocmd("BufEnter", {
    callback = function(args)
      local file = api.nvim_buf_get_name(args.buf)
      if file == "" or vim.bo[args.buf].buftype ~= "" or api.nvim_win_get_config(0).relative ~= "" then
        return
      end
      vim.schedule(function()
        reveal(args.buf, file)
      end)
    end,
  })
end

return M
