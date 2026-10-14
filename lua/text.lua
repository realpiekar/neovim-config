local api, fn = vim.api, vim.fn
local M = {}

function M.width(text)
  return text:find("[\128-\255]") and api.nvim_strwidth(text) or #text
end

function M.take(text, width)
  if not text:find("[\128-\255]") then
    width = math.max(0, width)
    return text:sub(1, width), text:sub(width + 1)
  end
  local used, stop = 0, 0
  for _, char in ipairs(fn.split(text, "\\zs")) do
    used = used + api.nvim_strwidth(char)
    if used > width then
      break
    end
    stop = stop + #char
  end
  return text:sub(1, stop), text:sub(stop + 1)
end

function M.fit(text, width)
  if M.width(text) <= width then
    return text
  end
  return width < 1 and "" or (M.take(text, width - 1)) .. "…"
end

function M.pad(text, width)
  return text .. (" "):rep(width - M.width(text))
end

function M.shorten(text, width)
  if M.width(text) <= width then
    return text
  end
  local head = M.take(text, math.ceil((width - 1) / 2))
  local tail = fn.reverse(fn.split(text, "\\zs"))
  tail = M.take(table.concat(tail), width - 1 - M.width(head))
  return head .. "…" .. table.concat(fn.reverse(fn.split(tail, "\\zs")))
end

function M.clean(text)
  if not text:find("%c") then
    return text
  end
  text = text:gsub("\27%[[%d;?]*%a", ""):gsub("\t", "    "):gsub("\r+$", ""):gsub("^.*\r", "")
  return (text:gsub("%c", " "))
end

function M.plural(count, one, many)
  return count .. " " .. (count == 1 and one or many or one .. "s")
end

function M.only_lf(text)
  return text:find("\n", 1, true) and not text:find("\r\n", 1, true)
end

function M.only_crlf(text)
  return text:find("\r\n", 1, true) and not ("\n" .. text):find("[^\r]\n")
end

function M.name_buffer(buf, title)
  while fn.bufexists(title) == 1 do
    title = title .. " "
  end
  api.nvim_buf_set_name(buf, title)
end

return M
