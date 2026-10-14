(field_expression
  value: (_) @receiver
  field: (_) @member)

(scoped_identifier
  path: (_) @receiver
  name: (_) @member)

(scoped_type_identifier
  path: (_) @receiver
  name: (_) @member)

(struct_expression
  name: (_) @receiver
  body: (field_initializer_list
    (field_initializer
      field: (_) @member)))

(struct_pattern
  type: (_) @receiver
  (field_pattern
    name: (_) @member))

(parameter
  pattern: (identifier) @variable
  type: (_) @type)

(let_declaration
  pattern: (identifier) @variable
  type: (_) @type)

(let_declaration
  pattern: (identifier) @variable
  !type
  value: (_) @value)

(field_declaration
  name: (field_identifier) @variable
  type: (_) @type)

(const_item
  name: (identifier) @variable
  type: (_) @type)

(static_item
  name: (identifier) @variable
  type: (_) @type)

(function_item
  name: (_) @variable
  return_type: (_) @type)

(function_signature_item
  name: (_) @variable
  return_type: (_) @type)

(trait_item
  name: (type_identifier) @heir
  bounds: (trait_bounds
    (_) @base))

(impl_item
  trait: (_) @base
  type: [
    (type_identifier) @heir
    (generic_type
      type: (type_identifier) @heir)
  ])

(for_expression
  pattern: (identifier) @variable
  value: (_) @element)

(for_expression
  pattern: (identifier) @variable
  value: (call_expression
    function: (field_expression
      value: (_) @element
      field: (_) @_iterate))
  (#any-of? @_iterate "into_iter" "iter" "iter_mut"))
