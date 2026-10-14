((jsx_opening_element
  name: (identifier) @tag)
  (#lua-match? @tag "^%l"))

((jsx_closing_element
  name: (identifier) @tag)
  (#lua-match? @tag "^%l"))

((jsx_self_closing_element
  name: (identifier) @tag)
  (#lua-match? @tag "^%l"))
