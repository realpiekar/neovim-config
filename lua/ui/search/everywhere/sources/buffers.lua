local lists = require("ui.search.everywhere.ranking.list")
local queries = require("ui.search.everywhere.ranking.query")
local rank = require("ui.search.everywhere.ranking.rank")
local recent = require("ui.search.recent")
local rows = require("ui.search.everywhere.rows")
local M = {}

local unsaved_mark, unnamed = "●", "[No Name]"

local function shown(name, cwd)
  return name == "" and unnamed or rows.shown_path(name, cwd)
end

local function present_last(buffers, present_buf)
  local others = vim.tbl_filter(function(buffer)
    return buffer.bufnr ~= present_buf
  end, buffers)
  return vim.list_extend(others, vim.tbl_filter(function(buffer)
    return buffer.bufnr == present_buf
  end, buffers))
end

local function close(entries, cwd)
  for _, entry in ipairs(entries) do
    local buf = tonumber(entry:match("^%[(%d+)%]"))
    if buf and vim.bo[buf].modified then
      vim.notify("Not closed, it has unsaved changes: " .. shown(vim.api.nvim_buf_get_name(buf), cwd), vim.log.levels.WARN)
    elseif buf then
      require("snacks").bufdelete(buf)
    end
  end
end

local function note(buffer, is_present, palette)
  local notes = {}
  if buffer.changed == 1 then
    table.insert(notes, rows.paint(unsaved_mark, palette.alert))
  end
  if is_present then
    table.insert(notes, rows.paint("(this file)", palette.muted))
  end
  return #notes > 0 and table.concat(notes, " ") or nil
end

function M.new(options)
  local source = { prefix = options.prefix or "", label = "Buffers" }
  local buffers, list

  local function read()
    buffers = present_last(recent.buffers(function(buffer)
      return buffer.listed == 1
    end, options.previous_buf), options.present_buf)
    list = lists.new()
    for _, buffer in ipairs(buffers) do
      lists.add(list, shown(buffer.name, options.cwd))
    end
  end

  source.open = read

  function source.rows(text, palette)
    local query = queries.parse(text, options.cwd)
    return vim.tbl_map(function(index)
      local buffer = buffers[index]
      local line = query.line or math.max(1, buffer.lnum)
      return rows.file({
        path = list.text[index], marks = rank.marks(query, list, index),
        note = note(buffer, buffer.bufnr == options.present_buf, palette),
        entry = rows.buffer_entry(buffer.bufnr, list.text[index], line, query.column or 1),
      }, palette)
    end, rank.filter(list, query))
  end

  source.actions = {
    ["ctrl-x"] = {
      desc = "close-buffer",
      run = function(entries)
        close(entries, options.cwd)
        read()
      end,
    },
  }

  function source.hints()
    return { { key = "^X", label = "Close" } }
  end

  return source
end

return M
