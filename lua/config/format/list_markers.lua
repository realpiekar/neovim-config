local M = {}

local marks = {
  list_marker_star = "%*", list_marker_minus = "%-", list_marker_plus = "%+",
  list_marker_dot = "%.", list_marker_parenthesis = "%)",
}

local function marker_of(item, lines)
  for child in item:iter_children() do
    local mark = marks[child:type()]
    if mark then
      local row, column = child:range()
      return { lnum = row + 1, column = lines[row + 1]:find(mark, column + 1) }
    end
  end
end

local function lists_in(lines)
  local lists, by_node = {}, {}
  local function visit(node, list)
    if node:type() == "list" then
      local before = node:prev_named_sibling()
      list = before and by_node[before:id()]
      if not list then
        list = {}
        lists[#lists + 1] = list
      end
      by_node[node:id()] = list
    elseif node:type() == "list_item" then
      list[#list + 1] = marker_of(node, lines)
    end
    for child in node:iter_children() do
      visit(child, list)
    end
  end
  local parser = vim.treesitter.get_string_parser(table.concat(lines, "\n") .. "\n", "markdown")
  visit(parser:parse()[1]:root())
  return lists
end

local function replace_byte(line, column, byte)
  return line:sub(1, column - 1) .. byte .. line:sub(column + 1)
end

function M.keep_in_unfinished_lists(lines, formatted, is_formatted)
  local kept, new_lists = vim.list_slice(formatted), lists_in(formatted)
  for index, list in ipairs(lists_in(lines)) do
    local new_list = new_lists[index] or {}
    local is_finished = vim.iter(list):all(function(marker)
      return is_formatted(marker.lnum)
    end)
    for position, marker in ipairs(not is_finished and #list == #new_list and list or {}) do
      local new = new_list[position]
      local byte = lines[marker.lnum]:sub(marker.column, marker.column)
      kept[new.lnum] = replace_byte(kept[new.lnum], new.column, byte)
    end
  end
  return kept
end

return M
