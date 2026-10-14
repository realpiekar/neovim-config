(simple_identifier) @name

(type_identifier) @name

[
  (class_declaration)
  (protocol_declaration)
  (typealias_declaration)
  (function_declaration)
  (protocol_function_declaration)
  (init_declaration)
  (subscript_declaration)
  (function_body)
  (computed_property)
  (computed_getter)
  (if_statement)
  (while_statement)
  (repeat_while_statement)
  (for_statement)
  (switch_entry)
  (do_statement)
] @scope

((lambda_literal) @scope
  (#set! implicit "$0 $1 $2 $3"))

((computed_setter) @scope
  (#set! implicit "newValue"))

((willset_clause) @scope
  (#set! implicit "newValue"))

((didset_clause) @scope
  (#set! implicit "oldValue"))

((catch_block) @scope
  (#set! implicit "error"))

(do_statement
  (statements) @scope)

[
  (class_body)
  (enum_class_body)
  (protocol_body)
] @scope.type

(class_declaration
  name: [
    (type_identifier) @type.name
    (user_type
      (type_identifier) @type.name
      .)
  ])

(protocol_declaration
  name: (type_identifier) @type.name)

(inheritance_specifier
  inherits_from: (user_type
    (type_identifier) @type.base
    .))

(statements
  (property_declaration) @declaration)

(for_statement
  collection: (_) @outside)

(if_statement
  (else)
  .
  (_) @outside)

(_
  (else)
  .
  (statements) @scope)

(capture_list_item
  value: (_) @outside)

(_
  default_value: (_) @outside)

(class_declaration
  name: (type_identifier) @definition.outer)

(protocol_declaration
  name: (type_identifier) @definition.outer)

(typealias_declaration
  name: (type_identifier) @definition.outer)

(associatedtype_declaration
  name: (type_identifier) @definition)

(type_parameter
  (type_identifier) @definition)

(function_declaration
  name: (simple_identifier) @definition.outer)

(protocol_function_declaration
  name: (simple_identifier) @definition.outer)

(_
  name: (simple_identifier) @label
  .
  ":")

(parameter
  external_name: (simple_identifier) @label)

(parameter
  name: (simple_identifier) @definition @write)

(lambda_parameter
  name: (simple_identifier) @definition @write)

(capture_list_item
  name: (simple_identifier) @definition @write
  value: (_))

(computed_setter
  (simple_identifier) @definition @write)

(willset_clause
  (simple_identifier) @definition @write)

(didset_clause
  (simple_identifier) @definition @write)

(_
  bound_identifier: (simple_identifier) @definition @write)

(property_declaration
  name: (pattern
    bound_identifier: (simple_identifier) @definition))

(property_declaration
  (pattern
    (simple_identifier) @write)
  "=")

(_
  name: (pattern
    (pattern
      (simple_identifier) @definition @write)))

(_
  item: (pattern
    (pattern
      (simple_identifier) @definition @write)))

(pattern
  (pattern
    (pattern
      (simple_identifier) @definition @write)))

(pattern
  (value_binding_pattern)
  (pattern
    (simple_identifier) @definition @write))

(_
  condition: (pattern
    (simple_identifier) @definition @write))

(_
  condition: (value_binding_pattern) @_let
  .
  bound_identifier: (simple_identifier) @declaration)

(_
  condition: "=" @_equals
  .
  condition: (_) @declaration.value)

(protocol_property_declaration
  name: (pattern
    bound_identifier: (simple_identifier) @definition))

(directly_assignable_expression
  (simple_identifier) @write)

(navigation_suffix
  suffix: (simple_identifier) @member)

(directly_assignable_expression
  (navigation_expression
    (navigation_suffix
      (simple_identifier) @write)))

(prefix_expression
  operation: "."
  target: (simple_identifier) @member)

(pattern
  "."
  .
  (simple_identifier) @member)

(_
  condition: "." @_dot
  .
  condition: (simple_identifier) @member)

(enum_entry
  name: (simple_identifier) @member)

(enum_type_parameters
  (simple_identifier) @label)

(value_argument_label
  (simple_identifier) @label)

(user_type
  (_)
  (type_identifier) @member)

(import_declaration
  (identifier
    (simple_identifier) @module))
