local fn = vim.fn
local layout = require("popup.layout")
local origins = require("popup.origin")
local queue = require("popup.queue")
local M = {}

local narrowest, fewest_rows = 50, 8
local frame_columns, frame_rows = 8, 4

local colors = {
  normal = "PopupMenu", border = "PopupBorder", title = "PopupMenuTitle",
  fzf = {
    normal = "PopupMenu", query = "PopupMenu", cursorline = "PopupMenuSelected", gutter = "PopupMenu",
    prompt = "PopupMenuKey", pointer = "PopupMenuSelectedKey", info = "PopupMenuKey", scrollbar = "PopupScrollbar",
    separator = "PopupBorder",
  },
}

function M.is_available()
  return fn.executable("fzf") == 1 and (pcall(require, "fzf-lua"))
end

local function window_of(list, on_close)
  local widest = layout.widest(vim.list_extend({ list.title }, list.labels)) + frame_columns
  return {
    fullscreen = false, border = "rounded", backdrop = false, row = 0.5, col = 0.5,
    width = layout.clamp(widest, narrowest, math.floor(vim.o.columns * 0.8)),
    height = layout.clamp(#list.labels + #list.text + frame_rows, fewest_rows, math.floor(vim.o.lines * 0.6)),
    title = " " .. list.title .. " ", preview = { hidden = true }, on_close = on_close,
  }
end

local function once(action)
  local done = false
  return function()
    if not done then
      done = true
      action()
    end
  end
end

local function show(list)
  local origin, chosen = origins.remember(), nil
  local rows = vim.iter(ipairs(list.labels)):map(function(index, label)
    return index .. "\t" .. label
  end):totable()
  local function resume()
    origins.hide_selection(origin)
    origins.focus(origin)
    origins.resume_mode(origin)
    vim.schedule(chosen and list.answer(chosen) or list.cancel)
    queue.finished()
  end
  local finish = once(vim.schedule_wrap(function()
    origins.after_terminal_mode(resume)
  end))
  require("fzf-lua").fzf_exec(rows, {
    prompt = "> ", hls = colors, winopts = window_of(list, finish), no_resume = true, no_hide = true,
    fzf_opts = {
      ["--delimiter"] = "\t", ["--with-nth"] = "2..", ["--no-multi"] = true,
      ["--header"] = #list.text > 0 and table.concat(list.text, "\n") or nil,
    },
    actions = {
      enter = {
        desc = "choose",
        fn = function(selected)
          chosen = selected[1] and tonumber(selected[1]:match("^%d+"))
        end,
      },
    },
  })
end

function M.open(list)
  queue.open({
    waits_for_answer = true,
    show = function()
      show(list)
    end,
  })
end

return M
