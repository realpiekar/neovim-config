local file_text = require("ui.search.file_text")

local M = {}

local function load_icons(saved_icons)
  local saved = vim.json.decode(file_text.read(saved_icons) or "{}")
  if not saved.state then
    return
  end
  _G._fzf_lua_is_headless, _G._fzf_lua_server = true, ""
  package.path = saved.fzf_lua .. "/?.lua;" .. package.path
  local devicons = require("fzf-lua.devicons")
  devicons.set_state(nil, saved.state)
  return devicons.get_devicon
end

local function paint(icon, color)
  local red, green, blue = (color or ""):match("^#(%x%x)(%x%x)(%x%x)$")
  if not red then
    return icon
  end
  return ("\27[38;2;%d;%d;%dm%s\27[0m"):format(tonumber(red, 16), tonumber(green, 16), tonumber(blue, 16), icon)
end

function M.painter(saved_icons)
  local loaded, get_icon = false, nil
  return function(file)
    if not loaded then
      loaded, get_icon = true, load_icons(saved_icons)
    end
    return get_icon and paint(get_icon(file)) .. " " or ""
  end
end

return M
