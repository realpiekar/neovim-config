local preview = require("ui.search.everywhere.preview")
local rows = require("ui.search.everywhere.rows")
local sessions = require("ui.search.everywhere.session")
local M = {}

local shell = vim.fn.shellescape

local function opening_actions(session)
  local config = require("fzf-lua.config")
  return vim.tbl_map(function(action)
    local run = type(action) == "table" and action.fn or action
    return vim.tbl_extend("force", type(action) == "table" and action or {}, {
      desc = config.get_action_helpstr(action),
      fn = function(selected, opts)
        local current = sessions.selected_rows(session, opts.last_query or "", selected)
        if #current > 0 then
          (session.source.run or run)(current, opts)
        end
      end,
    })
  end, config.globals.actions.files)
end

local function own_actions(session)
  local actions = opening_actions(session)
  for _, source in ipairs(session.sources) do
    for key, action in pairs(source.actions or {}) do
      actions[key] = {
        desc = action.desc, reload = true, header = false,
        fn = function(selected)
          if session.source == source then
            action.run(vim.tbl_map(rows.entry, selected))
            sessions.answer(session, session.query)
          end
        end,
      }
    end
  end
  return actions
end

local function map_shown_sources(session)
  for _, source in ipairs(session.sources) do
    if source.show then
      vim.keymap.set("t", source.prefix, function()
        if session.query == "" then
          source.show("")
        else
          vim.api.nvim_chan_send(vim.bo[session.buf].channel, source.prefix)
        end
      end, { buffer = session.buf })
    end
  end
end

local function window_options(session, title)
  return {
    title = title,
    on_create = function(event)
      session.buf = event.bufnr
      map_shown_sources(session)
      sessions.reopen(session)
    end,
    on_close = function()
      sessions.close_sources(session)
    end,
  }
end

local function live_rows_command(session)
  return require("fzf-lua.shell").stringify_data(function(arguments)
    return sessions.answer(session, arguments[1] or "")
  end, {}, "{q}")
end

function M.open(options)
  local session = sessions.new(options)
  local live_rows = live_rows_command(session)
  require("fzf-lua").fzf_exec("cat " .. shell(session.file), {
    cwd = options.cwd, query = options.query, headers = false, actions = own_actions(session),
    previewer = { _ctor = function()
      return preview.class(session)
    end },
    winopts = window_options(session, options.title),
    fzf_opts = {
      ["--disabled"] = true, ["--multi"] = true, ["--header-lines"] = 1, ["--delimiter"] = "\t", ["--with-nth"] = "2..",
    },
    _fzf_cli_args = {
      "--bind=" .. shell("change:first+reload:" .. live_rows),
      "--bind=" .. shell(sessions.refresh_bind .. ":reload:" .. live_rows),
    },
    _fmt = { from = rows.entry },
  })
end

return M
