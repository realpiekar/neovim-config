local view = require("git.window.view")
local M = {}

local slow_ms = 150
local message_ms, link_ms = 12000, 120000

function M.begin(window, kind, doing)
  window.running[kind] = true
  window.message = nil
  window:later("busy", slow_ms, function()
    if window.running[kind] then
      window.busy = doing
      view.render_bars(window)
    end
  end)
  view.render_bars(window)
end

function M.finish(window, kind)
  window.running[kind] = nil
  window.busy = nil
  if window:alive() then
    view.render_bars(window)
    return true
  end
end

function M.say(window, text, link)
  if not window:alive() then
    return vim.notify(text)
  end
  window.message = { text = text, button = link }
  view.render_bars(window)
  window:later("message", link and link_ms or message_ms, function()
    window.message = nil
    view.render_bars(window)
  end)
end

return M
