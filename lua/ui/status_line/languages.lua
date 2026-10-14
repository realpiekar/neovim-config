local M = {}

local names = {
  conf = "Config", cpp = "C++", cs = "C#", css = "CSS", csv = "CSV", dosini = "INI", editorconfig = "EditorConfig",
  gitattributes = "Git Attributes", gitcommit = "Git Commit", gitconfig = "Git Config", gitignore = "Git Ignore",
  gitrebase = "Git Rebase", gomod = "Go Module", gosum = "Go Checksums", graphql = "GraphQL", hcl = "HCL",
  hocon = "HOCON", html = "HTML", javascript = "JavaScript", javascriptreact = "JavaScript JSX", json = "JSON",
  json5 = "JSON5", jsonc = "JSON with Comments", make = "Makefile", objc = "Objective-C", php = "PHP",
  proto = "Protocol Buffers", ps1 = "PowerShell", rst = "reStructuredText", scss = "SCSS", sh = "Shell", sql = "SQL",
  svg = "SVG", tex = "LaTeX", text = "Plain Text", toml = "TOML", tsv = "TSV", typescript = "TypeScript",
  typescriptreact = "TypeScript JSX", vim = "Vim Script", xml = "XML", yaml = "YAML",
}

function M.name(filetype)
  return names[filetype] or filetype:gsub("[._]", " "):gsub("^%l", string.upper)
end

return M
