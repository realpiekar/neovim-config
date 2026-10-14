local M = {}

local logo = require("ui.logo")
local burst = require("ui.logo_burst")

local spin = { delay_ms = 250, duration_ms = 650, frame_ms = 16, turns = 0.5 }
local turn = 0

local function header()
  return { text = logo.render(turn), align = "center" }
end

M.config = {
  width = logo.width,
  sections = { header },
}

M.style = {
  wo = { fillchars = "eob: " },
}

local function dismiss(buf)
  for _, win in ipairs(vim.fn.win_findbuf(buf)) do
    vim.api.nvim_win_call(win, vim.cmd.enew)
  end
end

local function ease(progress)
  return progress * progress
end

local function on_screen(win)
  return win and vim.api.nvim_win_get_tabpage(win) == vim.api.nvim_get_current_tabpage()
end

local function rotate(buf)
  local timer = assert(vim.uv.new_timer())
  local started
  timer:start(spin.delay_ms, spin.frame_ms, vim.schedule_wrap(function()
    if timer:is_closing() then
      return
    end
    started = started or vim.uv.now()
    local progress = math.min((vim.uv.now() - started) / spin.duration_ms, 1)
    local win = vim.fn.win_findbuf(buf)[1]
    if progress == 1 or not win then
      timer:close()
    end
    turn = win and spin.turns * ease(progress) or 0
    if not win then
      return
    end
    require("snacks").dashboard.update()
    if progress == 1 then
      if on_screen(win) then
        burst.play(win, buf, logo.pixels(turn))
      end
      turn = 0
      dismiss(buf)
    end
  end))
end

local function on_opened()
  local buf = vim.api.nvim_get_current_buf()
  rotate(buf)
  for _, key in ipairs({ "i", "I", "a", "A", "o", "O", "p", "P" }) do
    vim.keymap.set("n", key, "<Cmd>enew<CR>" .. key, { buffer = true, desc = "Start New File" })
  end
end

function M.setup()
  vim.api.nvim_create_autocmd("User", { pattern = "SnacksDashboardOpened", callback = on_opened })
end

return M
