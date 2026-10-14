local api = vim.api
local M = { switching = false }

function M.switch(wins, command)
  M.switching = true
  for _, win in ipairs(wins) do
    api.nvim_win_call(win, function()
      vim.cmd(command)
    end)
  end
  M.switching = false
end

function M.windows(tab)
  return vim.tbl_filter(function(win)
    return vim.wo[win].diff
  end, api.nvim_tabpage_list_wins(tab))
end

function M.left_to_right(wins)
  table.sort(wins, function(a, b)
    local one, two = api.nvim_win_get_position(a), api.nvim_win_get_position(b)
    return one[2] < two[2] or one[2] == two[2] and one[1] < two[1]
  end)
  return wins
end

return M
