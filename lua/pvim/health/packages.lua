local M = {}

local linux_managers = { "apt", "dnf", "pacman", "brew" }
local managers_with_old_packages = { apt = true }
local install_commands = {
  brew = "brew install %s", apt = "sudo apt install %s", dnf = "sudo dnf install %s", pacman = "sudo pacman -Syu %s",
}

function M.manager(on_mac, is_executable)
  if on_mac then
    return "brew"
  end
  for _, manager in ipairs(linux_managers) do
    if is_executable(manager) then
      return manager
    end
  end
end

function M.install(source, manager)
  local command = source.install and source.install[manager]
  local package = source.packages[manager]
  if command or package then
    return "Run `" .. (command or install_commands[manager]:format(package)) .. "`"
  end
  return "Install it from " .. source.page
end

function M.renew(source, manager)
  return M.install(source, not managers_with_old_packages[manager] and manager or nil)
end

return M
