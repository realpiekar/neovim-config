local packages = require("pvim.health.packages")
local M = {}

local complete_terminals = {
  { title = "Ghostty", name = "ghostty", variable = "GHOSTTY_RESOURCES_DIR" },
  { title = "kitty", name = "kitty", variable = "KITTY_WINDOW_ID" },
  { title = "WezTerm", name = "wezterm", variable = "WEZTERM_PANE" },
}
local suggested_terminals = "for example Ghostty, kitty or WezTerm"
local folder_icon = "\u{f07b}"

local wayland_clipboard = {
  packages = { apt = "wl-clipboard", dnf = "wl-clipboard", pacman = "wl-clipboard" },
  page = "https://github.com/bugaevc/wl-clipboard",
}
local x11_clipboard = {
  packages = { apt = "xclip", dnf = "xclip", pacman = "xclip" }, page = "https://github.com/astrand/xclip",
}
local icon_font = {
  install = { brew = "brew install --cask font-symbols-only-nerd-font" },
  packages = { pacman = "ttf-nerd-fonts-symbols" }, page = "https://www.nerdfonts.com/font-downloads",
}

local function complete_terminal(environment)
  local names = ((environment.TERM_PROGRAM or "") .. " " .. (environment.TERM or "")):lower()
  for _, terminal in ipairs(complete_terminals) do
    if environment[terminal.variable] or names:find(terminal.name, 1, true) then
      return terminal.title
    end
  end
end

function M.judge_clipboard(tool, environment, manager)
  if tool ~= "" then
    return { level = "ok", text = "Clipboard through " .. tool }
  end
  local program = environment.WAYLAND_DISPLAY and wayland_clipboard or environment.DISPLAY and x11_clipboard
  return {
    level = "warn", text = "No access to the clipboard\nDoes not work: copying to other programs and pasting from them",
    advice = program and packages.install(program, manager)
      or "Use a terminal that passes the clipboard on (OSC 52), " .. suggested_terminals,
  }
end

function M.judge_colour(environment)
  local terminal = complete_terminal(environment)
  if terminal or environment.COLORTERM == "truecolor" or environment.COLORTERM == "24bit" then
    return { level = "ok", text = "True colour" .. (terminal and " in " .. terminal or "") }
  end
  return {
    level = "info",
    text = "True colour cannot be checked, the terminal does not say whether it has it\n"
      .. "If the colours look wrong, use another terminal, " .. suggested_terminals,
  }
end

function M.judge_icons(environment, font, manager)
  local terminal = complete_terminal(environment)
  local look = ("this should look like a folder: %s"):format(folder_icon)
  if terminal then
    return { level = "ok", text = ("Icons are built into %s"):format(terminal) }
  elseif environment.SSH_CONNECTION then
    return { level = "info", text = "Icons cannot be checked over SSH, the font is on the other computer; " .. look }
  elseif font then
    return { level = "ok", text = ("Icon font %s; whether the terminal uses it cannot be checked, %s"):format(font, look) }
  end
  return {
    level = "warn", text = "No Nerd Font found\nDoes not work: icons of files, folders and branches",
    advice = { packages.install(icon_font, manager), "Then choose the font in the settings of the terminal" },
  }
end

local function find_icon_font(folders)
  for _, folder in ipairs(folders) do
    local file = vim.fs.find(function(name)
      return name:find("Nerd ?Font") ~= nil
    end, { path = folder, type = "file" })[1]
    if file then
      return vim.fs.basename(file)
    end
  end
end

function M.check(manager)
  local environment, home = vim.fn.environ(), vim.uv.os_homedir()
  local font = find_icon_font({
    home .. "/Library/Fonts", "/Library/Fonts",
    home .. "/.local/share/fonts", home .. "/.fonts", "/usr/local/share/fonts", "/usr/share/fonts",
  })
  return {
    M.judge_clipboard(vim.fn["provider#clipboard#Executable"](), environment, manager),
    M.judge_colour(environment),
    M.judge_icons(environment, font, manager),
  }
end

return M
