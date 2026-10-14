local api, fn = vim.api, vim.fn
local canvas = require("popup.canvas")
local keys = require("popup.keys")
local window = require("popup.window")
local M = {}

local second_click = api.nvim_create_namespace("popup_second_click")

local function all_keys()
  local all = {}
  for _, modifier in ipairs({ "", "S-", "C-", "M-", "2-", "3-", "4-" }) do
    for _, button in ipairs({ "Left", "Middle", "Right", "X1", "X2" }) do
      for _, event in ipairs({ "Mouse", "Drag", "Release" }) do
        all[#all + 1] = "<" .. modifier .. button .. event .. ">"
      end
    end
  end
  for _, modifier in ipairs({ "", "S-", "C-", "M-" }) do
    for _, direction in ipairs({ "Up", "Down", "Left", "Right" }) do
      all[#all + 1] = "<" .. modifier .. "ScrollWheel" .. direction .. ">"
    end
  end
  return all
end

function M.ignore_second_click()
  local spot = fn.getmousepos()
  vim.on_key(function(_, typed)
    local now = fn.getmousepos()
    local same_spot = now.screenrow == spot.screenrow and now.screencol == spot.screencol
    if same_spot and fn.keytrans(typed):find("^<[234]%-%a+[MDR]") then
      return ""
    end
  end, second_click)
  vim.defer_fn(function()
    vim.on_key(nil, second_click)
  end, vim.o.mousetime)
end

local function press(popup, button)
  window.hover(popup)
  popup.pressed = { button = button, target = popup.hovered }
end

local function release(popup, button)
  window.hover(popup)
  local pressed, target = popup.pressed, popup.hovered
  popup.pressed = nil
  if not pressed or pressed.button ~= button or pressed.target ~= target then
    return
  end
  if target == "outside" then
    if popup.keeps_text and popup.edited then
      return
    end
    M.ignore_second_click()
    window.close(popup)
    if button == "Right" and not popup.waits_for_answer then
      api.nvim_feedkeys(vim.keycode("<RightMouse>"), "m", false)
    end
  elseif target and button == "Left" then
    popup:click(target)
  end
end

local function wheel(popup, step)
  local target = canvas.under_pointer(popup)
  if popup.keeps_text and target == "field" then
    popup:scroll_field(step)
  elseif popup.top and target ~= "outside" then
    window.scroll(popup, step)
    window.hover(popup)
  end
end

function M.bind(popup, buf)
  local modes = { "n", "i", "s" }
  keys.ignore(buf, modes, all_keys())
  for _, button in ipairs({ "Left", "Right" }) do
    keys.bind(buf, modes, { "<" .. button .. "Mouse>" }, function()
      press(popup, button)
    end)
    keys.bind(buf, modes, { "<" .. button .. "Release>" }, function()
      release(popup, button)
    end)
  end
  keys.bind(buf, modes, { "<MouseMove>", "<LeftDrag>" }, function()
    window.hover(popup)
  end)
  keys.bind(buf, modes, { "<ScrollWheelUp>" }, function()
    wheel(popup, -3)
  end)
  keys.bind(buf, modes, { "<ScrollWheelDown>" }, function()
    wheel(popup, 3)
  end)
end

return M
