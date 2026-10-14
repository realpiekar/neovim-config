local actions = require("git.actions")
local input = require("git.window.input")
local mouse = require("git.window.mouse")
local M = {}

local ignored_mouse = {
  "<MiddleMouse>", "<3-LeftMouse>", "<4-LeftMouse>", "<RightDrag>", "<RightRelease>", "<2-RightMouse>",
}
local sideways = { h = false, l = true, ["<Left>"] = false, ["<Right>"] = true }

local function ignore() end

local function mapper(buf)
  return function(modes, key, action, desc)
    vim.keymap.set(modes, key, action, { buffer = buf, nowait = true, desc = desc })
  end
end

local function bind_commit(window, map, modes)
  for _, key in ipairs({ "<C-s>", "<C-CR>" }) do
    map(modes, key, function()
      actions.run("commit_now", window)
    end, "Commit")
  end
end

local function bind_columns(window, map)
  map("n", "<Tab>", function()
    input.next_column(window, 1)
  end, "Next column")
  map("n", "<S-Tab>", function()
    input.next_column(window, -1)
  end, "Previous column")
end

local function bind_handlers(window, map, modes, handlers)
  for key, handle in pairs(handlers) do
    map(modes, key, function()
      handle(window, key)
    end)
  end
end

local function bind_mouse(window, map)
  bind_handlers(window, map, { "n", "x" }, mouse.presses)
  bind_handlers(window, map, { "n", "x" }, mouse.motions)
end

local function bind_actions(window, map)
  for id, action in pairs(actions.actions) do
    for _, key in ipairs(action.direct or {}) do
      map("n", key, function()
        window.menu_at = "cursor"
        actions.run(id, window)
      end, action.help)
    end
  end
end

local function bind_pane(window, pane)
  local map = mapper(pane.buf)
  bind_actions(window, map)
  map("x", "m", function()
    input.menu_here(window, "cursor")
  end, "Menu")
  for key, right in pairs(sideways) do
    map("n", key, function()
      input.step_sideways(window, right)
    end, right and "Parent commit, unfold" or "Child commit, fold")
  end
  if pane == window.files then
    bind_commit(window, map, "n")
  end
  bind_columns(window, map)
  bind_mouse(window, map)
  for _, key in ipairs(ignored_mouse) do
    map({ "n", "x" }, key, ignore)
  end
end

local function bind_editor(window)
  local map = mapper(window.editor.buf)
  bind_commit(window, map, { "n", "i", "x" })
  for key, id in pairs({ q = "close", ["g?"] = "help" }) do
    map("n", key, function()
      actions.run(id, window)
    end, actions.actions[id].help)
  end
  bind_columns(window, map)
  bind_mouse(window, map)
  bind_handlers(window, map, "i", mouse.motions)
  for key in pairs(mouse.presses) do
    map("i", key, function()
      mouse.press_while_typing(window, key)
    end)
  end
  map({ "n", "i", "x" }, "<2-RightMouse>", ignore)
end

function M.bind(window)
  for _, pane in ipairs({ window.tree, window.log, window.files, window.info, window.banner }) do
    bind_pane(window, pane)
  end
  bind_editor(window)
end

return M
