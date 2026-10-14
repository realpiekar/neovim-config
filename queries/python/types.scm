(attribute
  object: (_) @receiver
  attribute: (identifier) @member)

(typed_parameter
  .
  (identifier) @variable
  type: (_) @type)

(typed_default_parameter
  name: (identifier) @variable
  type: (_) @type)

(assignment
  left: [
    (identifier) @variable
    (attribute
      attribute: (identifier) @variable)
  ]
  type: (_) @type)

(assignment
  left: [
    (identifier) @variable
    (attribute
      attribute: (identifier) @variable)
  ]
  !type
  right: (_) @value)

(as_pattern
  (_) @value
  alias: (as_pattern_target
    (identifier) @variable))

(function_definition
  name: (identifier) @variable
  return_type: (_) @type)

(class_definition
  name: (identifier) @heir
  superclasses: (argument_list
    [
      (identifier)
      (attribute)
      (subscript)
    ] @base))

(for_statement
  left: (identifier) @variable
  right: (_) @element)

(for_in_clause
  left: (identifier) @variable
  right: (_) @element)
