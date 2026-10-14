local api = vim.api
local comparison_tab = require("diff.comparison_tab")
local registry = require("diff.registry")
local help = require("diff.panel.help")
local navigation = require("diff.panel.navigation")
local queue = require("diff.panel.queue")
local M = {}

local fold_keys = { "zc", "zC", "za", "zA", "zm", "zM" }

local function open_keys(panel)
  local function open(options)
    return function()
      navigation.open_selected(panel, options)
    end
  end
  local function clicked()
    local mouse = vim.fn.getmousepos()
    if mouse.winid == panel.panel_win and mouse.line > 0 then
      navigation.open_selected(panel, { focus = true, fold = true })
    end
  end
  return {
    { "<CR>", "Open file, show commit message, or toggle directory fold", open({ focus = true, fold = true }) },
    { "l", "Open file", open({ focus = true, fold = true }) },
    { "<S-CR>", "Open file and keep focus in the panel", open({}) },
    { "<LeftRelease>", "Open clicked entry or toggle directory fold", clicked },
    { "]f", "Next file", function() navigation.move(panel, vim.v.count1) end },
    { "[f", "Previous file", function() navigation.move(panel, -vim.v.count1) end },
    { "o", "View target file (tab)", open({ side = "target" }) },
    { "O", "View file at base revision (tab)", open({ side = "base" }) },
    { "gu", "Toggle unified diff", function() navigation.toggle_layout(panel) end },
  }
end

local function stage_keys(panel)
  local function stage(how)
    return function()
      queue.stage(panel, navigation.selected(panel), how)
    end
  end
  return {
    { "s", "Stage file or directory", stage("stage") },
    { "u", "Unstage file or directory", stage("unstage") },
  }
end

local function selected_entries(panel)
  local node = navigation.selected(panel)
  return node and vim.list_slice(panel.entries, node.first, node.last) or {}
end

local function own_keys(panel)
  return vim.tbl_map(function(key)
    return { key[1], key[2], function() key[3](selected_entries(panel)) end }
  end, panel.keys or {})
end

local function fold(key)
  vim.cmd("silent! normal! " .. (vim.v.count > 0 and vim.v.count or "") .. key)
  if vim.fn.foldclosed(".") ~= -1 then
    api.nvim_win_set_cursor(0, { vim.fn.foldclosed("."), 0 })
  end
end

function M.set(panel)
  local keys = open_keys(panel)
  if not panel.target then
    vim.list_extend(keys, stage_keys(panel))
  end
  vim.list_extend(keys, own_keys(panel))
  for _, key in ipairs(fold_keys) do
    keys[#keys + 1] = { key, "Fold directory", function() fold(key) end }
  end
  vim.list_extend(keys, {
    { "g?", "Show available keys", function() M.show_help(panel) end },
    { "q", "Close diff", comparison_tab.close },
  })
  for _, key in ipairs(keys) do
    vim.keymap.set("n", key[1], key[3], { buffer = panel.buf, desc = key[2] })
  end
  panel.listed_keys = keys
end

function M.show_help(panel)
  help.show(panel.listed_keys)
end

local function focused_panel()
  local panel = registry.current_panel()
  return panel and registry.is_side(panel, api.nvim_get_current_win()) and panel or nil
end

function M.set_global()
  vim.keymap.set("n", "q", function()
    local closes = registry.comparison_at(api.nvim_get_current_win()) and vim.fn.reg_recording() == ""
    return closes and "<Cmd>lua require('diff.comparison_tab').close()<CR>" or "q"
  end, { expr = true, desc = "Close Diff, Elsewhere Record Macro" })
  for key, direction in pairs({ ["]f"] = 1, ["[f"] = -1 }) do
    vim.keymap.set("n", key, function()
      local panel = focused_panel()
      if panel then
        navigation.move(panel, direction * vim.v.count1)
      else
        api.nvim_feedkeys((vim.v.count > 0 and vim.v.count or "") .. key, "n", false)
      end
    end, { desc = direction == 1 and "Next Diff File" or "Previous Diff File" })
  end
end

return M
