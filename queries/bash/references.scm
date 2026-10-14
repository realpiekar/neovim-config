(variable_name) @name

(function_definition) @scope

(declaration_command
  (variable_assignment) @declaration)

(variable_assignment
  name: (variable_name) @write)

(variable_assignment
  name: (subscript
    name: (variable_name) @write))

(declaration_command
  [
    "local"
    "declare"
    "typeset"
  ]
  [
    (variable_assignment
      name: (variable_name) @definition @write)
    (variable_name) @definition @declaration
  ])

(for_statement
  variable: (variable_name) @write)

(postfix_expression
  (variable_name) @write)

(unary_expression
  operator: [
    "++"
    "--"
  ]
  (variable_name) @write)

(binary_expression
  left: (variable_name) @write
  operator: [
    "="
    "+="
    "-="
    "*="
    "/="
    "%="
  ])

(c_style_for_statement
  [
    (binary_expression
      (word) @name)
    (postfix_expression
      (word) @name @write)
    (unary_expression
      (word) @name @write)
  ])

((command
  name: (command_name) @_command
  argument: (word) @name @write)
  (#any-of? @_command "read" "mapfile" "readarray" "getopts")
  (#lua-match? @name "^[%a_][%w_]*$"))

(function_definition
  name: (word) @command)

(command_name
  (word) @command)

((command
  name: (command_name) @_command
  .
  argument: (word) @command)
  (#eq? @_command "trap"))
