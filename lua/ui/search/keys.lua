local result_list = require("result_list")

local M = {}

local without_defaults = false

local keymap = {
  builtin = {
    without_defaults,
    ["<F1>"] = "toggle-help",
    ["<F2>"] = "toggle-fullscreen",
    ["<F3>"] = "toggle-preview-wrap",
    ["<F4>"] = "toggle-preview",
    ["<F5>"] = "toggle-preview-cw",
    ["<F6>"] = "toggle-preview-behavior",
    ["<S-Left>"] = "preview-reset",
    ["<S-Down>"] = "preview-page-down",
    ["<S-Up>"] = "preview-page-up",
  },
  fzf = {
    without_defaults,
    ["ctrl-z"] = "abort",
    ["ctrl-u"] = "unix-line-discard",
    ["ctrl-f"] = "half-page-down",
    ["ctrl-b"] = "half-page-up",
    ["ctrl-a"] = "beginning-of-line",
    ["ctrl-e"] = "end-of-line",
    ["f3"] = "toggle-preview-wrap",
    ["f4"] = "toggle-preview",
    ["shift-down"] = "preview-page-down",
    ["shift-up"] = "preview-page-up",
  },
}

local function opening_actions()
  local actions = require("fzf-lua.actions")
  return {
    without_defaults,
    ["enter"] = { fn = result_list.open_or_keep, desc = "file-edit-or-qf" },
    ["ctrl-s"] = actions.file_split,
    ["ctrl-v"] = actions.file_vsplit,
    ["ctrl-t"] = actions.file_tabedit,
    ["ctrl-q"] = result_list.keep_action(),
  }
end

local function toggles()
  local actions = require("fzf-lua.actions")
  return {
    ["f7"] = { fn = actions.toggle_hidden, reuse = true, header = false, desc = "toggle-hidden-files" },
    ["f8"] = { fn = actions.toggle_ignore, reuse = true, header = false, desc = "toggle-ignored-files" },
  }
end

function M.options()
  return {
    keymap = keymap,
    actions = { files = opening_actions() },
    files = { actions = toggles() },
    grep = { actions = toggles() },
  }
end

return M
