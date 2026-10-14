local M = {}
local api = vim.api

local tab_width = 4
local max_syntax_lines = 1000
local max_syntax_line_length = 500
local max_cached_blocks = 500
local max_cached_bytes = 500000

local aliases = {
  sh = "bash", shell = "bash", console = "bash", ["shell-session"] = "bash", shellsession = "bash",
  ["sh-session"] = "bash", ["bash-session"] = "bash",
  js = "javascript", mjs = "javascript", cjs = "javascript", node = "javascript", jsx = "javascriptreact",
  ts = "typescript", mts = "typescript", cts = "typescript", tsx = "typescriptreact",
  py = "python", python3 = "python", yml = "yaml", json = "jsonc", rb = "ruby", rs = "rust", golang = "go", md = "markdown",
  ["c++"] = "cpp", cc = "cpp", cxx = "cpp", ["c#"] = "cs", csharp = "cs", ["objective-c"] = "objc", kt = "kotlin",
  powershell = "ps1", pwsh = "ps1", batch = "dosbatch", bat = "dosbatch", cmd = "dosbatch",
  docker = "dockerfile", makefile = "make", tf = "terraform", viml = "vim", vimscript = "vim", ini = "dosini", patch = "diff",
  postgres = "sql", postgresql = "sql", psql = "sql", sqlite = "sql",
  text = false, txt = false, plain = false, plaintext = false,
}

local not_languages = {
  ["2html"] = true, colortest = true, hitest = true, manual = true, nosyntax = true, syncolor = true, synload = true,
  syntax = true, whitespace = true,
}
local hidden_captures = { spell = true, nospell = true, conceal = true }
local plain_groups = { Normal = true, Ignore = true, Error = true }
local shared_options = { "cpoptions", "foldignore", "isident" }

local before_syntax = {
  bash = "let g:sh_no_error = 1",
  diff = "call setline(1, '@@ -1 +1 @@')",
  jsonc = "let g:vim_json_warnings = 0",
}
local after_syntax = {
  jsonc = [[
    syntax clear jsonKeyword jsonString
    syntax region jsonKeyword start=/"/ end=/"\ze[[:blank:]\r\n]*\:/ contained
    syntax region jsonString oneline start=/"/ skip=/\\\\\|\\"/ end=/"/ contains=jsonEscape contained
  ]],
}

local engines, helpers, releasing = {}, {}, false
local recent, older, surroundings

local function without_events(action)
  local ignored = vim.o.eventignore
  vim.o.eventignore = "all"
  local ok, result = pcall(action)
  vim.o.eventignore = ignored
  if not ok then
    error(result, 0)
  end
  return result
end

local function release()
  releasing = false
  if next(helpers) == nil then
    return
  end
  without_events(function()
    for name, item in pairs(helpers) do
      if not api.nvim_buf_is_valid(item.buf) or pcall(api.nvim_buf_delete, item.buf, { force = true }) then
        helpers[name] = nil
      end
    end
  end)
end

local function source_syntax(name)
  local options = {}
  for _, option in ipairs(shared_options) do
    options[option] = vim.go[option]
  end
  vim.cmd("let b:globals = copy(g:)")
  local ok, message = pcall(function()
    vim.cmd(before_syntax[name] or "")
    for _, part in ipairs(vim.split(name, ".", { plain = true })) do
      vim.cmd(("silent runtime! syntax/%s.vim syntax/%s.lua syntax/%s/*.vim syntax/%s/*.lua"):format(part, part, part, part))
    end
    api.nvim_exec2(after_syntax[name] or "", {})
    vim.cmd("syntax sync fromstart")
  end)
  api.nvim_exec2([[
    for b:name in keys(filter(copy(g:), 'v:key !~ "#" && !has_key(b:globals, v:key)'))
      unlockvar g:[b:name]
      unlet g:[b:name]
    endfor
    for b:name in keys(filter(copy(b:globals), '!has_key(g:, v:key) || g:[v:key] isnot v:val'))
      let g:[b:name] = b:globals[b:name]
    endfor
  ]], {})
  for option, value in pairs(options) do
    if vim.go[option] ~= value then
      vim.go[option] = value
    end
  end
  if not ok then
    error(message, 0)
  end
end

local function source_apart(name)
  local before = api.nvim_get_hl(0, {})
  local ok, message = pcall(source_syntax, name)
  local groups, undo = api.nvim_get_hl(0, {}), {}
  for group, spec in pairs(groups) do
    local old = before[group]
    if not old or next(old) == nil then
      if spec.link then
        undo[#undo + 1] = ("highlight! default link %s NONE\nhighlight clear %s"):format(group, group)
      end
    elseif not vim.deep_equal(old, spec) then
      old.default, groups[group] = nil, old
      api.nvim_set_hl(0, group, old)
    end
  end
  api.nvim_exec2(table.concat(undo, "\n"), {})
  if not ok then
    error(message, 0)
  end
  return groups
end

local function helper(name)
  if not releasing then
    releasing = true
    vim.schedule(release)
  end
  if helpers[name] and api.nvim_buf_is_valid(helpers[name].buf) then
    return helpers[name]
  end
  local buf = api.nvim_create_buf(false, true)
  local ok, groups = pcall(function()
    vim.bo[buf].undolevels = -1
    vim.bo[buf].synmaxcol = 0
    return api.nvim_buf_call(buf, function()
      return source_apart(name)
    end)
  end)
  if not ok then
    api.nvim_buf_delete(buf, { force = true })
    error(groups, 0)
  end
  helpers[name] = { buf = buf, groups = groups, shown = { [0] = false } }
  return helpers[name]
end

local function shown_group(groups, id)
  local name = vim.fn.synIDattr(id, "name")
  for _ = 1, 100 do
    local spec = groups[name]
    if not spec or not spec.link then
      return spec and next(spec) and not plain_groups[name] and name or false
    end
    name = spec.link
  end
  return false
end

local function syntax_runs(lines, name)
  if #lines > max_syntax_lines then
    return {}
  end
  local texts = {}
  for row, line in ipairs(lines) do
    texts[row] = #line > max_syntax_line_length and vim.fn.strchars(line) > max_syntax_line_length and "" or line
  end
  return without_events(function()
    local current, rows = helper(name), {}
    api.nvim_buf_set_lines(current.buf, 0, -1, false, texts)
    api.nvim_buf_call(current.buf, function()
      local syn_id, shown = vim.fn.synID, current.shown
      for row, line in ipairs(texts) do
        local runs, last = {}, nil
        for col = 1, #line do
          local id = syn_id(row, col, 1)
          local group = shown[id]
          if group == nil then
            group = shown_group(current.groups, id)
            shown[id] = group
          end
          if group ~= last then
            last = group
            runs[#runs + 1] = { hl = group and { group } or nil }
          end
          runs[#runs].stop = col
        end
        rows[row] = runs
      end
    end)
    return rows
  end)
end

local function add_marks(rows, lines, region, range, group, rank)
  local first_row, first, last_row, last = range[1], range[2], range[4], range[5]
  if region[1] > first_row or region[1] == first_row and region[2] > first then
    first_row, first = region[1], region[2]
  end
  if region[4] < last_row or region[4] == last_row and region[5] < last then
    last_row, last = region[4], region[5]
  end
  for row = first_row, math.min(last_row, #lines - 1) do
    local length = #lines[row + 1]
    local from, to = row == first_row and first or 0, row == last_row and math.min(last, length) or length
    if from < to then
      rows[row + 1] = rows[row + 1] or {}
      table.insert(rows[row + 1], { from = from, to = to, group = group, rank = rank })
    end
  end
end

local function layered_runs(marks, length)
  table.sort(marks, function(a, b)
    return a.from < b.from
  end)
  local runs, active, position, upcoming = {}, {}, 0, 1
  while position < length do
    for i = #active, 1, -1 do
      if active[i].to <= position then
        table.remove(active, i)
      end
    end
    while marks[upcoming] and marks[upcoming].from <= position do
      local mark, slot = marks[upcoming], #active + 1
      while slot > 1 and active[slot - 1].rank > mark.rank do
        slot = slot - 1
      end
      table.insert(active, slot, mark)
      upcoming = upcoming + 1
    end
    local stop = marks[upcoming] and math.min(marks[upcoming].from, length) or length
    local hl = {}
    for i, mark in ipairs(active) do
      stop, hl[i] = math.min(stop, mark.to), mark.group
    end
    runs[#runs + 1] = { stop = stop, hl = hl[1] and hl or nil }
    position = stop
  end
  return runs
end

local function treesitter_runs(lines, language)
  local text, rows, queries, order = table.concat(lines, "\n"), {}, {}, 0
  local parser = vim.treesitter.get_string_parser(text, language)
  parser:parse(true)
  parser:for_each_tree(function(tree, child)
    local lang = child:lang()
    if queries[lang] == nil then
      local ok, query = pcall(vim.treesitter.query.get, lang, "highlights")
      queries[lang] = ok and query or false
    end
    local query = queries[lang]
    if not query then
      return
    end
    local regions = tree:included_ranges(true)
    for id, node, metadata in query:iter_captures(tree:root(), text) do
      local name = query.captures[id]
      if not hidden_captures[name] and name:sub(1, 1) ~= "_" then
        order = order + 1
        local range = vim.treesitter.get_range(node, text, metadata[id])
        local priority = tonumber(metadata.priority or metadata[id] and metadata[id].priority) or vim.hl.priorities.treesitter
        for _, region in ipairs(regions) do
          add_marks(rows, lines, region, range, "@" .. name .. "." .. lang, priority * 1e9 + order)
        end
      end
    end
  end)
  for row, marks in pairs(rows) do
    rows[row] = layered_runs(marks, #lines[row])
  end
  return rows
end

local function treesitter_language(name)
  for _, lang in ipairs({ vim.treesitter.language.get_lang(name) or name, name }) do
    local ok, added = pcall(vim.treesitter.language.add, lang)
    if ok and added and #vim.treesitter.query.get_files(lang, "highlights") > 0 then
      return lang
    end
  end
end

local function has_syntax(name)
  for _, part in ipairs(vim.split(name, ".", { plain = true })) do
    if not_languages[part] or #api.nvim_get_runtime_file("syntax/" .. part .. ".vim", false) == 0 then
      return false
    end
  end
  return true
end

local function find_engine(name)
  if aliases[name] ~= nil then
    name = aliases[name]
  end
  if not name then
    return { run = function() return {} end }
  end
  local lang = treesitter_language(name)
  if lang then
    return { run = treesitter_runs, name = lang }
  end
  return has_syntax(name) and { run = syntax_runs, name = name } or nil
end

local function engine_for(name)
  if not engines[name] then
    local engine = find_engine(name)
    if not engine then
      local ok, filetype = pcall(vim.filetype.match, { filename = "/x." .. name })
      engine = ok and filetype and find_engine(filetype)
    end
    engines[name] = engine or find_engine("text")
  end
  return engines[name]
end

local function tab_stops(line)
  local stops, column = {}, 0
  for text in line:gmatch("([^\t]*)\t") do
    column = column + api.nvim_strwidth(text)
    local width = tab_width - column % tab_width
    stops[#stops + 1] = (" "):rep(width)
    column = column + width
  end
  return stops
end

local function spans(text, line, runs)
  local stops = line:find("\t", 1, true) and tab_stops(line)
  local wide, tab = line:find("[\128-\255]"), 0
  local result, position = {}, 0
  local function add(stop, hl)
    if wide and stop < #line then
      stop = stop + vim.str_utf_start(line, stop + 1)
    end
    if stop > position then
      local part = text:sub(position + 1, stop)
      if stops then
        part = part:gsub("\t", function()
          tab = tab + 1
          return stops[tab]
        end)
      end
      result[#result + 1] = { text = part, hl = hl }
      position = stop
    end
  end
  for _, run in ipairs(runs) do
    add(run.stop, run.hl)
  end
  add(#line)
  return result
end

local function build(texts, lines, rows)
  local result = {}
  for row, text in ipairs(texts) do
    result[row] = spans(text, lines[row], rows[row] or {})
  end
  return result
end

local function copy(rows)
  local result = {}
  for row, line in ipairs(rows) do
    result[row] = {}
    for i, span in ipairs(line) do
      result[row][i] = { text = span.text, hl = span.hl and { unpack(span.hl) } }
    end
  end
  return result
end

local function forget()
  recent, older, engines = { blocks = {}, count = 0, bytes = 0 }, { blocks = {} }, {}
  release()
end

local function remember(key, rows)
  if recent.count >= max_cached_blocks or recent.bytes >= max_cached_bytes then
    older, recent = recent, { blocks = {}, count = 0, bytes = 0 }
  end
  recent.blocks[key], recent.count, recent.bytes = rows, recent.count + 1, recent.bytes + #key
end

local function recall(key)
  local current = ("%s\n%s\n%s"):format(vim.g.colors_name, vim.o.background, vim.o.runtimepath)
  if surroundings ~= current then
    surroundings = current
    forget()
  end
  local rows = recent.blocks[key]
  if not rows and older.blocks[key] then
    rows = older.blocks[key]
    remember(key, rows)
  end
  return rows
end

function M.render(lines, language)
  local name = type(language) == "string" and language:lower():match("^[%s{.]*([%w_+#.-]+)") or "text"
  local texts, clean = {}, {}
  for row, line in ipairs(lines) do
    texts[row], clean[row] = line:gsub("\n", "\0"), line:gsub("[%z\n]", " ")
  end
  local key = ("%s %d\n"):format(name, #texts) .. table.concat(texts, "\n")
  local rows = recall(key)
  if not rows then
    local ok, runs = pcall(function()
      local engine = engine_for(name)
      return engine.run(clean, engine.name)
    end)
    rows = build(texts, clean, ok and runs or {})
    if ok then
      remember(key, rows)
    end
  end
  return copy(rows)
end

return M
