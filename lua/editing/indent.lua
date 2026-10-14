local api, fn = vim.api, vim.fn
local M = {}

local bracket_filetypes = {}
for _, filetype in ipairs({
  "bash", "c", "cpp", "cs", "css", "go", "hcl", "java", "javascript", "javascriptreact", "json", "json5", "jsonc",
  "kotlin", "less", "lua", "php", "rust", "scala", "scss", "sh", "terraform", "typescript", "typescriptreact", "vim",
  "zig", "zsh",
}) do
  bracket_filetypes[filetype] = true
end

local lines_to_sample = 200

function M.used_width()
  local cursor, counts, best, previous = fn.line("."), {}, nil, nil
  for line = math.max(1, cursor - lines_to_sample), math.min(fn.line("$"), cursor + lines_to_sample) do
    if fn.prevnonblank(line) == line then
      local current = fn.indent(line)
      local step = current - (previous or current)
      if step > 0 then
        counts[step] = (counts[step] or 0) + 1
        best = (not best or counts[step] > counts[best]) and step or best
      end
      previous = current
    end
  end
  return best or fn.shiftwidth()
end

local function indent_by_rule(line)
  if vim.bo.indentexpr == "" then
    return vim.bo.cindent and fn.cindent(line) or nil
  end
  api.nvim_win_set_cursor(0, { line, 0 })
  vim.v.lnum = line
  local ok, indent = pcall(api.nvim_eval, vim.bo.indentexpr)
  indent = ok and tonumber(indent)
  return indent and indent >= 0 and indent or nil
end

local function with_shiftwidth(width, action)
  local shiftwidth, view = vim.bo.shiftwidth, fn.winsaveview()
  vim.bo.shiftwidth = width
  local result = action()
  vim.bo.shiftwidth = shiftwidth
  fn.winrestview(view)
  return result
end

function M.rule_matches(lines, width)
  return bracket_filetypes[vim.bo.filetype] == true and with_shiftwidth(width, function()
    return vim.iter(lines):all(function(line)
      return indent_by_rule(line) == fn.indent(line)
    end)
  end)
end

local function uses_tabs()
  local indented_line = "^\\s\\+\\S"
  local nearest = fn.search(indented_line, "bnW")
  nearest = nearest > 0 and nearest or fn.search(indented_line, "nW")
  return nearest > 0 and vim.startswith(fn.getline(nearest), "\t") or nearest == 0 and not vim.bo.expandtab
end

local function set_indent(line, width, with_tabs)
  width = math.max(0, width)
  local tabstop = vim.bo.tabstop
  local text = (" "):rep(width)
  if with_tabs then
    text = ("\t"):rep(math.floor(width / tabstop)) .. (" "):rep(width % tabstop)
  end
  local present = fn.getline(line):match("^%s*")
  if text ~= present then
    api.nvim_buf_set_text(0, line - 1, 0, line - 1, #present, { text })
  end
end

function M.shift_by_rule(first, last, width)
  local first_text = fn.nextnonblank(first)
  local wanted = with_shiftwidth(width, function()
    return indent_by_rule(first_text)
  end)
  local change = wanted and wanted - fn.indent(first_text) or 0
  if change == 0 then
    return
  end
  local with_tabs = uses_tabs()
  for line = first_text, last do
    if fn.prevnonblank(line) == line then
      set_indent(line, fn.indent(line) + change, with_tabs)
    end
  end
end

function M.indent_below(opening_line)
  local line, wanted = opening_line + 1, fn.indent(opening_line) + M.used_width()
  local has_own_rule = vim.bo.indentexpr ~= "" and not bracket_filetypes[vim.bo.filetype]
  if not has_own_rule or fn.indent(line) < wanted then
    set_indent(line, wanted, uses_tabs())
  end
end

return M
