jit.off(true, true)

local time_slices = require("time_slices")
local M = {}

local LONG_EDGE = 30
local MAIN_COLOR = 1
local COLORS = 8

local NODE, HEAD, UNCOMMITTED = "●", "◉", "○"
local LINE, DOTTED_LINE = "│", "┊"
local DASH, DOTTED_DASH = "─", "┈"
local DOWN, UP = "↓", "↑"
local LEFT_END = { child = "╰", parent = "╭", join = "├" }
local RIGHT_END = { child = "╯", parent = "╮", join = "┤" }
local BETWEEN = { child = "┴", parent = "┬", join = "┼" }

local pool = {}

local function cell(char, color, dotted)
  local by_color = pool[char] or {}
  pool[char] = by_color
  local key = dotted and -color or color
  by_color[key] = by_color[key] or { char, color, dotted = dotted or nil }
  return by_color[key]
end

local BLANK = cell(" ", 0)

local function node_char(graph, row)
  local commit = graph.commits[row]
  if commit.uncommitted then return UNCOMMITTED end
  return commit.hash == graph.head and HEAD or NODE
end

local function read_parents(graph, commit, row)
  local parents, seen = {}, {}
  for _, hash in ipairs(commit.parents) do
    if not seen[hash] then
      seen[hash] = true
      local parent = graph.row_of[hash]
      parents[#parents + 1] = parent and parent > row and parent or false
    end
  end
  return parents
end

local function index_commits(graph)
  for row, commit in ipairs(graph.commits) do
    graph.row_of[commit.hash] = graph.row_of[commit.hash] or row
    time_slices.pause()
  end
  for row, commit in ipairs(graph.commits) do
    graph.parents[row] = read_parents(graph, commit, row)
    time_slices.pause()
  end
end

local function add_trunk(graph, tip)
  local members, row = {}, tip
  while row and not graph.trunk_of[row] do
    members[#members + 1] = row
    row = graph.parents[row][1]
    time_slices.pause()
  end
  if #members == 0 then return end
  local trunk = row and graph.trunk_of[row]
  if not trunk or trunk.tip ~= row then
    trunk = { last = members[#members], column = #graph.trunks + 1 }
    graph.trunks[trunk.column] = trunk
  end
  trunk.tip = tip
  for _, member in ipairs(members) do
    graph.trunk_of[member] = trunk
  end
end

local function extend_trunks_to_uncommitted(graph)
  for row, commit in ipairs(graph.commits) do
    if not commit.uncommitted then return end
    local parent = graph.parents[row][1]
    local trunk = graph.trunk_of[parent]
    if trunk and trunk.tip == parent then
      trunk.tip = row
      graph.trunk_of[row] = trunk
    end
  end
end

local function find_trunks(graph, hashes)
  local near, far = {}, {}
  for _, hash in ipairs(hashes) do
    local row = graph.row_of[hash]
    if row then table.insert(row <= LONG_EDGE and near or far, row) end
  end
  for _, tips in ipairs({ near, far }) do
    for _, tip in ipairs(tips) do
      add_trunk(graph, tip)
    end
  end
  extend_trunks_to_uncommitted(graph)
end

local function reserved(graph, column)
  for _, trunk in ipairs(graph.trunks) do
    if trunk.column == column and graph.row >= trunk.tip - LONG_EDGE and graph.row <= trunk.last then return true end
  end
  return false
end

local function vacant(graph, column)
  return not graph.lanes[column] and (graph.vacant_from[column] or 0) <= graph.row
end

local function free_column(graph, start)
  local column = start
  while not vacant(graph, column) or reserved(graph, column) do
    column = column + 1
  end
  return column
end

local function trunk_column(graph, trunk)
  if not vacant(graph, trunk.column) then trunk.column = free_column(graph, 1) end
  return trunk.column
end

local function rank(lane)
  if not lane.first then return 3 end
  return lane.dotted and 2 or 1
end

local function column_waiting_for(graph, target)
  local trunk = graph.trunk_of[target]
  local best, best_rank
  for column = 1, graph.columns do
    local lane = graph.lanes[column]
    if lane and lane.target == target then
      local lane_rank = trunk and trunk.column == column and 0 or rank(lane)
      if not best or lane_rank < best_rank then
        best, best_rank = column, lane_rank
      end
    end
  end
  return best
end

local function node_column(graph)
  local waiting = column_waiting_for(graph, graph.row)
  local trunk = graph.trunk_of[graph.row]
  if trunk and waiting ~= trunk.column then return trunk_column(graph, trunk) end
  return waiting or free_column(graph, 1)
end

local function column_beside(graph, node)
  local right = free_column(graph, node + 1)
  if right <= graph.columns then return right end
  for left = node - 1, 1, -1 do
    if vacant(graph, left) and not reserved(graph, left) then return left end
  end
  return right
end

local function reach(node, ends)
  local low, high = node, node
  for column in pairs(ends) do
    low, high = math.min(low, column), math.max(high, column)
  end
  return low, high
end

local function column_outside(graph, node, ends)
  local low, high = reach(node, ends)
  local first = free_column(graph, 1)
  local column = first
  while column >= low and column <= high do
    column = free_column(graph, column + 1)
  end
  return column <= graph.columns and column or first
end

local function color_beside(graph, column)
  local left, before, right = graph.colors[column - 1], graph.colors[column], graph.colors[column + 1]
  local used, spare = {}, nil
  for other = 1, graph.columns do
    local lane = graph.lanes[other]
    if lane then used[lane.color] = true end
  end
  for color = MAIN_COLOR + 1, COLORS do
    if color ~= left and color ~= before and color ~= right then
      if not used[color] then return color end
      spare = spare or color
    end
  end
  return spare
end

local function color_at(graph, column, target, wanted)
  local trunk = graph.trunk_of[target]
  if trunk and trunk == graph.trunks[1] and trunk.column == column then return MAIN_COLOR end
  local clash = wanted == graph.colors[column - 1] or wanted == graph.colors[column + 1]
  return wanted and not clash and wanted or color_beside(graph, column)
end

local function occupy(graph, column, lane)
  graph.lanes[column] = lane
  graph.colors[column] = lane.color
  graph.columns = math.max(graph.columns, column)
end

local function release(graph, column, rows)
  graph.lanes[column] = nil
  graph.vacant_from[column] = graph.row + rows
end

local function cut(graph, lane)
  local before = lane.target - 1
  local edges = graph.returning[before] or {}
  graph.returning[before] = edges
  table.insert(edges, lane.first and 1 or #edges + 1, {
    child = graph.row,
    color = lane.color,
    first = lane.first,
    dotted = lane.dotted,
  })
  lane.mark = { row = graph.row + 1, char = DOWN, jump = lane.target }
  lane.target = nil
end

local function send_down(graph, column, lane)
  if not lane.target then
    lane.dotted = true
  elseif lane.target - graph.row > LONG_EDGE then
    cut(graph, lane)
  end
  lane.opened = graph.row
  occupy(graph, column, lane)
end

local function end_children(graph, node, ends)
  for column = 1, graph.columns do
    local lane = graph.lanes[column]
    if lane and lane.target == graph.row then
      release(graph, column, 1)
      if column ~= node then ends[column] = { kind = "child", color = lane.color, dotted = lane.dotted } end
    end
  end
end

local function merge_column(graph, node, target)
  local trunk = graph.trunk_of[target]
  local starts_trunk = trunk and trunk.tip == target and target - graph.row <= LONG_EDGE
  return starts_trunk and trunk_column(graph, trunk) or column_beside(graph, node)
end

local function send_to_merged(graph, node, target, ends)
  local column = column_waiting_for(graph, target)
  local lane = graph.lanes[column]
  if lane then
    lane.dotted = nil
    ends[column] = { kind = "join", color = lane.color }
    return
  end
  column = merge_column(graph, node, target)
  local color = color_at(graph, column, target)
  send_down(graph, column, { target = target or nil, color = color })
  ends[column] = { kind = "parent", color = color }
end

local function send_to_parents(graph, node, color, ends)
  local parents = graph.parents[graph.row]
  if #parents == 0 then return release(graph, node, 2) end
  local dotted = graph.commits[graph.row].uncommitted
  send_down(graph, node, { target = parents[1] or nil, color = color, first = true, dotted = dotted })
  for index = 2, #parents do
    send_to_merged(graph, node, parents[index], ends)
  end
end

local function returning_column(graph, node, edge, ends)
  local target = graph.row + 1
  local trunk = graph.trunk_of[target]
  local on_trunk = trunk and (edge.first and trunk == graph.trunk_of[edge.child] or not edge.first and trunk.tip == target)
  if on_trunk and column_waiting_for(graph, target) ~= trunk.column then return trunk_column(graph, trunk) end
  return column_outside(graph, node, ends)
end

local function bring_back(graph, node, ends)
  for _, edge in ipairs(graph.returning[graph.row] or {}) do
    local column = returning_column(graph, node, edge, ends)
    occupy(graph, column, {
      target = graph.row + 1,
      color = color_at(graph, column, graph.row + 1, edge.color),
      first = edge.first,
      dotted = edge.dotted,
      mark = { row = graph.row, char = UP, jump = edge.child },
    })
  end
end

local function draw_lanes(graph, ends, cells, jumps)
  for column = 1, graph.columns do
    local lane = graph.lanes[column]
    local at = 2 * column - 1
    if lane and lane.mark and lane.mark.row == graph.row then
      cells[at] = cell(lane.mark.char, lane.color, lane.dotted)
      jumps[at] = lane.mark.jump
    elseif lane and not ends[column] then
      cells[at] = cell(lane.dotted and DOTTED_LINE or LINE, lane.color, lane.dotted)
    end
  end
end

local function draw_side(cells, ends, node, farthest, chars)
  local step = farthest > node and -1 or 1
  local color, dotted = 0, true
  for column = farthest, node - step, step do
    local at, stop = 2 * column - 1, ends[column]
    if stop then
      color, dotted = stop.color, dotted and stop.dotted
      cells[at] = cell((column == farthest and chars or BETWEEN)[stop.kind], color, stop.dotted)
    end
    local dash = cell(dotted and DOTTED_DASH or DASH, color, dotted)
    if cells[at] == BLANK then cells[at] = dash end
    cells[at + step] = dash
  end
end

local function blank_cells(width)
  local cells = {}
  for at = 1, width do
    cells[at] = BLANK
  end
  return cells
end

local function trim(cells)
  while cells[#cells] == BLANK do
    cells[#cells] = nil
  end
end

local function draw(graph, node, color, ends)
  local low, high = reach(node, ends)
  local cells, jumps = blank_cells(2 * graph.columns - 1), {}
  draw_lanes(graph, ends, cells, jumps)
  if low < node then draw_side(cells, ends, node, low, LEFT_END) end
  if high > node then draw_side(cells, ends, node, high, RIGHT_END) end
  cells[2 * node - 1] = cell(node_char(graph, graph.row), color)
  trim(cells)
  return { cells = cells, node = 2 * node - 1, color = color, jumps = jumps }
end

local function close_lanes(graph)
  local columns = 0
  for column = 1, graph.columns do
    local lane = graph.lanes[column]
    if lane and not lane.target and lane.opened < graph.row then
      release(graph, column, 2)
    elseif lane then
      columns = column
    end
  end
  graph.columns = columns
end

local function place(graph, row)
  graph.row = row
  local node, ends = node_column(graph), {}
  local lane = graph.lanes[node]
  local color = color_at(graph, node, row, lane and lane.color)
  graph.colors[node] = color
  graph.columns = math.max(graph.columns, node)
  end_children(graph, node, ends)
  send_to_parents(graph, node, color, ends)
  bring_back(graph, node, ends)
  local drawn = draw(graph, node, color, ends)
  close_lanes(graph)
  return drawn
end

local function plain(graph)
  local rows = {}
  for row = 1, #graph.commits do
    rows[row] = { cells = { cell(node_char(graph, row), MAIN_COLOR) }, node = 1, color = MAIN_COLOR, jumps = {} }
    time_slices.pause()
  end
  return rows
end

local function connected(graph, first)
  local rows = {}
  index_commits(graph)
  find_trunks(graph, first)
  for row = 1, #graph.commits do
    rows[row] = place(graph, row)
    time_slices.pause()
  end
  return rows
end

function M.layout(commits, opts)
  opts = opts or {}
  local graph = {
    commits = commits,
    head = opts.head,
    row_of = {},
    parents = {},
    trunks = {},
    trunk_of = {},
    lanes = {},
    columns = 0,
    colors = {},
    vacant_from = {},
    returning = {},
  }
  local rows = opts.edges == false and plain(graph) or connected(graph, opts.first or {})
  local width = 0
  for _, row in ipairs(rows) do
    width = math.max(width, #row.cells)
  end
  return { rows = rows, width = width }
end

return M
