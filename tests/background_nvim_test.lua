local background_nvim = require("background_nvim")
local helpers = require("helpers")
local leftovers = require("leftovers")

local tests = {}

local function program(lines)
  local folder = vim.fn.tempname()
  helpers.write(folder .. "/program.lua", lines)
  return { "--clean", "--headless", "-l", folder .. "/program.lua", folder .. "/started" }
end

local waiting_program = { "vim.fn.writefile({}, arg[1])", "vim.wait(60000)" }

tests["a program that ends by itself leaves nothing in the temporary folder"] = function()
  helpers.equal({}, leftovers.of(background_nvim.command(program({ "io.stdout:write('done')" }))))
  helpers.equal({}, leftovers.of(background_nvim.command(program({ "os.exit(0)" }))))
end

tests["a killed program leaves nothing in the temporary folder"] = function()
  local arguments = program(waiting_program)
  helpers.equal({}, leftovers.of(background_nvim.command(arguments), {
    kill_when = function()
      return vim.uv.fs_stat(arguments[#arguments]) ~= nil
    end,
  }))
end

tests["a killed program without the folder of the editor would leave its socket"] = function()
  local arguments = program(waiting_program)
  local left = leftovers.of(vim.list_extend({ "env", "-u", "XDG_RUNTIME_DIR", vim.v.progpath }, arguments), {
    kill_when = function()
      return vim.uv.fs_stat(arguments[#arguments]) ~= nil
    end,
  })
  assert(#left > 0, "the test does not see what a killed nvim leaves")
end

return tests
