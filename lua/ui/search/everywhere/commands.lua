local M = {}

local hidden_descriptions = { "^$", "^which_key_ignore$", "^vim%.lsp", "^:" }
local hidden_keys = { "^<Plug>", "Mouse>$", "Drag>$", "Release>$", "<ScrollWheel" }

local function matches_any(text, patterns)
  return vim.iter(patterns):any(function(pattern)
    return text:find(pattern) ~= nil
  end)
end

local function is_shown(mapping)
  return not matches_any(mapping.desc or "", hidden_descriptions) and not matches_any(mapping.lhs, hidden_keys)
end

local function shown_keys(keys)
  if vim.g.mapleader == " " then
    keys = keys:gsub("^ ", "<leader>")
  end
  return keys
end

local function definition_of(mapping)
  if mapping.callback then
    local info = debug.getinfo(mapping.callback, "S")
    return ("%s:%d"):format(vim.fn.fnamemodify(info.source:gsub("^@", ""), ":~"), info.linedefined)
  end
  return mapping.rhs
end

local function from_mappings(buf)
  local commands, seen = {}, {}
  for _, mappings in ipairs({ vim.api.nvim_buf_get_keymap(buf, "n"), vim.api.nvim_get_keymap("n") }) do
    for _, mapping in ipairs(mappings) do
      if is_shown(mapping) and not seen[mapping.lhs] then
        table.insert(commands, {
          title = mapping.desc, keys = shown_keys(mapping.lhs), definition = definition_of(mapping),
          run = function()
            vim.api.nvim_feedkeys(vim.keycode(mapping.lhs), "m", false)
          end,
        })
      end
      seen[mapping.lhs] = true
    end
  end
  return commands
end

local function run_command(name, arguments)
  if arguments == "1" or arguments == "+" then
    vim.api.nvim_feedkeys(":" .. name .. " ", "n", false)
  else
    vim.cmd(name)
  end
end

local function from_user_commands(buf)
  local defined = vim.tbl_extend("force", vim.api.nvim_get_commands({}), vim.api.nvim_buf_get_commands(buf, {}))
  defined[true] = nil
  return vim.iter(defined):map(function(name, command)
    return {
      title = name, keys = ":" .. name, definition = command.definition,
      run = function()
        run_command(name, command.nargs)
      end,
    }
  end):totable()
end

function M.read(buf)
  local commands = vim.list_extend(from_mappings(buf), from_user_commands(buf))
  table.sort(commands, function(a, b)
    if a.title:lower() ~= b.title:lower() then
      return a.title:lower() < b.title:lower()
    end
    return a.keys < b.keys
  end)
  return commands
end

return M
