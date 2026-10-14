local child_editor = require("child_editor")
local helpers = require("helpers")
local M = {}

local longest_wait_ms = 60000

local setup = ([[
  local plugins = %q
  vim.opt.runtimepath:append({ plugins .. "/fzf-lua", plugins .. "/snacks.nvim" })
  vim.o.more = false
  require("snacks")
  for name in pairs(vim.fn.environ()) do
    if vim.startswith(name, "FZF_") then
      vim.env[name] = nil
    end
  end
  local plugin = require("plugins.fzf")
  plugin.config(plugin, plugin.opts)
  function terminal_of_fzf()
    return vim.iter(vim.api.nvim_list_bufs()):find(function(buf)
      return vim.bo[buf].buftype == "terminal"
    end)
  end
]]):format(vim.fn.stdpath("data") .. "/lazy"):gsub("\n%s*", " ")

function M.open(project, state, code)
  local temporary_folder = assert(vim.uv.fs_mkdtemp("/tmp/pvim.XXXXXX"))
  vim.api.nvim_create_autocmd("VimLeavePre", {
    callback = function()
      vim.fn.delete(temporary_folder, "rf")
    end,
  })
  local editor = child_editor.open({
    directory = project, state = state, setup = setup, temporary_folder = temporary_folder,
  })
  editor.temporary_folder = temporary_folder
  editor:run(code)
  return editor
end

function M.quit(editor)
  editor:close()
  local left = vim.fn.glob(editor.temporary_folder .. "/nvim.*/*", true, true)
  vim.fn.delete(editor.temporary_folder, "rf")
  helpers.equal({}, left)
end

function M.wait_for(editor, texts)
  local shown
  local found = vim.wait(longest_wait_ms, function()
    shown = editor:run([[
      local terminal = terminal_of_fzf()
      return terminal and table.concat(vim.api.nvim_buf_get_lines(terminal, 0, -1, false), "\n") or ""
    ]])
    return vim.iter(texts):all(function(text)
      return shown:find(text, 1, true) ~= nil
    end)
  end, 50)
  assert(found, ("no %s in\n%s"):format(table.concat(texts, ", "), shown))
end

function M.close(editor)
  editor:type("<Esc>")
  local closed = vim.wait(longest_wait_ms, function()
    return editor:run("return #vim.api.nvim_list_wins()") == 1
  end, 50)
  assert(closed, "the window stays open")
end

return M
