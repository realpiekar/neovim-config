((assignment_statement
  (variable_list
    .
    name: (identifier) @alias
    .)
  (expression_list
    value: (function_call
      name: (identifier) @_require
      arguments: (arguments
        .
        (string
          content: (string_content) @module))))) @import
  (#eq? @_require "require"))

((assignment_statement
  (variable_list
    .
    name: (identifier) @alias
    .)
  (expression_list
    value: (dot_index_expression
      table: (function_call
        name: (identifier) @_require
        arguments: (arguments
          .
          (string
            content: (string_content) @module)))
      field: (identifier) @name))) @import
  (#eq? @_require "require"))

((function_call
  name: (identifier) @_require
  arguments: (arguments
    .
    (string
      content: (string_content) @module))) @call @import
  (#eq? @_require "require"))
