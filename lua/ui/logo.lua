local M = {}

local letters = {
  { "██████╗ ", "██╗   ██╗██╗███╗   ███╗" },
  { "██╔══██╗", "██║   ██║██║████╗ ████║" },
  { "██████╔╝", "██║   ██║██║██╔████╔██║" },
  { "██╔═══╝ ", "╚██╗ ██╔╝██║██║╚██╔╝██║" },
  { "██║     ", " ╚████╔╝ ██║██║ ╚═╝ ██║" },
  { "╚═╝     ", "  ╚═══╝  ╚═╝╚═╝     ╚═╝" },
}

local faces = { "PvimLogoAccent", "PvimLogo" }
local side = "PvimLogoShadow"
local rank = { PvimLogoAccent = 3, PvimLogo = 2, PvimLogoShadow = 1 }
local mixed = {
  PvimLogoAccent = { PvimLogo = "PvimLogoAccentOnLogo", PvimLogoShadow = "PvimLogoAccentOnShadow" },
  PvimLogo = { PvimLogoShadow = "PvimLogoOnShadow" },
}

local margin = { rows = 2, left = 2 }
local columns, rows = 30, 5
local half = { x = columns / 2, y = rows, z = 1.1 }
local camera = 56

M.width = 36
M.height = #letters + 2 * margin.rows
M.trail = side

local solid = {}
for row = 1, rows do
  solid[row] = {}
  local col = 0
  for part, text in ipairs(letters[row]) do
    for _, char in ipairs(vim.fn.split(text, "\\zs")) do
      col = col + 1
      solid[row][col] = char == "█" and faces[part] or nil
    end
  end
end

local function add(texts, char, hl)
  local last = texts[#texts]
  if last and last.hl == hl and last[1] ~= "\n" then
    last[1] = last[1] .. char
  else
    table.insert(texts, { char, hl = hl })
  end
end

local function still()
  local texts = {}
  for _ = 1, margin.rows do
    table.insert(texts, { "\n" })
  end
  for _, line in ipairs(letters) do
    add(texts, (" "):rep(margin.left))
    for part, text in ipairs(line) do
      for _, char in ipairs(vim.fn.split(text, "\\zs")) do
        add(texts, char, char == "█" and faces[part] or side)
      end
    end
    add(texts, (" "):rep(M.width - margin.left - columns - 1))
    table.insert(texts, { "\n" })
  end
  for _ = 1, margin.rows - 1 do
    table.insert(texts, { "\n" })
  end
  return texts
end

local function clip(origin, step, limit, enter, leave)
  if math.abs(step) < 1e-9 then
    return enter, math.abs(origin) < limit and leave or -1, false
  end
  local near, far = (-limit - origin) / step, (limit - origin) / step
  if near > far then
    near, far = far, near
  end
  return math.max(enter, near), math.min(leave, far), near > enter
end

local function walk(origin, step, limit, size, enter)
  local position = (origin + step * enter + limit) / size
  local cell = math.floor(position)
  if step > 0 then
    return cell, 1, ((cell + 1) * size - limit - origin) / step, size / step
  elseif step < 0 then
    return cell, -1, (cell * size - limit - origin) / step, -size / step
  end
  return cell, 0, math.huge, math.huge
end

local function cast(ox, oy, oz, dx, dy, dz)
  local enter, leave, front, hit = 0, math.huge, false, nil
  enter, leave = clip(ox, dx, half.x, enter, leave)
  enter, leave = clip(oy, dy, half.y, enter, leave)
  enter, leave, front = clip(oz, dz, half.z, enter, leave)
  if enter >= leave then
    return nil
  end
  local col, col_step, next_col, col_size = walk(ox, dx, half.x, 1, enter + 1e-9)
  local row, row_step, next_row, row_size = walk(oy, dy, half.y, 2, enter + 1e-9)
  while true do
    hit = solid[row + 1] and solid[row + 1][col + 1]
    if hit then
      return front and hit or side
    end
    front = false
    if math.min(next_col, next_row) >= leave then
      return nil
    elseif next_col < next_row then
      col, next_col = col + col_step, next_col + col_size
    else
      row, next_row = row + row_step, next_row + row_size
    end
  end
end

local function pixel(x, y, sin, cos)
  local dz = half.z - camera
  return cast(-camera * sin, 0, camera * cos, x * cos - dz * sin, y, x * sin + dz * cos)
end

function M.block(top, bottom)
  if not (top or bottom) then
    return " "
  elseif top == bottom then
    return "█", top
  elseif rank[top] and (not bottom or rank[top] > rank[bottom]) then
    return "▀", bottom and mixed[top][bottom] or top
  end
  return "▄", top and mixed[bottom][top] or bottom
end

function M.pixels(turn)
  local sin, cos = math.sin(turn * 2 * math.pi), math.cos(turn * 2 * math.pi)
  local grid = {}
  for row = 1, 2 * M.height do
    local y = row - 2 * margin.rows - 0.5 - half.y
    grid[row] = {}
    for col = 1, M.width do
      grid[row][col] = pixel(col - margin.left - 0.5 - half.x, y, sin, cos)
    end
  end
  return grid
end

function M.render(turn)
  if turn <= 0 or turn >= 1 then
    return still()
  end
  local texts = {}
  local grid = M.pixels(turn)
  for row = 1, M.height do
    for col = 1, M.width do
      add(texts, M.block(grid[2 * row - 1][col], grid[2 * row][col]))
    end
    if row < M.height then
      table.insert(texts, { "\n" })
    end
  end
  return texts
end

return M
