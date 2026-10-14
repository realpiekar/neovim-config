(identifier) @name

(shorthand_property_identifier) @name

(shorthand_property_identifier_pattern) @name

(arrow_function) @scope.function

([
  (function_declaration)
  (function_expression)
  (generator_function)
  (generator_function_declaration)
  (method_definition)
] @scope.function
  (#set! implicit "arguments"))

[
  (class_declaration)
  (class)
  (statement_block)
  (for_statement)
  (for_in_statement)
  (switch_body)
  (catch_clause)
] @scope

(for_in_statement
  right: (_) @outside)

(function_declaration
  name: (identifier) @definition.outer)

(generator_function_declaration
  name: (identifier) @definition.outer)

(function_expression
  name: (identifier) @definition)

(generator_function
  name: (identifier) @definition)

(arrow_function
  parameter: (identifier) @definition @write)

(catch_clause
  parameter: (identifier) @definition @write)

(array_pattern
  (identifier) @definition @write)

(object_pattern
  (shorthand_property_identifier_pattern) @definition @write)

(pair_pattern
  value: (identifier) @definition @write)

(object_assignment_pattern
  left: (shorthand_property_identifier_pattern) @definition @write)

(assignment_pattern
  left: (identifier) @definition @write)

(rest_pattern
  (identifier) @definition @write)

(lexical_declaration
  (variable_declarator
    name: (identifier) @definition))

(variable_declaration
  (variable_declarator
    name: (identifier) @definition.function))

(variable_declaration
  (variable_declarator
    name: [
      (array_pattern
        (identifier) @definition.function @write)
      (object_pattern
        (shorthand_property_identifier_pattern) @definition.function @write)
      (object_pattern
        (pair_pattern
          value: (identifier) @definition.function @write))
      (object_pattern
        (object_assignment_pattern
          left: (shorthand_property_identifier_pattern) @definition.function @write))
    ]))

(variable_declarator
  name: (identifier) @write
  value: (_))

(for_in_statement
  left: (identifier) @write)

(for_in_statement
  kind: [
    "const"
    "let"
  ]
  left: (identifier) @definition @write)

(for_in_statement
  kind: "var"
  left: (identifier) @definition.function @write)

(assignment_expression
  left: (identifier) @write)

(assignment_expression
  left: [
    (array_pattern
      (identifier) @name @write)
    (object_pattern
      (shorthand_property_identifier_pattern) @name @write)
    (object_pattern
      (pair_pattern
        value: (identifier) @name @write))
    (object_pattern
      (object_assignment_pattern
        left: (shorthand_property_identifier_pattern) @name @write))
  ])

(augmented_assignment_expression
  left: (identifier) @write)

(update_expression
  argument: (identifier) @write)

[
  (property_identifier)
  (private_property_identifier)
] @member

(assignment_expression
  left: (member_expression
    property: (_) @write))

(assignment_expression
  left: (array_pattern
    (member_expression
      property: (_) @write)))

(augmented_assignment_expression
  left: (member_expression
    property: (_) @write))

(update_expression
  argument: (member_expression
    property: (_) @write))

(pair
  key: (property_identifier) @write)

(import_clause
  (identifier) @definition)

(namespace_import
  (identifier) @definition)

(import_specifier
  name: (identifier) @definition)

(import_specifier
  name: (identifier) @member
  alias: (identifier) @definition)

(export_specifier
  alias: (identifier) @member)

(statement_identifier) @jump
