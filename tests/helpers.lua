local M = {}

for name in pairs(vim.fn.environ()) do
  if vim.startswith(name, "GIT_") then
    vim.env[name] = nil
  end
end

local environment = {
  GIT_CONFIG_GLOBAL = "/dev/null", GIT_CONFIG_NOSYSTEM = "1",
  GIT_AUTHOR_NAME = "Ann", GIT_AUTHOR_EMAIL = "ann@example.invalid",
  GIT_COMMITTER_NAME = "Ann", GIT_COMMITTER_EMAIL = "ann@example.invalid",
}

function M.equal(expected, actual)
  if not vim.deep_equal(expected, actual) then
    error(("expected %s\ngot %s"):format(vim.inspect(expected), vim.inspect(actual)), 2)
  end
end

function M.contrast(foreground, background)
  local function luminance(color)
    local total = 0
    for index, share in ipairs({ 0.2126, 0.7152, 0.0722 }) do
      local part = math.floor(color / 256 ^ (3 - index)) % 256 / 255
      total = total + share * (part <= 0.04045 and part / 12.92 or ((part + 0.055) / 1.055) ^ 2.4)
    end
    return total
  end
  local one, two = luminance(foreground), luminance(background)
  return (math.max(one, two) + 0.05) / (math.min(one, two) + 0.05)
end

function M.await(begin, timeout)
  local results
  begin(function(...)
    results = { n = select("#", ...), ... }
  end)
  assert(vim.wait(timeout or 60000, function()
    return results ~= nil
  end, 5), "timed out")
  return unpack(results, 1, results.n)
end

function M.press(keys)
  vim.api.nvim_feedkeys(vim.keycode(keys), "x", false)
end

function M.run_shortcut(mode, keys)
  return vim.fn.maparg(keys, mode, false, true).callback()
end

function M.write(path, lines)
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  vim.fn.writefile(lines, path)
end

function M.git(dir, ...)
  local result = vim.system({ "git", "-C", dir, ... }, { env = environment, text = true }):wait()
  assert(result.code == 0, result.stderr)
  return vim.trim(result.stdout)
end

local clock = 1700000000

local function dated_git(dir, ...)
  clock = clock + 3600
  local dates = { GIT_AUTHOR_DATE = clock .. " +0000", GIT_COMMITTER_DATE = clock .. " +0000" }
  local result = vim.system({ "git", "-C", dir, ... }, { env = vim.tbl_extend("force", environment, dates), text = true }):wait()
  assert(result.code == 0, result.stderr)
end

function M.commit(dir, message)
  M.git(dir, "add", "--all")
  dated_git(dir, "commit", "--quiet", "--message", message)
  return M.git(dir, "rev-parse", "HEAD")
end

function M.empty_repo(dir)
  dir = dir or vim.fn.tempname()
  vim.fn.mkdir(dir, "p")
  dir = vim.uv.fs_realpath(dir)
  M.git(dir, "init", "--quiet", "--initial-branch=main")
  assert(M.git(dir, "rev-parse", "--absolute-git-dir") == dir .. "/.git", "Git works outside the test folder")
  for key, value in pairs({
    ["user.name"] = "Ann", ["user.email"] = "ann@example.invalid", ["core.hooksPath"] = "/dev/null", ["commit.gpgsign"] = "false",
  }) do
    M.git(dir, "config", key, value)
  end
  return dir
end

local function numbered(prefix, count)
  local lines = {}
  for index = 1, count do
    lines[index] = ("%s_%d = compute(%d, offset)"):format(prefix, index, index * 7)
  end
  return lines
end

local moved_function = {
  "local function render_invoice(invoice, currency)",
  "  local total = 0",
  "  for _, position in ipairs(invoice.positions) do",
  "    total = total + position.price * position.quantity",
  "  end",
  "  return currency .. string.format('%.2f', total)",
  "end",
  "",
}

local function join(...)
  return vim.iter({ ... }):flatten():totable()
end

function M.sample_repo(dir)
  dir = M.empty_repo(dir)
  clock = 1700000000
  M.write(dir .. "/src/report.lua", join("local offset = 1", moved_function, numbered("first", 30), "return first_1"))
  M.write(dir .. "/src/query.sql", { "SELECT id, name", "FROM users", "WHERE active = 1", "ORDER BY name;" })
  M.write(dir .. "/src/old_name.lua", numbered("kept", 12))
  M.write(dir .. "/docs/notes.md", { "# Notes", "", "Zażółć gęślą jaźń.", "", "- one", "- two" })
  M.write(dir .. "/removed.txt", { "gone", "soon" })
  M.commit(dir, "Add the first version")
  M.git(dir, "tag", "v1")
  M.git(dir, "switch", "--quiet", "--create", "feature")
  M.write(dir .. "/src/feature.lua", { "return { enabled = true }" })
  M.commit(dir, "Add the feature switch")
  M.git(dir, "switch", "--quiet", "main")
  M.write(dir .. "/src/query.sql", { "SELECT id, name, email", "FROM users", "WHERE active = 1", "ORDER BY name;" })
  M.commit(dir, "Select the e-mail too")
  M.write(dir .. "/docs/notes.md", { "# Notes", "", "Zażółć gęślą jaźń.", "", "- one", "- two", "- three" })
  M.commit(dir, "Describe the third point\n\nIt was missing from the list.")
  dated_git(dir, "merge", "--quiet", "--no-ff", "--no-edit", "feature")
  local changed = join("local offset = 2", numbered("first", 30), "", moved_function, "return first_1")
  changed[8] = "first_7 = compute(50, offset + 1)"
  table.remove(changed, 20)
  M.write(dir .. "/src/report.lua", changed)
  M.git(dir, "mv", "src/old_name.lua", "src/new_name.lua")
  M.git(dir, "rm", "--quiet", "removed.txt")
  M.write(dir .. "/src/query.sql", { "SELECT id, name, phone", "FROM users u", "WHERE  active = 1", "ORDER BY name;" })
  M.write(dir .. "/src/fresh.lua", { "local fresh = true", "return fresh" })
  return dir
end

return M
