(struct_item
  name: (type_identifier) @name) @definition.struct

(union_item
  name: (type_identifier) @name) @definition.struct

(enum_item
  name: (type_identifier) @name) @definition.enum

(trait_item
  name: (type_identifier) @name) @definition.trait

(type_item
  name: (type_identifier) @name) @definition.type

(associated_type
  name: (type_identifier) @name) @definition.type

(mod_item
  name: (identifier) @name
  body: (_)) @definition.module

(impl_item
  type: [
    (type_identifier)
    (generic_type)
    (scoped_type_identifier)
    (reference_type)
    (primitive_type)
    (dynamic_type)
    (array_type)
    (tuple_type)
  ] @scope.name) @scope

(function_item
  name: (_) @name
  body: (block) @local) @definition.function

(function_signature_item
  name: (_) @name) @definition.function

(macro_definition
  name: (identifier) @name) @definition.macro

(const_item
  name: (identifier) @name) @definition.constant

(static_item
  name: (identifier) @name) @definition.constant

(field_declaration
  name: (field_identifier) @name) @definition.field

(enum_variant
  name: (identifier) @name) @definition.case

(closure_expression
  body: (_) @local)
