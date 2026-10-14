local M = {}

function M.menu(items, opts)
  require("popup.menu").open(items, opts)
end

function M.dialog(opts)
  return require("popup.dialog").open(opts)
end

function M.wait_for_answer(opts)
  return require("popup.dialog").wait_for_answer(opts)
end

function M.prompt(opts)
  require("popup.prompt").ask(opts)
end

function M.editor(opts)
  require("popup.editor").ask(opts)
end

return M
