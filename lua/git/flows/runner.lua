local popup = require("popup")
local plural = require("text").plural
local M = {}

function M.explain(title, text)
  popup.dialog({ title = title, text = text })
end

function M.offer(opts)
  popup.dialog({
    title = opts.title, text = opts.text,
    buttons = { { label = "Cancel" }, { label = opts.verb, danger = opts.danger, action = opts.action } },
    default = opts.preferred and 2 or nil,
  })
end

local function notify(title, problem)
  local text = title .. "\n" .. problem
  if vim.v.exiting ~= vim.NIL and #vim.api.nvim_list_uis() > 0 then
    popup.wait_for_answer({ title = title, text = problem })
  else
    vim.notify(text, vim.log.levels.ERROR)
  end
end

local function ask(window, kind, args, opts, lines)
  local text = args.accepted and { "Something changed since you were asked. This is how it is now:" } or {}
  vim.list_extend(text, opts.text and opts.text(lines) or {})
  if #text > 0 and #lines > 0 then
    text[#text + 1] = ""
  end
  M.offer({
    title = opts.question, text = vim.list_extend(text, lines), verb = opts.verb, danger = true,
    action = function()
      args.accepted = lines
      M.act(window, kind, args, opts)
    end,
  })
end

local function answer_problem(window, opts, problem, reason, lines)
  local answer = opts.on and opts.on[reason]
  if answer then
    answer(problem, lines)
  elseif reason == "local_changes" then
    M.offer({
      title = opts.failed, text = problem, verb = "Stash Changes…",
      action = function()
        M.stash_changes(window)
      end,
    })
  else
    M.explain(opts.failed, problem)
  end
end

local function report_conflicts(window, result)
  window:say("Stopped: " .. plural(#result.conflicts, "file") .. " in conflict")
  if result.stash then
    M.explain("Your changes did not fit without conflicts", {
      "Resolve the conflicts in:", "  " .. table.concat(result.conflicts, "\n  "), "",
      "The stash with the original changes is kept. Drop it when you are done.",
    })
  end
end

local function report_success(window, opts, result, attended)
  window:say(opts.done(result))
  if result.warning then
    local tell = attended and M.explain or notify
    tell("Done, but a hook reported a problem", result.warning)
  end
end

function M.act(window, kind, args, opts)
  window:begin(kind, opts.doing)
  window.repo[kind](window.repo, args, function(result, problem, reason, lines)
    local attended = window:finish(kind) and vim.v.exiting == vim.NIL
    if problem and not attended then
      return notify(opts.failed, problem)
    elseif reason == "losses" then
      return ask(window, kind, args, opts, lines)
    elseif problem then
      answer_problem(window, opts, problem, reason, lines)
    elseif result.conflicts then
      report_conflicts(window, result)
    else
      report_success(window, opts, result, attended)
    end
    if attended then
      window:refresh()
    end
  end)
end

function M.perform(window, kind, args, opts)
  window.repo:losses(kind, args, function(lines, problem)
    if problem then
      M.explain(opts.failed, problem)
      window:refresh()
    elseif #lines > 0 or opts.always_ask then
      ask(window, kind, args, opts, lines)
    else
      M.act(window, kind, args, opts)
    end
  end)
end

function M.stash_changes(window)
  popup.prompt({
    title = "Stash the changes in " .. window:here().name, label = "Message, can be empty. Files Git does not track are taken too.",
    submit = function(text)
      M.act(window, "stash_push", { message = text, untracked = true }, {
        doing = "Stashing", failed = "Cannot stash the changes",
        done = function()
          return "The changes are in a stash now"
        end,
      })
    end,
  })
end

return M
