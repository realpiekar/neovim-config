(class_declaration
  declaration_kind: "class"
  name: (type_identifier) @name) @definition.class

(class_declaration
  declaration_kind: "struct"
  name: (type_identifier) @name) @definition.struct

(class_declaration
  declaration_kind: "enum"
  name: (type_identifier) @name) @definition.enum

(class_declaration
  declaration_kind: "actor"
  name: (type_identifier) @name) @definition.actor

(class_declaration
  declaration_kind: "extension"
  name: (_) @scope.name) @scope

(protocol_declaration
  name: (type_identifier) @name) @definition.protocol

(typealias_declaration
  name: (type_identifier) @name) @definition.type

(associatedtype_declaration
  name: (type_identifier) @name) @definition.type

(macro_declaration
  (simple_identifier) @name) @definition.macro

(function_declaration
  name: (simple_identifier) @name) @definition.function

(protocol_function_declaration
  name: (simple_identifier) @name) @definition.function

(init_declaration
  "init" @name) @definition.method

(source_file
  (property_declaration
    name: (pattern
      bound_identifier: (simple_identifier) @name) @definition.variable))

[
  (class_body
    (property_declaration
      name: (pattern
        bound_identifier: (simple_identifier) @name) @definition.property))
  (enum_class_body
    (property_declaration
      name: (pattern
        bound_identifier: (simple_identifier) @name) @definition.property))
  (protocol_body
    (protocol_property_declaration
      name: (pattern
        bound_identifier: (simple_identifier) @name) @definition.property))
]

(enum_entry
  name: (simple_identifier) @name) @definition.case

[
  (function_body)
  (computed_property)
  (willset_didset_block)
  (lambda_literal)
] @local
