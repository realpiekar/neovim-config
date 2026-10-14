local M = {}

local kind, name, container, place = 1, 2, 3, 4

local choose_fields = ([[
set -f
case "$FZF_QUERY" in
  *[!\ ]\ * | */*) fields=%s ;;
  *[.:\#]*) fields=%s ;;
  *) fields=%s ;;
esac
case "$FZF_QUERY" in
  */*) ;;
  *) IFS=" .:#" ;;
esac
set -- $FZF_QUERY
IFS=" "
set -- $*
printf "%%s" "change-nth($fields)+search:$*"
]]):format(
  table.concat({ name, container, place, kind }, ","),
  table.concat({ name, container }, ","),
  name
)

function M.fields()
  return {
    ["--multi"] = true,
    ["--delimiter"] = "\t",
    ["--nth"] = table.concat({ name, container, place }, ","),
    ["--tabstop"] = "1",
    ["--tiebreak"] = "chunk,index",
  }
end

function M.binding()
  local transform = "sh -c " .. vim.fn.shellescape(choose_fields)
  return "--bind=" .. vim.fn.shellescape("start,change:+transform:" .. transform)
end

return M
