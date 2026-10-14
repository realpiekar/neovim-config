(function_definition
  name: (word) @name
  body: (_) @local) @definition.function

(program
  (variable_assignment
    name: (variable_name) @name) @definition.variable)

(declaration_command
  (variable_assignment
    name: (variable_name) @name)) @definition.variable

[
  (if_statement
    (variable_assignment
      name: (variable_name) @name))
  (elif_clause
    (variable_assignment
      name: (variable_name) @name))
  (else_clause
    (variable_assignment
      name: (variable_name) @name))
  (case_item
    (variable_assignment
      name: (variable_name) @name))
  (list
    (variable_assignment
      name: (variable_name) @name))
] @definition.variable
