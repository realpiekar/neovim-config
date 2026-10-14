(field_expression
  value: (_) @receiver
  field: (_) @member)

(stable_type_identifier
  (_) @receiver
  .
  (type_identifier) @member
  .)

(infix_expression
  left: (_) @receiver
  operator: (identifier) @member)

(parameter
  name: (identifier) @variable
  type: (_) @type)

(class_parameter
  name: (identifier) @variable
  type: (_) @type)

(val_definition
  pattern: (identifier) @variable
  type: (_) @type)

(var_definition
  pattern: (identifier) @variable
  type: (_) @type)

(val_definition
  pattern: (identifier) @variable
  !type
  value: (_) @value)

(var_definition
  pattern: (identifier) @variable
  !type
  value: (_) @value)

(val_declaration
  name: (identifier) @variable
  type: (_) @type)

(var_declaration
  name: (identifier) @variable
  type: (_) @type)

(function_definition
  name: (_) @variable
  return_type: (_) @type)

(function_declaration
  name: (_) @variable
  return_type: (_) @type)

(class_definition
  name: (identifier) @heir
  extend: (extends_clause
    type: (_) @base))

(object_definition
  name: (identifier) @heir
  extend: (extends_clause
    type: (_) @base))

(trait_definition
  name: (identifier) @heir
  extend: (extends_clause
    type: (_) @base))

(enumerator
  .
  (identifier) @variable
  .
  (_) @element)
