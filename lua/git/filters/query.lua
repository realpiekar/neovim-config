local M = {}

local seconds_in_day = 86400

function M.for_log(filter)
  local date, branch = filter.date or {}, filter.branch
  return {
    text = filter.text, user = filter.user, path = filter.path, since = date.since, until_ = date.until_,
    refs = branch and { branch.ref } or nil,
  }
end

function M.looks_like_hash(text)
  return #text >= 4 and #text <= 64 and not text:find("%X")
end

function M.clean_path(text)
  return (text:gsub("^%./", ""):gsub("/+$", ""))
end

function M.branches(refs)
  local names, by_name = {}, {}
  for _, group in ipairs({ refs.locals, refs.remotes }) do
    for _, branch in ipairs(group) do
      names[#names + 1] = branch.name
      by_name[branch.name] = by_name[branch.name] or branch
    end
  end
  return names, by_name
end

function M.authors(commits)
  local counts = {}
  for _, commit in ipairs(commits) do
    counts[commit.author] = (counts[commit.author] or 0) + 1
  end
  local names = vim.tbl_keys(counts)
  table.sort(names, function(a, b)
    return counts[a] > counts[b] or counts[a] == counts[b] and a < b
  end)
  return names
end

local function split_days(text)
  local first, last = text:match("^(%S+)%s*%-?%-?%s*(%S*)$")
  return first, last ~= "" and last or first
end

local function is_day(text)
  local year, month, day = text:match("^(%d%d%d%d)%-(%d%d?)%-(%d%d?)$")
  local time = year and os.time({ year = year, month = month, day = day })
  return time and tonumber(os.date("%m", time)) == tonumber(month)
end

function M.days_problem(text)
  local first, last = split_days(text)
  if not first then
    return "Write one day or two: 2026-01-31 2026-02-15"
  end
  for _, day in ipairs({ first, last }) do
    if not is_day(day) then
      return day .. " is not a day like 2026-01-31"
    end
  end
end

function M.days(text)
  local first, last = split_days(text)
  return { label = first == last and first or first .. " to " .. last, since = first, until_ = last }
end

function M.last_days(label, count)
  return { label = label, since = os.time() - count * seconds_in_day }
end

return M
