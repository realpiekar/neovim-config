local M = {}

local typescript = {
  family = "ecma",
  modules_are_imported = true,
  folder_like_module_pattern = "^[@~#]",
  members_are_assigned = true,
}

local traits = {
  go = {
    modules_are_imported = true,
    modules_are_folders = true,
    imports_are_at_the_top = true,
    types_span_their_folder = true,
  },
  javascript = vim.tbl_extend("error", { modules_are_assigned = true }, typescript),
  lua = {
    modules_are_imported = true,
    modules_are_assigned = true,
    members_are_assigned = true,
    names_are_declared_again = true,
  },
  python = {
    modules_are_imported = true,
    has_submodules = true,
  },
  rust = {
    has_submodules = true,
    types_are_extended_elsewhere = true,
    names_are_declared_again = true,
  },
  scala = {
    modules_are_folders = true,
    folder_like_module_pattern = "^.",
    packages_precede_names = true,
    has_submodules = true,
    members_need_no_receiver = true,
    types_have_companions = true,
  },
  swift = {
    folder_like_module_pattern = "^.",
    imports_are_at_the_top = true,
    types_are_extended_elsewhere = true,
    members_need_no_receiver = true,
    names_are_declared_again = true,
  },
  tsx = typescript,
  typescript = typescript,
}

function M.of(language)
  return traits[language] or {}
end

function M.are_related(language, other)
  local family = M.of(language).family
  return language == other or family ~= nil and family == M.of(other).family
end

return M
