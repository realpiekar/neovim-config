local changes = require("ui.explorer.changes")
local files = require("ui.explorer.files")
local popup = require("popup")
local M = {}

local function report_failure(action, ...)
  local ok, problem = pcall(action, ...)
  if not ok then
    vim.notify(tostring(problem), vim.log.levels.ERROR)
  end
  return ok
end

local function part_to_replace(name, is_folder)
  local range = require("popup.selected_text").file_name(name)
  return is_folder and { first = range.first, last = #name } or range
end

local function ask_path(opts)
  local function path_of(name)
    return vim.fs.normalize(opts.folder .. "/" .. name, { expand_env = false })
  end
  popup.prompt({
    title = opts.title, label = opts.label, default = opts.default, verb = opts.verb,
    selected_text = opts.default and part_to_replace(opts.default, opts.is_folder),
    check = function(name)
      if name == "" then
        return "Enter a name"
      elseif files.is_taken(path_of(name), opts.source) then
        return changes.shown_path(path_of(name)) .. " already exists"
      end
    end,
    submit = function(name)
      opts.submit(path_of(name), name)
    end,
  })
end

local function create(path, is_folder)
  vim.fn.mkdir(is_folder and path or vim.fs.dirname(path), "p")
  if not is_folder then
    assert(io.open(path, "w")):close()
  end
end

function M.explorer_add(picker)
  local folder = picker:dir()
  ask_path({
    title = "New File", label = { "In " .. changes.shown_path(folder), "A name that ends with / makes a folder." }, verb = "Create",
    folder = folder,
    submit = function(path, name)
      local is_folder = vim.endswith(name, "/")
      if report_failure(create, path, is_folder) then
        local tree = require("snacks.explorer.tree")
        tree:open(is_folder and path or vim.fs.dirname(path))
        changes.show(picker, { folder }, path)
      end
    end,
  })
end

function M.explorer_rename(picker, item)
  if not item then
    return
  end
  local root = vim.fs.normalize(vim.fn.getcwd(0))
  if not vim.startswith(item.file, root .. "/") then
    root = vim.fs.dirname(item.file)
  end
  ask_path({
    title = "Rename " .. vim.fs.basename(item.file), verb = "Rename", folder = root, source = item.file,
    default = item.file:sub(#root + 2), is_folder = item.dir,
    submit = function(path)
      if path == item.file then
        return
      end
      Snacks.rename.rename_file({
        from = item.file, to = path,
        on_rename = function(to, from)
          changes.show(picker, { vim.fs.dirname(from), vim.fs.dirname(to) }, to)
        end,
      })
    end,
  })
end

function M.explorer_copy(picker, item)
  if #picker:selected() > 0 then
    return require("snacks.explorer.actions").actions.explorer_copy(picker, item)
  elseif not item then
    return
  end
  local name, folder = vim.fs.basename(item.file), vim.fs.dirname(item.file)
  ask_path({
    title = "Copy " .. name, verb = "Copy", folder = folder, default = name, is_folder = item.dir,
    submit = function(path)
      if report_failure(vim.fn.mkdir, vim.fs.dirname(path), "p") then
        Snacks.picker.util.copy_path(item.file, path)
        changes.show(picker, { vim.fs.dirname(path) }, path)
      end
    end,
  })
end

return M
