local big_files = require("big_files")
local indentation = require("ui.indentation")
local M = {}

local tabs, two, four, two_or_four = { tabs = true }, { 2 }, { 4 }, { 2, 4 }
local usual_in = {
  bash = two_or_four, c = two_or_four, cpp = two_or_four, cs = four, css = two_or_four, go = tabs, hcl = two,
  hocon = two_or_four, html = two_or_four, java = two_or_four, javascript = two_or_four, javascriptreact = two_or_four,
  json = two_or_four, jsonc = two_or_four, kotlin = four, less = two_or_four, lua = two_or_four, php = four,
  python = four, ruby = two, rust = four, scala = two, scss = two_or_four, sh = two_or_four, swift = two_or_four,
  terraform = two, toml = two_or_four, typescript = two_or_four, typescriptreact = two_or_four, xml = two_or_four,
  yaml = two, zsh = two_or_four,
}

local function usual_for(buf)
  local rules = vim.b[buf].editorconfig or {}
  if rules.indent_style == "tab" then
    return tabs
  elseif rules.indent_style and rules.indent_size then
    return { vim.bo[buf].shiftwidth }
  end
  return usual_in[vim.bo[buf].filetype]
end

function M.text(buf)
  local usual = not big_files.is_big(buf) and usual_for(buf)
  if not usual then
    return
  end
  local used = indentation.of(buf)
  if used.has_tabs then
    return used.has_spaces and "Tabs and spaces" or not usual.tabs and "Tabs" or nil
  elseif used.spaces_per_step and not vim.list_contains(usual, used.spaces_per_step) then
    return used.spaces_per_step .. " spaces"
  end
end

return M
