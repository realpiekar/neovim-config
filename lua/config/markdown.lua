vim.keymap.set("n", "<leader>cm", function()
  require("markdown.preview").toggle()
end, { desc = "Markdown Preview" })

local markdown_links_ns = vim.api.nvim_create_namespace("markdown_ref_links")
local function markdown_links(buf)
  vim.api.nvim_buf_clear_namespace(buf, markdown_links_ns, 0, -1)
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  local defs = {}
  for _, line in ipairs(lines) do
    local label, url = line:match("^%s*%[([^%]]+)%]:%s*<?([^%s>]+)")
    local footnote = label and label:sub(1, 1) == "^" and not url:find("://", 1, true)
    if label and not footnote and not defs[label:lower()] then
      defs[label:lower()] = url
    end
  end
  if next(defs) == nil then
    return
  end
  for row, line in ipairs(lines) do
    local init = line:match("^%s*%[[^%]]+%]:") and #line + 1 or 1
    while true do
      local s, e, text = line:find("%[([^%[%]]+)%]", init)
      if not s then
        break
      end
      local stop, label, label_end = e, line:match("^%[([^%[%]]*)%]()", e + 1)
      if label then
        stop = label_end - 1
      end
      local url = line:sub(s - 1, s - 1) ~= "[" and line:sub(e + 1, e + 1) ~= "("
        and defs[(label and label ~= "" and label or text):lower()]
      if url then
        vim.api.nvim_buf_set_extmark(buf, markdown_links_ns, row - 1, s - 1, { end_col = stop, url = url })
      end
      init = stop + 1
    end
  end
end

vim.api.nvim_create_autocmd({ "TextChanged", "InsertLeave" }, {
  callback = function(args)
    if vim.bo[args.buf].filetype == "markdown" then
      markdown_links(args.buf)
    end
  end,
})
vim.api.nvim_create_autocmd("FileType", {
  pattern = { "markdown", "text" },
  callback = function(args)
    vim.opt_local.linebreak = true
    if args.match == "markdown" then
      markdown_links(args.buf)
      vim.keymap.set("n", "<C-LeftMouse>", "<LeftMouse>gx", { buffer = args.buf, remap = true, desc = "Open Link" })
      vim.schedule(function()
        if vim.api.nvim_buf_is_valid(args.buf) and vim.bo[args.buf].filetype == "markdown" then
          vim.treesitter.stop(args.buf)
          vim.bo[args.buf].syntax = "OFF"
        end
      end)
    end
  end,
})
