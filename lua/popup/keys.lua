local fn = vim.fn
local M = {}

local key_names = { CR = "Enter", ["Shift+CR"] = "Shift+Enter", BS = "Backspace", LeftRelease = "Click" }

local function nothing() end

function M.hint(key)
  return ((key or ""):gsub("<(.-)>", function(name)
    name = name:gsub("C%-", "Ctrl+"):gsub("S%-", "Shift+"):gsub("[MA]%-", "Alt+")
    return key_names[name] or (name:gsub("%+%l$", string.upper))
  end))
end

function M.commands()
  local keys = { "<Space>", "<C-Space>", "<BS>", "<Del>", "<Insert>", "<Tab>", "<S-Tab>", "<F1>", "<C-^>", "<C-]>", "<C-\\>" }
  for code = 33, 126 do
    keys[#keys + 1] = code == 60 and "<lt>" or string.char(code)
  end
  for letter in ("abdefghjklnopqrstuvwxy"):gmatch(".") do
    keys[#keys + 1] = "<C-" .. letter .. ">"
  end
  return keys
end

function M.bind(buf, modes, keys, action)
  for _, key in ipairs(keys) do
    vim.keymap.set(modes, key, action, { buffer = buf, nowait = true })
  end
end

function M.ignore(buf, modes, keys)
  M.bind(buf, modes, keys, nothing)
end

local function by_first_letter(choices)
  local groups = {}
  for _, choice in ipairs(choices) do
    local letter = fn.tolower(fn.matchstr(choice.label, "[[:lower:][:upper:]]"))
    if letter ~= "" then
      groups[letter] = groups[letter] or {}
      table.insert(groups[letter], choice)
    end
  end
  return groups
end

local function next_after(current, choices)
  for index, choice in ipairs(choices) do
    if choice == current then
      return choices[index % #choices + 1]
    end
  end
  return choices[1]
end

function M.bind_first_letters(popup, choices)
  for letter, sharing in pairs(by_first_letter(choices)) do
    M.bind(popup.buf, "n", { letter }, function()
      if #sharing == 1 then
        popup:choose(sharing[1])
      else
        popup:highlight(next_after(popup:highlighted(), sharing))
      end
    end)
  end
end

return M
