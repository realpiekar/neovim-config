local scopes = require("config.syntax_theme.scopes")
local tm_theme = require("config.syntax_theme.tm_theme")

local source_directory = vim.fn.stdpath("cache") .. "/bat"
local bat_cache = (vim.env.XDG_CACHE_HOME or vim.env.HOME .. "/.cache") .. "/bat"

local delta_styles = {
  { option = "minus-style", foreground = "normal", group = "ReviewMinus" },
  { option = "minus-emph-style", foreground = "normal", group = "ReviewMinusEmph" },
  { option = "plus-style", foreground = "syntax", group = "ReviewPlus" },
  { option = "plus-emph-style", foreground = "syntax", group = "ReviewPlusInline" },
}

local function theme_name()
  return "nvim-" .. (vim.g.colors_name or "default")
end

local function configure_delta(theme)
  local params = { "'core.quotepath'='false'" }
  for _, style in ipairs(delta_styles) do
    local background = vim.api.nvim_get_hl(0, { name = style.group, link = false }).bg
    if background then
      table.insert(params, ("'delta.%s'='%s #%06x'"):format(style.option, style.foreground, background))
    end
  end
  if theme then
    table.insert(params, "'delta.syntax-theme'='" .. theme .. "'")
    vim.env.BAT_THEME = theme
  end
  vim.env.GIT_CONFIG_PARAMETERS = table.concat(params, " ")
end

local function use_theme(name)
  vim.g.nvim_syntax_theme = name
  configure_delta(name)
end

local function has_content(path, content)
  local file = io.open(path, "rb")
  if not file then
    return false
  end
  local same = file:read("*a") == content
  file:close()
  return same
end

local function is_built(theme_file, xml)
  local built, written = vim.uv.fs_stat(bat_cache .. "/themes.bin"), vim.uv.fs_stat(theme_file)
  return built and written and built.mtime.sec >= written.mtime.sec and has_content(theme_file, xml)
end

local function write_theme(theme_file, xml)
  vim.fn.mkdir(vim.fs.dirname(theme_file), "p")
  local file = assert(io.open(theme_file, "wb"))
  file:write(xml)
  file:close()
end

local function build_bat_cache(done)
  local command = { "bat", "cache", "--build", "--source", source_directory, "--target", bat_cache }
  vim.system(command, {}, function(result)
    if result.code == 0 then
      vim.schedule(done)
    end
  end)
end

local function sync_with_colorscheme()
  local name = theme_name()
  if vim.g.nvim_syntax_theme ~= name then
    vim.g.nvim_syntax_theme = nil
  end
  configure_delta(vim.g.nvim_syntax_theme)
  if vim.fn.executable("bat") == 0 then
    return
  end
  local xml = tm_theme.render(name, scopes)
  local theme_file = source_directory .. "/themes/" .. name .. ".tmTheme"
  if is_built(theme_file, xml) then
    use_theme(name)
    return
  end
  write_theme(theme_file, xml)
  build_bat_cache(function()
    if theme_name() == name then
      use_theme(name)
    end
  end)
end

vim.api.nvim_create_autocmd("ColorScheme", { callback = sync_with_colorscheme })
