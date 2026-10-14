(dot_index_expression
  table: (_) @receiver
  field: (identifier) @member)

(method_index_expression
  table: (_) @receiver
  method: (identifier) @member)

(assignment_statement
  (variable_list
    .
    name: [
      (identifier) @variable
      (dot_index_expression
        field: (identifier) @variable)
    ])
  (expression_list
    .
    value: (_) @value))
