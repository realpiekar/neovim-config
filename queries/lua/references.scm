(identifier) @name

[
  (function_definition)
  (for_statement)
  (while_statement)
  (repeat_statement)
  (do_statement)
  (else_statement)
] @scope

(function_declaration
  name: [
    (identifier)
    (dot_index_expression)
  ]) @scope

((function_declaration
  name: (method_index_expression)) @scope
  (#set! implicit "self"))

(function_declaration
  body: (block) @scope)

(function_definition
  body: (block) @scope)

(if_statement
  consequence: (block) @scope)

(elseif_statement
  consequence: (block) @scope)

(variable_declaration) @declaration

(for_numeric_clause) @declaration

(for_generic_clause) @declaration

(variable_declaration
  (variable_list
    name: (identifier) @definition))

(variable_declaration
  (assignment_statement
    (variable_list
      name: (identifier) @definition)))

(function_declaration
  "local"
  name: (identifier) @definition.outer @declaration)

(parameters
  name: (identifier) @definition @write)

(for_numeric_clause
  name: (identifier) @definition @write)

(for_generic_clause
  (variable_list
    name: (identifier) @definition @write))

(assignment_statement
  (variable_list
    name: (identifier) @write))

(dot_index_expression
  field: (identifier) @member)

(method_index_expression
  method: (identifier) @member)

(assignment_statement
  (variable_list
    name: (dot_index_expression
      field: (identifier) @write)))

(field
  name: (identifier) @member @write)

(field
  "["
  .
  name: (identifier) @name)

(attribute
  (identifier) @none)

(goto_statement
  (identifier) @jump)

(label_statement
  (identifier) @jump)
