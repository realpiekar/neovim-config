local processes = require("pvim.health.processes")
local M = {}

local lost = "syntax colours, folds, symbols and usages in these languages"
local build_needs = "It needs nvim-treesitter, the network, tree-sitter, a C compiler, curl and tar"

local function read_own_queries(root)
  local languages, names = {}, {}
  for path in vim.fs.dir(root .. "/queries", { depth = 2 }) do
    local language, name = path:match("^([^/]+)/(.+)%.scm$")
    if language then
      languages[language], names[name] = true, true
    end
  end
  return languages, names
end

local function own_files_read_by(language, names, folder)
  local files = {}
  for name in vim.spairs(names) do
    vim.list_extend(files, vim.tbl_filter(function(file)
      return vim.startswith(file, folder)
    end, vim.treesitter.query.get_files(language, name)))
  end
  return files
end

local function questions(root, languages)
  local asked, names = read_own_queries(root)
  for _, language in ipairs(languages) do
    asked[language] = true
  end
  local script = vim.api.nvim_get_runtime_file("scripts/check_language.lua", false)[1]
  local commands = {}
  for language in pairs(asked) do
    local parser_file = vim.api.nvim_get_runtime_file("parser/" .. language .. ".*", false)[1]
    commands[language] = parser_file and vim.iter({
      vim.v.progpath, "-u", "NONE", "-i", "NONE", "--headless", "-l", script, language, parser_file,
      own_files_read_by(language, names, root .. "/queries/"),
    }):flatten():totable()
  end
  return commands
end

local function read_report(answer, root)
  if not answer.output then
    return { late = answer.late, parser_problem = answer.problem, misfits = {}, checked = 0 }
  end
  local report = vim.json.decode(answer.output)
  for _, misfit in ipairs(report.misfits) do
    misfit.file = vim.fs.relpath(root, misfit.file)
  end
  return report
end

local function judge_unusable(language, report)
  if report.late then
    return { level = "info", text = ("The %s parser was not checked, it took too long"):format(language) }
  end
  return {
    level = "error",
    text = ("The %s parser does not load: %s\nDoes not work: %s"):format(language, report.parser_problem, lost),
    advice = { ("Run `:TSInstall! %s`"):format(language), build_needs },
  }
end

local function judge_parsers(languages, reports)
  local working, missing, findings = {}, {}, {}
  for _, language in ipairs(languages) do
    local report = reports[language]
    if not report then
      missing[#missing + 1] = language
    elseif report.late or report.parser_problem then
      findings[#findings + 1] = judge_unusable(language, report)
    else
      working[#working + 1] = language
    end
  end
  if #missing > 0 then
    table.insert(findings, 1, {
      level = "error", text = ("Missing parsers: %s\nDoes not work: %s"):format(table.concat(missing, ", "), lost),
      advice = { ("Run `:TSInstall %s`"):format(table.concat(missing, " ")), build_needs },
    })
  end
  if #working > 0 then
    table.insert(findings, 1, { level = "ok", text = "Parsers: " .. table.concat(working, ", ") })
  end
  return findings
end

local function judge_queries(reports)
  local findings, checked = {}, 0
  for language, report in vim.spairs(reports) do
    checked = checked + report.checked
    for _, misfit in ipairs(report.misfits) do
      findings[#findings + 1] = {
        level = "error",
        text = ("%s does not fit the %s parser: %s\nDoes not work: colours or usages of names in %s"):format(
          misfit.file, language, misfit.reason, language),
        advice = ("Run `:TSUpdate %s` to get the parser this config was written for"):format(language),
      }
    end
  end
  if #findings == 0 and checked > 0 then
    findings[1] = { level = "ok", text = "Own queries fit the installed parsers" }
  end
  return findings
end

function M.judge(languages, reports)
  return vim.list_extend(judge_parsers(languages, reports), judge_queries(reports))
end

function M.start(root, languages)
  local answers = processes.start_all(questions(root, languages))
  return function()
    return M.judge(languages, vim.tbl_map(function(answer)
      return read_report(answer, root)
    end, answers()))
  end
end

return M
