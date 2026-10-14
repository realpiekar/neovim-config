local M = {}

local ranks = {
  class = 1, struct = 1, enum = 1, protocol = 1, trait = 1, interface = 1, actor = 1, type = 1, object = 1,
  table = 1, view = 1,
  ["function"] = 2, procedure = 2, macro = 2, module = 2, namespace = 2,
  method = 3,
}
local last_rank = 4

M.section_count = 2 * last_rank
M.all_sections = vim.fn.range(1, M.section_count)
M.type_sections = { 1, 1 + last_rank }

function M.rank(kind)
  return ranks[kind] or last_rank
end

function M.section(kind, in_tests)
  return M.rank(kind) + (in_tests and last_rank or 0)
end

function M.is_type(kind)
  return M.rank(kind) == 1
end

function M.is_member(kind)
  return kind == "field" or kind == "property" or kind == "case"
end

function M.needs_owner(kind)
  return M.is_member(kind) or kind == "method"
end

return M
