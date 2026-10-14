local M = {}

local api = vim.api
local logo = require("ui.logo")

local ns = api.nvim_create_namespace("logo_burst")
local duration_ms, frame_ms = 280, 16
local growth = math.log(40)
local lag = 0.12
local glow = 0.3
local drift = 3

local function lit_cell(grid)
  for row = 1, logo.height do
    for col = 1, logo.width do
      if grid[2 * row - 1][col] or grid[2 * row][col] then
        return row, col
      end
    end
  end
end

local function offset(win, buf, grid)
  local cell_row, cell_col = lit_cell(grid)
  local top, left = unpack(api.nvim_win_get_position(win))
  for lnum, line in ipairs(api.nvim_buf_get_lines(buf, 0, -1, false)) do
    local byte = line:find("\226\150", 1, true)
    if byte then
      local screen = vim.fn.screenpos(win, lnum, byte)
      if screen.row == 0 then
        return nil
      end
      return screen.col - cell_col - left, 2 * (screen.row - cell_row - top)
    end
  end
end

local function particles(grid, dx, dy)
  local list, sum_x, sum_y = {}, 0, 0
  for row, line in ipairs(grid) do
    for col = 1, logo.width do
      if line[col] then
        table.insert(list, { x = col + dx, y = row + dy, hl = line[col] })
        sum_x, sum_y = sum_x + col + dx, sum_y + row + dy
      end
    end
  end
  for _, particle in ipairs(list) do
    local away_x, away_y = particle.x - sum_x / #list, particle.y - sum_y / #list
    local angle = math.atan2(away_y, away_x) + math.random() - 0.5
    local pull = 0.6 + math.random()
    particle.vx = away_x * pull + math.cos(angle) * drift
    particle.vy = away_y * pull + math.sin(angle) * drift
  end
  return list
end

local function paint(list, progress, width, height)
  local canvas = {}
  local function inside(x, y)
    return x >= 0.5 and x < width + 0.5 and y >= 0.5 and y < 2 * height + 0.5
  end
  local function streak(particle, from, to, hl)
    local x, y = particle.x + particle.vx * from, particle.y + particle.vy * from
    if not inside(x, y) then
      return
    end
    local span_x, span_y = particle.vx * (to - from), particle.vy * (to - from)
    local steps = math.max(math.ceil(math.max(math.abs(span_x), math.abs(span_y))), 1)
    for step = 0, steps do
      local near_x, near_y = x + span_x * step / steps, y + span_y * step / steps
      if inside(near_x, near_y) then
        local row = math.floor(near_y + 0.5)
        canvas[row] = canvas[row] or {}
        canvas[row][math.floor(near_x + 0.5)] = hl
      end
    end
  end
  local head = math.exp(growth * progress) - 1
  local tail = math.exp(growth * math.max(progress - lag, 0)) - 1
  local tip = head - (head - tail) * glow
  for _, particle in ipairs(list) do
    streak(particle, tail, tip, logo.trail)
  end
  for _, particle in ipairs(list) do
    streak(particle, tip, head, particle.hl)
  end
  return canvas
end

local function draw(buf, canvas, width, height)
  api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  for row = 1, height do
    local top, bottom = canvas[2 * row - 1], canvas[2 * row]
    if top or bottom then
      local chunks = {}
      for col = 1, width do
        local char, hl = logo.block(top and top[col], bottom and bottom[col])
        local last = chunks[#chunks]
        if last and last[2] == hl then
          last[1] = last[1] .. char
        else
          table.insert(chunks, { char, hl })
        end
      end
      api.nvim_buf_set_extmark(buf, ns, row - 1, 0, { virt_text = chunks, virt_text_pos = "overlay" })
    end
  end
end

function M.play(win, buf, grid)
  local dx, dy = offset(win, buf, grid)
  if not dx then
    return
  end
  local top, left = unpack(api.nvim_win_get_position(win))
  local width, height = api.nvim_win_get_width(win), api.nvim_win_get_height(win)
  local canvas = api.nvim_create_buf(false, true)
  vim.bo[canvas].bufhidden = "wipe"
  api.nvim_buf_set_lines(canvas, 0, -1, false, vim.split(("\n"):rep(height - 1), "\n"))
  local float = api.nvim_open_win(canvas, false, {
    relative = "editor",
    row = top,
    col = left,
    width = width,
    height = height,
    style = "minimal",
    border = "none",
    focusable = false,
    noautocmd = true,
    zindex = 250,
  })
  vim.wo[float][0].winblend = 100
  vim.wo[float][0].winhighlight = "NormalFloat:Normal"

  local list = particles(grid, dx, dy)
  local timer = assert(vim.uv.new_timer())
  local started = vim.uv.now()
  local function step()
    local progress = math.min((vim.uv.now() - started) / duration_ms, 1)
    if progress < 1 and api.nvim_win_is_valid(float) then
      draw(canvas, paint(list, progress, width, height), width, height)
      return
    end
    timer:close()
    if api.nvim_win_is_valid(float) then
      api.nvim_win_close(float, true)
    end
  end
  step()
  timer:start(frame_ms, frame_ms, vim.schedule_wrap(function()
    if not timer:is_closing() then
      step()
    end
  end))
end

return M
