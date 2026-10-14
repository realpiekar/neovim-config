; inherits: ecma

[
  (class_declaration
    name: (type_identifier) @name)
  (abstract_class_declaration
    name: (type_identifier) @name)
] @definition.class

(interface_declaration
  name: (type_identifier) @name) @definition.interface

(type_alias_declaration
  name: (type_identifier) @name) @definition.type

(enum_declaration
  name: (identifier) @name) @definition.enum

(internal_module
  name: (_) @name) @definition.namespace

(function_signature
  name: (identifier) @name) @definition.function

(class_body
  (public_field_definition
    name: [
      (property_identifier)
      (private_property_identifier)
    ] @name) @definition.property)

(class_body
  (abstract_method_signature
    name: (property_identifier) @name) @definition.method)

(method_definition
  (formal_parameters
    (required_parameter
      (accessibility_modifier)
      pattern: (identifier) @name) @definition.property))

(interface_body
  [
    (property_signature
      name: (property_identifier) @name) @definition.property
    (method_signature
      name: (property_identifier) @name) @definition.method
  ])

(type_alias_declaration
  value: [
    (object_type
      [
        (property_signature
          name: (property_identifier) @name) @definition.property
        (method_signature
          name: (property_identifier) @name) @definition.method
      ])
    (intersection_type
      (object_type
        [
          (property_signature
            name: (property_identifier) @name) @definition.property
          (method_signature
            name: (property_identifier) @name) @definition.method
        ]))
  ])

(enum_body
  [
    (property_identifier) @name @definition.case
    (enum_assignment
      name: (property_identifier) @name) @definition.case
  ])

(variable_declarator
  name: (identifier) @scope.name
  value: [
    (as_expression
      (object) @scope)
    (satisfies_expression
      (object) @scope)
  ])

[
  (internal_module
    body: (_) @exposed)
  (module
    body: (_) @exposed)
  (ambient_declaration
    (statement_block) @exposed)
]
