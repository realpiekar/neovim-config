(navigation_expression
  target: (_) @receiver
  suffix: (navigation_suffix
    suffix: (_) @member))

(user_type
  (type_identifier) @receiver
  .
  (type_identifier) @member)

(parameter
  name: (simple_identifier) @variable
  [
    (user_type)
    (optional_type)
    (opaque_type)
    (existential_type)
  ] @type)

(property_declaration
  name: (pattern
    bound_identifier: (simple_identifier) @variable)
  (type_annotation
    (_) @type))

(property_declaration
  name: (pattern
    bound_identifier: (simple_identifier) @variable)
  .
  value: (_) @value)

(protocol_property_declaration
  name: (pattern
    bound_identifier: (simple_identifier) @variable)
  (type_annotation
    (_) @type))

(function_declaration
  name: (simple_identifier) @variable
  "->"
  .
  (_) @type)

(protocol_function_declaration
  name: (simple_identifier) @variable
  "->"
  .
  (_) @type)

(class_declaration
  name: [
    (type_identifier) @heir
    (user_type
      (type_identifier) @heir
      .)
  ]
  (inheritance_specifier
    inherits_from: (_) @base))

(protocol_declaration
  name: (type_identifier) @heir
  (inheritance_specifier
    inherits_from: (_) @base))

(for_statement
  item: (pattern
    bound_identifier: (simple_identifier) @variable)
  collection: (_) @element)
