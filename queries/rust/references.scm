(identifier) @name

(type_identifier) @name

(shorthand_field_identifier) @name

(metavariable) @name

[
  (function_item)
  (function_signature_item)
  (closure_expression)
  (function_type)
  (struct_item)
  (enum_item)
  (union_item)
  (type_item)
  (trait_item)
  (impl_item)
  (if_expression)
  (while_expression)
  (for_expression)
  (match_arm)
  (block)
  (macro_rule)
] @scope

(mod_item
  body: (declaration_list) @scope)

(impl_item
  body: (declaration_list) @scope.class)

(trait_item
  body: (declaration_list) @scope.class)

(let_declaration) @declaration

(let_condition) @declaration

(else_clause) @outside

(for_expression
  value: (_) @outside)

(mod_item
  name: (identifier) @definition)

(const_item
  name: (identifier) @definition)

(const_item
  name: (identifier) @write
  value: (_))

(static_item
  name: (identifier) @definition)

(static_item
  name: (identifier) @write
  value: (_))

(function_item
  name: (identifier) @definition.outer)

(function_signature_item
  name: (identifier) @definition.outer)

(macro_definition
  name: (identifier) @definition)

(struct_item
  name: (type_identifier) @definition.outer)

(enum_item
  name: (type_identifier) @definition.outer)

(union_item
  name: (type_identifier) @definition.outer)

(type_item
  name: (type_identifier) @definition.outer)

(trait_item
  name: (type_identifier) @definition.outer)

(associated_type
  name: (type_identifier) @definition)

(type_parameter
  name: (type_identifier) @definition)

(const_parameter
  name: (identifier) @definition)

(token_binding_pattern
  name: (metavariable) @definition)

(parameter
  pattern: (identifier) @definition @write)

(closure_parameters
  (identifier) @definition @write)

(let_declaration
  pattern: (identifier) @definition)

(let_declaration
  pattern: (identifier) @write
  value: (_))

(for_expression
  pattern: (identifier) @definition @write)

((match_pattern
  .
  (identifier) @definition @write)
  (#lua-match? @definition "^[%l_]"))

((let_condition
  pattern: (identifier) @definition @write)
  (#lua-match? @definition "^[%l_]"))

((or_pattern
  (identifier) @definition @write)
  (#lua-match? @definition "^[%l_]"))

((tuple_pattern
  (identifier) @definition @write)
  (#lua-match? @definition "^[%l_]"))

((slice_pattern
  (identifier) @definition @write)
  (#lua-match? @definition "^[%l_]"))

((tuple_struct_pattern
  type: (_)
  (identifier) @definition @write)
  (#lua-match? @definition "^[%l_]"))

((field_pattern
  pattern: (identifier) @definition @write)
  (#lua-match? @definition "^[%l_]"))

((reference_pattern
  (identifier) @definition @write)
  (#lua-match? @definition "^[%l_]"))

(field_pattern
  name: (shorthand_field_identifier) @definition @write)

(captured_pattern
  .
  (identifier) @definition @write)

(mut_pattern
  (identifier) @definition @write)

(ref_pattern
  (identifier) @definition @write)

(assignment_expression
  left: (identifier) @write)

(compound_assignment_expr
  left: (identifier) @write)

(assignment_expression
  left: [
    (unary_expression
      (identifier) @write)
    (tuple_expression
      (identifier) @write)
  ])

(compound_assignment_expr
  left: (unary_expression
    (identifier) @write))

(field_identifier) @member

(assignment_expression
  left: (field_expression
    field: (field_identifier) @write))

(compound_assignment_expr
  left: (field_expression
    field: (field_identifier) @write))

(assignment_expression
  left: (tuple_expression
    (field_expression
      field: (field_identifier) @write)))

(field_initializer
  field: (field_identifier) @write)

(enum_variant
  name: (identifier) @member)

(scoped_identifier
  path: (_)
  name: (identifier) @member)

(scoped_type_identifier
  path: (_)
  name: (type_identifier) @member)

(type_binding
  name: (type_identifier) @member)

(token_tree
  [
    "."
    "::"
  ] @_separator
  .
  (identifier) @member)

(token_tree
  (identifier) @member
  .
  ":")

(use_declaration
  argument: [
    (identifier) @definition
    (scoped_identifier
      name: (identifier) @definition)
  ])

(use_list
  [
    (identifier) @definition
    (scoped_identifier
      name: (identifier) @definition)
  ])

(scoped_use_list
  path: [
    (identifier) @definition
    (scoped_identifier
      name: (identifier) @definition)
  ]
  list: (use_list
    (self)))

(use_as_clause
  path: [
    (identifier) @member
    (scoped_identifier
      name: (identifier) @member)
  ])

(use_as_clause
  alias: (identifier) @definition)

(extern_crate_declaration
  name: (identifier) @definition)

(extern_crate_declaration
  name: (identifier) @module
  alias: (identifier) @definition)

(lifetime
  (identifier) @lifetime)

(label
  (identifier) @jump)
