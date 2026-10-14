; inherits: ecma

(type_identifier) @name

[
  (function_signature)
  (method_signature)
  (abstract_method_signature)
  (call_signature)
  (construct_signature)
  (function_type)
  (constructor_type)
  (abstract_class_declaration)
  (interface_declaration)
  (type_alias_declaration)
  (conditional_type)
  (index_signature)
] @scope

(class_declaration
  name: (type_identifier) @definition.outer)

(abstract_class_declaration
  name: (type_identifier) @definition.outer)

(class
  name: (type_identifier) @definition)

(interface_declaration
  name: (type_identifier) @definition.outer)

(type_alias_declaration
  name: (type_identifier) @definition.outer)

(enum_declaration
  name: (identifier) @definition)

(function_signature
  name: (identifier) @definition.outer)

(internal_module
  name: (identifier) @definition)

(module
  name: (identifier) @definition)

(type_parameter
  name: (type_identifier) @definition)

(mapped_type_clause
  name: (type_identifier) @definition)

(infer_type
  (type_identifier) @definition)

(index_signature
  name: (identifier) @definition)

(required_parameter
  pattern: (identifier) @definition @write)

(optional_parameter
  pattern: (identifier) @definition @write)

(required_parameter
  [
    (accessibility_modifier)
    "readonly"
  ]
  pattern: (identifier) @definition.member @write)

(optional_parameter
  [
    (accessibility_modifier)
    "readonly"
  ]
  pattern: (identifier) @definition.member @write)

(tuple_type
  (required_parameter
    name: (identifier) @label))

(tuple_type
  (optional_parameter
    name: (identifier) @label))

(public_field_definition
  name: (_) @write
  value: (_))

(enum_assignment
  name: (property_identifier) @write)

(nested_identifier
  property: (property_identifier) @member)

(nested_type_identifier
  name: (type_identifier) @member)

