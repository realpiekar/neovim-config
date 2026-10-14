local api = vim.api
local window_options = require("window_options")
local M = { context = 6 }
local folds = {}

local control_words = {}
for word in ([[if else elif elsif for foreach while until do try catch except finally with switch case match when
  default return begin end then unless loop select]]):gmatch("%a+") do
  control_words[word] = true
end

function _G.review_foldtext()
  local first, last = vim.v.foldstart, vim.v.foldend
  local count = last - first + 1
  local chunks = { { (" ⋯ %d unchanged %s"):format(count, count == 1 and "line" or "lines"), "ReviewFolded" } }
  local depth
  for _, line in ipairs(api.nvim_buf_get_lines(0, last, last + 10, false)) do
    if line:find("%S") then
      depth = #line:match("^%s*")
      break
    end
  end
  if not depth or depth == 0 then
    return chunks
  end
  local start = math.max(first, last - 400)
  local lines = api.nvim_buf_get_lines(0, start - 1, last, false)
  for i = #lines, 1, -1 do
    local indent, text = lines[i]:match("^(%s*)(%S.*)$")
    if indent and #indent < depth then
      depth = #indent
      if text:find("^[%a_@]") and not control_words[text:match("^@?[%w_]+")] then
        chunks[2] = { "   " .. text, "ReviewFoldedScope" }
        break
      elseif depth == 0 then
        break
      end
    end
  end
  return chunks
end

local foldtext, foldexpr = "v:lua.review_foldtext()", "v:lua.review_unified_foldexpr()"
function _G.review_unified_foldexpr()
  local state = folds[api.nvim_get_current_win()]
  return state and not state.keep[vim.v.lnum] and 1 or 0
end

local function common_style()
  return {
    cursorlineopt = "number",
    wrap = false,
    linebreak = true,
    breakindent = true,
    breakindentopt = "shift:4",
    foldcolumn = "0",
    signcolumn = "auto",
    scrolloff = 0,
    sidescrolloff = 0,
    foldtext = foldtext,
    fillchars = vim.go.fillchars .. ",fold: ,eob: ",
    winhighlight = "Folded:ReviewFolded",
  }
end

function M.style(win, options)
  local styled = vim.tbl_extend("force", common_style(), options)
  for name, value in pairs(styled) do
    vim.wo[win][0][name] = value
  end
  vim.w[win].review_styled = vim.tbl_keys(styled)
end

function M.unstyle(win)
  for _, name in ipairs(vim.w[win].review_styled or {}) do
    vim.wo[win][0][name] = window_options.inherited_value(name)
  end
  vim.w[win].review_styled = nil
end

local fold_options = { "foldmethod", "foldexpr", "foldlevel", "foldenable" }

function M.fold(win, ranges)
  local keep, shown = {}, {}
  for index, range in ipairs(ranges) do
    shown[index] = range[1] .. "-" .. range[2]
    for lnum = range[1] - M.context, range[2] + M.context do
      keep[lnum] = true
    end
  end
  local signature = table.concat(shown, ",")
  local buf, state = api.nvim_win_get_buf(win), folds[win]
  if not state or state.buf ~= buf then
    local source = vim.wo[win].foldexpr == foldexpr and vim.go or vim.wo[win]
    state = { buf = buf, saved = {} }
    for _, name in ipairs(fold_options) do
      state.saved[name] = source[name]
    end
    folds[win] = state
    local options = vim.wo[win][0]
    options.foldmethod, options.foldlevel, options.foldenable = "expr", 0, true
  elseif state.signature == signature and vim.wo[win].foldexpr == foldexpr then
    return
  end
  local refolded = state.keep ~= nil and not state.close_all
  state.keep, state.ranges, state.signature = keep, ranges, nil
  if M.inserting() then
    return
  end
  api.nvim_win_call(win, function()
    local open = refolded and vim.fn.foldclosed(".") == -1
    vim.wo[0][0].foldexpr = foldexpr
    if open and vim.fn.foldclosed(".") ~= -1 then
      vim.cmd("foldopen!")
    end
  end)
  state.signature, state.close_all = signature, nil
end

function M.valid(win)
  return win ~= nil and api.nvim_win_is_valid(win)
end

function M.inserting()
  return api.nvim_get_mode().mode:find("^[iR]") ~= nil
end

function M.namespace(name, win)
  local ns = api.nvim_create_namespace(name .. "_" .. win)
  api.nvim__ns_set(ns, { wins = { win } })
  return ns
end

function M.mark_span(buf, ns, span, group, priority)
  if span.from < span.to then
    api.nvim_buf_set_extmark(buf, ns, span.lnum - 1, span.from, {
      end_col = span.to, hl_group = group, priority = priority, strict = false,
    })
  end
end

function M.mark_lines(buf, ns, first, count, options)
  local last = first + count - 2
  for row = first - 1, last do
    if options.hl_eol then
      options.end_row, options.end_right_gravity = row + 1, row < last
    end
    api.nvim_buf_set_extmark(buf, ns, row, 0, options)
  end
end

function M.jump(lnum)
  vim.cmd("normal! m'")
  api.nvim_win_set_cursor(0, { math.min(lnum, vim.fn.line("$")), 0 })
  vim.cmd("normal! zv")
end

function M.close_on_next_fold()
  for _, state in pairs(folds) do
    state.close_all = true
  end
end

function M.unfold(win)
  local state = folds[win]
  folds[win] = nil
  if state and api.nvim_win_is_valid(win) and api.nvim_win_get_buf(win) == state.buf then
    for name, value in pairs(state.saved) do
      vim.wo[win][0][name] = value
    end
  end
end

function M.own_options(win)
  if vim.wo[win].diff then
    return {}
  end
  local state = folds[win]
  return state and state.buf == api.nvim_win_get_buf(win) and state.saved or vim.wo[win][0]
end

local group = api.nvim_create_augroup("diff_window", {})
api.nvim_create_autocmd("InsertLeave", {
  group = group,
  callback = vim.schedule_wrap(function()
    for win, state in pairs(folds) do
      if not state.signature and api.nvim_win_is_valid(win) and api.nvim_win_get_buf(win) == state.buf then
        M.fold(win, state.ranges)
      end
    end
  end),
})
api.nvim_create_autocmd({ "WinNew", "BufWinEnter" }, {
  group = group,
  callback = function()
    local win = api.nvim_get_current_win()
    if vim.wo[win].foldtext == foldtext and (folds[win] or {}).buf ~= api.nvim_win_get_buf(win) then
      vim.w[win].review_styled = vim.iter({
        vim.tbl_keys(common_style()), "numberwidth", fold_options,
      }):flatten():totable()
      M.unstyle(win)
    end
  end,
})

return M
