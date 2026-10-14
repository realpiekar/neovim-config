local root = vim.fs.dirname(vim.fs.dirname(vim.fs.abspath(debug.getinfo(1, "S").source:sub(2))))
package.path = root .. "/tests/?.lua;" .. package.path
local helpers = require("helpers")
local scenarios = require("screen_scenarios")

local columns, lines = 170, 46
local poll_ms, still_ms, idle_ms, longest_ms = 100, 600, 2500, 25000
local work = vim.uv.fs_realpath(vim.fs.dirname(vim.fn.tempname()))

vim.o.columns, vim.o.lines = 2 * columns + 1, lines + 1
vim.o.termguicolors, vim.o.laststatus, vim.o.showtabline, vim.o.cmdheight = true, 0, 0, 1

local function fresh_directory(path)
  vim.fn.delete(path, "rf")
  vim.fn.mkdir(path, "p")
  return path
end

local function private_clipboard(home)
  local bin = home .. "/bin"
  helpers.write(bin .. "/pbcopy", { "#!/bin/sh", 'cat > "$HOME_OF_TEST/clipboard"' })
  helpers.write(bin .. "/pbpaste", { "#!/bin/sh", 'cat "$HOME_OF_TEST/clipboard" 2> /dev/null' })
  for _, name in ipairs({ "pbcopy", "pbpaste" }) do
    vim.uv.fs_chmod(bin .. "/" .. name, tonumber("755", 8))
  end
  return { PATH = bin .. ":" .. vim.env.PATH, HOME_OF_TEST = home }
end

local function start(side, config, theme, file)
  local home = fresh_directory(work .. "/" .. side)
  local repo = helpers.sample_repo(home .. "/sample")
  vim.fn.mkdir(home .. "/config", "p")
  vim.fn.mkdir(home .. "/state/nvim", "p")
  vim.uv.fs_symlink(config, home .. "/config/nvim")
  vim.fn.writefile({ theme }, home .. "/state/nvim/theme")
  vim.cmd.enew()
  local job = vim.fn.jobstart({ "nvim", file }, {
    term = true, width = columns, height = lines, cwd = repo,
    env = vim.tbl_extend("error", private_clipboard(home), {
      XDG_CONFIG_HOME = home .. "/config", XDG_STATE_HOME = home .. "/state", XDG_CACHE_HOME = vim.fn.expand("~/.cache"),
      GIT_CONFIG_GLOBAL = "/dev/null", COLORTERM = "truecolor", TERM = "xterm-256color", SHELL = "/bin/sh", PS1 = "$ ", ENV = "",
      NVIM = "", TZ = "UTC",
    }),
  })
  return { job = job, side = side, column = vim.fn.win_screenpos(0)[2] - 1 }
end

local function attributes(cell)
  local parts = {}
  for name, value in vim.spairs(cell[2] or {}) do
    parts[#parts + 1] = name .. "=" .. (type(value) == "number" and ("%06x"):format(value) or tostring(value))
  end
  return table.concat(parts, " ")
end

local function capture(screen)
  local text, colors = {}, {}
  for row = 0, lines - 1 do
    local cells, first, current = {}, 0, nil
    for column = 0, columns do
      local cell = column < columns and vim.api.nvim__inspect_cell(1, row, screen.column + column) or nil
      local look = cell and attributes(cell)
      cells[#cells + 1] = cell and cell[1] or nil
      if look ~= current then
        if current then
          colors[#colors + 1] = ("%d:%d-%d %s"):format(row + 1, first + 1, column, current)
        end
        first, current = column, look
      end
    end
    text[#text + 1] = (table.concat(cells):gsub("%s+$", ""):gsub("/" .. screen.side .. "/sample", "/x/sample"))
  end
  return vim.list_extend(text, colors)
end

local function settled(screens, before)
  local rows, changed_at = {}, vim.uv.now()
  local same = false
  vim.wait(longest_ms, function()
    vim.cmd("redraw!")
    local now = vim.tbl_map(capture, screens)
    vim.uv.update_time()
    if not vim.deep_equal(now, rows) then
      rows, changed_at = now, vim.uv.now()
    end
    same = vim.deep_equal(now[1], now[2])
    local reacted = not vim.deep_equal(now[1], before)
    return same and vim.uv.now() - changed_at >= (reacted and still_ms or idle_ms)
  end, poll_ms)
  return rows, same
end

local function save(directory, name, index, rows)
  for position, version in ipairs({ "before", "after" }) do
    helpers.write(("%s/%s/%s-%d.txt"):format(directory, version, name, index), rows[position])
  end
end

local function first_difference(one, two)
  for row = 1, math.max(#one, #two) do
    if one[row] ~= two[row] then
      return ("line %d\n  before: %s\n  after:  %s"):format(row, one[row] or "", two[row] or "")
    end
  end
end

local function type_keys(screens, keys)
  for _, screen in ipairs(screens) do
    vim.fn.chansend(screen.job, vim.keycode(keys))
  end
end

local function compare(configs, scenario, theme, name)
  vim.cmd("vsplit")
  local screens = {}
  for index, side in ipairs({ "a", "b" }) do
    vim.cmd(index .. "wincmd w")
    screens[index] = start(side, configs[index], theme, scenario.file or "src/report.lua")
  end
  settled(screens)
  type_keys(screens, ":<CR>")
  local rows, same = settled(screens)
  for index, keys in ipairs(scenario.keys) do
    if not same then
      return ("step %d: %s"):format(index - 1, first_difference(rows[1], rows[2]))
    end
    type_keys(screens, keys)
    rows, same = settled(screens, rows[1])
    save(vim.env.OUTPUT, name, index, rows)
  end
  return not same and ("step %d: %s"):format(#scenario.keys, first_difference(rows[1], rows[2])) or nil
end

local function stop_everything()
  for _, channel in ipairs(vim.api.nvim_list_chans()) do
    if channel.mode == "terminal" then
      vim.fn.jobstop(channel.id)
    end
  end
end

local names = {}
for _, scenario in ipairs(scenarios) do
  for _, theme in ipairs({ "light", "dark" }) do
    local name = scenario.name .. "-" .. theme
    names[#names + 1] = name
    if name == vim.env.SCREEN then
      local difference = compare({ vim.env.BEFORE, vim.env.AFTER }, scenario, theme, name)
      stop_everything()
      io.stdout:write(difference and "DIFFERENT " .. name .. ", " .. difference or "same " .. name, "\n")
      vim.cmd(difference and "cquit!" or "qall!")
    end
  end
end
io.stdout:write(table.concat(names, "\n"), "\n")
vim.cmd("qall!")
