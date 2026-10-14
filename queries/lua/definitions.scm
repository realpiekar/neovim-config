(function_declaration
  name: (identifier) @name) @definition.function

(function_declaration
  name: (dot_index_expression
    table: (_) @container
    field: (identifier) @name)) @definition.function

(function_declaration
  name: (method_index_expression
    table: (_) @container
    method: (identifier) @name)) @definition.method

(assignment_statement
  (variable_list
    name: (identifier) @name)
  (expression_list
    value: (function_definition))) @definition.function

(assignment_statement
  (variable_list
    name: (dot_index_expression
      table: (_) @container
      field: (identifier) @name))
  (expression_list
    value: (function_definition))) @definition.function

(assignment_statement
  (variable_list
    .
    name: (identifier) @name
    .)
  (expression_list
    value: [
      (function_call
        name: (identifier) @_require)
      (dot_index_expression
        table: (function_call
          name: (identifier) @_require))
    ])
  (#eq? @_require "require")) @import

(assignment_statement
  (variable_list
    name: (identifier) @name)
  (#any-of? @name "M" "_M")) @import

(assignment_statement
  (variable_list
    name: (identifier) @name)) @definition.variable

(assignment_statement
  (variable_list
    name: (dot_index_expression
      table: (_) @container
      field: (identifier) @name))) @definition.field

(assignment_statement
  (variable_list
    .
    name: [
      (identifier)
      (dot_index_expression)
    ] @scope.name
    .)
  (expression_list
    value: (table_constructor) @scope))

(field
  name: (identifier) @scope.name
  value: (table_constructor) @scope)

(table_constructor
  (field
    name: (identifier) @name
    value: (function_definition)) @definition.function)

(function_declaration
  body: (_) @local)

(function_definition
  body: (_) @local)
