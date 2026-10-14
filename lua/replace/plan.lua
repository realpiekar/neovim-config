local edits_of = require("replace.edits")
local time_slices = require("time_slices")

local M = {}

local regular_file = "100644"
local File, Plan = {}, {}
File.__index, Plan.__index = File, Plan

local function rows_of(place)
  local reaches_next_line = place.end_column == 0 and place.end_row > place.row
  return place.row, reaches_next_line and place.end_row - 1 or place.end_row
end

local function count_rows(places)
  local count, last_counted = 0, -1
  for _, place in ipairs(places) do
    local first, last = rows_of(place)
    first = math.max(first, last_counted + 1)
    if last >= first then
      count, last_counted = count + last - first + 1, last
    end
  end
  return count
end

function File:text_of(side)
  if side == "before" then
    return self.text
  end
  self.new_text = self.new_text or edits_of.apply(self.text, self.edits)
  return self.new_text
end

function File:kept_edits()
  local kept = {}
  for index, edit in ipairs(self.edits) do
    if not self.rejected[index] then
      table.insert(kept, edit)
    end
  end
  return kept
end

function File:edits_in_rows(side, first, last)
  local found = {}
  for index, place in ipairs(self.places[side]) do
    local first_row, last_row = rows_of(place)
    if first_row <= last and last_row >= first then
      table.insert(found, index)
    end
  end
  return found
end

function File:edit_at(side, row, column)
  for index, place in ipairs(self.places[side]) do
    local starts_before = place.row < row or place.row == row and place.column <= column
    local ends_after = place.end_row > row or place.end_row == row and place.end_column > column
    if starts_before and ends_after then
      return index
    end
  end
end

function File:switch(indexes)
  local some_kept = vim.iter(indexes):any(function(index)
    return not self.rejected[index]
  end)
  for _, index in ipairs(indexes) do
    self.rejected[index] = some_kept or nil
  end
  self.entry.choice.kept = #self:kept_edits()
end

local function new_file(found)
  local inverse = edits_of.inverse(found.text, found.edits)
  local file = setmetatable({
    path = found.path, place = found.place, text = found.text, edits = found.edits, rejected = {},
  }, File)
  file.places = {
    before = edits_of.positions(found.text, found.edits),
    after = edits_of.positions(file:text_of("after"), inverse),
  }
  file.entry = {
    path = found.path, status = "M", old_mode = regular_file, mode = regular_file,
    old_oid = vim.fn.sha256(found.text), oid = vim.fn.sha256(file:text_of("after")),
    removed = count_rows(file.places.before), added = count_rows(file.places.after),
    choice = { kept = #found.edits, total = #found.edits },
  }
  file.new_text = nil
  return file
end

function Plan:entries()
  return vim.tbl_map(function(file)
    return file.entry
  end, self.files)
end

function Plan:switch_files(files)
  local some_kept = vim.iter(files):any(function(file)
    return file.entry.choice.kept > 0
  end)
  for _, file in ipairs(files) do
    for index in ipairs(file.edits) do
      file.rejected[index] = some_kept or nil
    end
    file.entry.choice.kept = some_kept and 0 or #file.edits
  end
end

function Plan:totals()
  local totals = { changes = 0, files = 0, rejected = 0 }
  for _, file in ipairs(self.files) do
    local choice = file.entry.choice
    totals.changes = totals.changes + choice.kept
    totals.files = totals.files + (choice.kept > 0 and 1 or 0)
    totals.rejected = totals.rejected + choice.total - choice.kept
  end
  return totals
end

function Plan:steps()
  local steps = {}
  for _, file in ipairs(self.files) do
    if file.entry.choice.kept > 0 then
      table.insert(steps, { path = file.path, place = file.place, expected = file.text, edits = file:kept_edits() })
    end
  end
  return steps
end

function M.new(found_files)
  local plan = setmetatable({ files = {}, by_path = {} }, Plan)
  for index, found in ipairs(found_files) do
    time_slices.pause()
    plan.files[index] = new_file(found)
    plan.by_path[found.path] = plan.files[index]
  end
  return plan
end

return M
