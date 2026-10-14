local api = vim.api
local shells = require("ui.terminal.shells")
local switching = require("ui.terminal.switching")
local closing = require("ui.terminal.closing")
local M = { on_right_press = function() end }
local click_ns = api.nvim_create_namespace("terminal_click")
local releases = { vim.keycode("<LeftRelease>"), vim.keycode("<MiddleRelease>"), vim.keycode("<RightRelease>") }

function M.on_release(action, ns)
  ns = ns or click_ns
  vim.on_key(function(key, typed)
    for _, release in ipairs(releases) do
      if key:find(release, 1, true) or typed and typed:find(release, 1, true) then
        vim.on_key(nil, ns)
        vim.schedule(action)
        return
      end
    end
  end, ns)
end

local function act_on_release(accepted, action)
  M.on_release(accepted and action or switching.resume)
end

function M.click_tab(id, _, button)
  local action = ({ l = switching.show, m = closing.close })[button]
  act_on_release(action, function()
    action(id)
  end)
end

function M.click_marker(id, _, button)
  act_on_release(button == "l", function()
    switching.show(id)
  end)
end

function M.click_close(id, clicks, button)
  act_on_release(clicks == 1 and button ~= "r", function()
    closing.close(id)
  end)
end

function M.click_new(_, clicks, button)
  act_on_release(clicks == 1 and button == "l", switching.new)
end

function M.click_bar()
  M.on_release(switching.resume)
end

function M.click_toggle(_, _, button)
  local visible = shells.shown()
  act_on_release(button == "l", function()
    if not visible then
      switching.toggle()
    elseif visible:win_valid() then
      closing.close_dialog()
      visible:hide()
    end
  end)
end

function M.setup()
  for _, key in ipairs({ "<RightMouse>", "<2-RightMouse>", "<RightRelease>" }) do
    vim.keymap.set("t", key, function()
      local pos, term = vim.fn.getmousepos(), shells.shown()
      if term and pos.winid == term.win and pos.winrow == 1 then
        return ""
      elseif key ~= "<RightRelease>" then
        M.on_right_press()
      end
      return key
    end, { expr = true })
  end
end

return M
