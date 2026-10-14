local M = {}

local function clicked_index(list)
  local mouse = vim.fn.getmousepos()
  if mouse.winid ~= list.win.win or mouse.line == 0 then
    return
  end
  local topline = vim.api.nvim_win_call(mouse.winid, vim.fn.winsaveview).topline
  local index = list:row2idx(mouse.line - topline + 1)
  if index >= 1 and index <= list:count() then
    return index
  end
end

local function only_visible_child(node, visible)
  local only
  for _, child in pairs(node.children) do
    if visible(child) then
      if only then
        return
      end
      only = child
    end
  end
  return only
end

local function expand_chain(tree, node, visible)
  while node do
    tree:expand(node)
    node.open = true
    local child = only_visible_child(node, visible)
    node = child and child.dir and child or nil
  end
end

function M.click_confirm(picker)
  local index = clicked_index(picker.list)
  if index then
    picker.list:_move(index, true, true)
    picker:action("open_chain")
  end
end

function M.open_chain(picker, item, action)
  local tree = require("snacks.explorer.tree")
  local explorer = require("snacks.explorer.actions")
  local node = item and item.dir and not picker.input.filter.meta.searching and tree:node(item.file)
  if not node or node.open then
    return explorer.actions.confirm(picker, item, vim.wo[picker.main].winfixbuf and { cmd = "tab" } or action)
  end
  expand_chain(tree, node, tree:filter(picker.opts))
  explorer.update(picker, { refresh = true })
end

function M.fzf_grep(_, item)
  if item then
    require("ui.search.text").live_grep({ cwd = Snacks.picker.util.dir(item) })
  end
end

return M
