local api = vim.api
local M = {}

local namespace = api.nvim_create_namespace("text_search_selected_query")
local first_column = 3
local kill_line, previous_query = "\21", vim.keycode("<C-P>")
local backspaces = { [vim.keycode("<BS>")] = true, ["\8"] = true, ["\127"] = true }
local special_key, nvim_event = "\128", "\128\253"
local release = function() end

local function is_text(key)
  return key >= " " and not vim.startswith(key, special_key)
end

function M.release()
  release()
end

function M.select(win, buf, query)
  release()
  local original_paste = vim.paste
  local highlight = vim.fn.matchaddpos("Visual", { { 1, first_column, #query } }, 10, -1, { window = win })
  local paste

  release = function()
    release = function() end
    vim.on_key(nil, namespace)
    pcall(vim.fn.matchdelete, highlight, win)
    if vim.paste == paste then
      vim.paste = original_paste
    end
  end

  local function send_before_key(key)
    release()
    api.nvim_chan_send(vim.bo[buf].channel, key)
  end

  paste = function(...)
    if api.nvim_get_current_buf() == buf then
      send_before_key(kill_line)
    end
    return original_paste(...)
  end
  vim.paste = paste

  vim.on_key(function(_, typed)
    if typed == "" or vim.startswith(typed, nvim_event) then
      return
    elseif api.nvim_get_current_buf() ~= buf then
      release()
    elseif backspaces[typed] or is_text(typed) then
      send_before_key(kill_line)
    elseif typed == previous_query then
      send_before_key(previous_query)
    else
      release()
    end
  end, namespace)
end

return M
