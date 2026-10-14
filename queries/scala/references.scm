(identifier) @name

(type_identifier) @name

[
  (class_definition)
  (object_definition)
  (trait_definition)
  (enum_definition)
  (full_enum_case)
  (given_definition)
  (extension_definition)
  (type_definition)
  (function_definition)
  (function_declaration)
  (lambda_expression)
  (colon_argument)
  (for_expression)
  (case_clause)
  (block)
  (indented_block)
] @scope

[
  (template_body)
  (with_template_body)
  (enum_body)
  (refinement)
  (structural_type)
] @scope.type

(class_definition
  name: (identifier) @type.name)

(object_definition
  name: (identifier) @type.name)

(trait_definition
  name: (identifier) @type.name)

(enum_definition
  name: (identifier) @type.name)

(extends_clause
  [
    (type_identifier) @type.base
    (generic_type
      type: (type_identifier) @type.base)
  ])

(enumerator) @declaration

(class_definition
  name: (identifier) @definition.outer)

(object_definition
  name: (identifier) @definition.outer)

(trait_definition
  name: (identifier) @definition.outer)

(enum_definition
  name: (identifier) @definition.outer)

(given_definition
  name: (identifier) @definition.outer)

(type_definition
  name: (type_identifier) @definition.outer)

(function_definition
  name: (identifier) @definition.outer)

(function_declaration
  name: (identifier) @definition.outer)

(simple_enum_case
  name: (identifier) @definition)

(full_enum_case
  name: (identifier) @definition.outer)

(package_object
  name: (identifier) @definition)

(type_parameters
  name: (identifier) @definition)

(covariant_type_parameter
  name: (identifier) @definition)

(contravariant_type_parameter
  name: (identifier) @definition)

(class_parameter
  name: (identifier) @definition.member @write)

(parameter
  name: (identifier) @definition @write)

(binding
  name: (identifier) @definition @write)

(lambda_expression
  parameters: (identifier) @definition @write)

(colon_argument
  lambda_start: (identifier) @definition @write)

(val_definition
  pattern: (identifier) @definition @write)

(var_definition
  pattern: (identifier) @definition @write)

(identifiers
  (identifier) @definition @write)

(val_declaration
  name: (identifier) @definition)

(var_declaration
  name: (identifier) @definition)

(self_type
  (identifier) @definition)

(enumerator
  .
  (identifier) @definition @write
  .
  (_))

((case_clause
  pattern: (identifier) @definition @write)
  (#lua-match? @definition "^[%l_]"))

((tuple_pattern
  (identifier) @definition @write)
  (#lua-match? @definition "^[%l_]"))

((case_class_pattern
  (identifier) @definition @write)
  (#lua-match? @definition "^[%l_]"))

((typed_pattern
  pattern: (identifier) @definition @write)
  (#lua-match? @definition "^[%l_]"))

((infix_pattern
  (identifier) @definition @write)
  (#lua-match? @definition "^[%l_]"))

((named_pattern
  (_)
  (identifier) @definition @write)
  (#lua-match? @definition "^[%l_]"))

(named_pattern
  .
  (identifier) @label)

(capture_pattern
  name: (identifier) @definition @write)

(assignment_expression
  left: (identifier) @write)

(field_expression
  field: (identifier) @member)

(assignment_expression
  left: (field_expression
    field: (identifier) @write))

((infix_expression
  left: [
    (identifier) @write
    (field_expression
      field: (identifier) @write)
  ]
  operator: (operator_identifier) @_operator)
  (#any-of? @_operator "+=" "-=" "*=" "/=" "%=" "&=" "|=" "^=" "++=" "--=" "::="))

(infix_expression
  operator: (identifier) @member)

(infix_pattern
  operator: (identifier) @member)

(stable_identifier
  (identifier)
  .
  (identifier) @member)

(stable_type_identifier
  (type_identifier) @member)

(arguments
  (assignment_expression
    left: (identifier) @label))

(tuple_expression
  (assignment_expression
    left: (identifier) @label))

(name_and_type
  name: (identifier) @label)

(extension_definition
  (function_definition
    name: (identifier) @member))

(interpolated_string_expression
  interpolator: (identifier) @none)

(package_identifier
  (identifier) @module)

(import_declaration
  path: (identifier) @module)

(import_declaration
  path: (identifier) @definition
  .)

(import_declaration
  path: (identifier) @module
  .
  [
    (namespace_selectors)
    (namespace_wildcard)
  ])

(namespace_selectors
  (identifier) @definition)

(arrow_renamed_identifier
  name: (identifier) @member
  alias: (identifier) @definition)

(as_renamed_identifier
  name: (identifier) @member
  alias: (identifier) @definition)
