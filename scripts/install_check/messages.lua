local errors_file = vim.env.ERRORS_FILE
local error_kinds = { emsg = true, echoerr = true, lua_error = true, rpc_error = true }
local error_highlight = vim.api.nvim_get_hl_id_by_name("ErrorMsg")

local function is_error(kind, chunks)
  return error_kinds[kind] or vim.iter(chunks):any(function(chunk)
    return chunk[3] == error_highlight
  end)
end

local function text_of(chunks)
  return vim.iter(chunks):map(function(chunk)
    return chunk[2]
  end):join("")
end

local function record_errors(event, kind, chunks)
  if event == "msg_show" and is_error(kind, chunks) then
    local file = assert(io.open(errors_file, "a"))
    file:write(text_of(chunks), "\n")
    file:close()
  end
end

local namespace = vim.api.nvim_create_namespace("install_check")
vim.ui_attach(namespace, { ext_messages = true, set_cmdheight = false }, record_errors)
