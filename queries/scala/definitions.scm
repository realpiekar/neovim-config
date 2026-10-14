(class_definition
  name: (identifier) @name) @definition.class

(object_definition
  name: (identifier) @name) @definition.object

(package_object
  name: (identifier) @name) @definition.object

(trait_definition
  name: (identifier) @name) @definition.trait

(enum_definition
  name: (identifier) @name) @definition.enum

(type_definition
  name: (type_identifier) @name) @definition.type

(given_definition
  name: (identifier) @name) @definition.object

(function_definition
  name: (_) @name
  body: (_) @local) @definition.function

(function_declaration
  name: (_) @name) @definition.function

(val_definition
  pattern: (identifier) @name
  value: (_) @local) @definition.variable

(var_definition
  pattern: (identifier) @name
  value: (_) @local) @definition.variable

[
  (val_definition
    pattern: [
      (tuple_pattern
        (identifier) @name)
      (identifiers
        (identifier) @name)
    ])
  (var_definition
    pattern: (tuple_pattern
      (identifier) @name))
  (val_declaration
    name: (identifier) @name)
  (var_declaration
    name: (identifier) @name)
] @definition.variable

(class_definition
  "case"
  class_parameters: (class_parameters
    (class_parameter
      name: (identifier) @name) @definition.field))

(class_parameter
  [
    "val"
    "var"
  ]
  name: (identifier) @name) @definition.field

[
  (simple_enum_case
    name: (identifier) @name)
  (full_enum_case
    name: (identifier) @name)
] @definition.case

[
  (block)
  (lambda_expression)
  (case_block)
] @local
