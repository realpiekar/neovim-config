(selector_expression
  operand: (_) @receiver
  field: (_) @member)

(qualified_type
  package: (_) @receiver
  name: (_) @member)

(composite_literal
  type: (_) @receiver
  body: (literal_value
    (keyed_element
      key: (literal_element
        (identifier) @member))))

(parameter_declaration
  name: (identifier) @variable
  type: (_) @type)

(var_spec
  name: (identifier) @variable
  type: (_) @type)

(const_spec
  name: (identifier) @variable
  type: (_) @type)

(var_spec
  .
  name: (identifier) @variable
  !type
  value: (expression_list
    .
    (_) @value))

(short_var_declaration
  left: (expression_list
    .
    (identifier) @variable)
  right: (expression_list
    .
    (_) @value))

(range_clause
  left: (expression_list
    (identifier)
    .
    (identifier) @variable
    .)
  right: (_) @element)

(field_declaration
  name: (field_identifier) @variable
  type: (_) @type)

(function_declaration
  name: (identifier) @variable
  result: [
    (parameter_list
      .
      (parameter_declaration
        type: (_) @type))
    (type_identifier) @type
    (pointer_type) @type
    (qualified_type) @type
    (generic_type) @type
    (slice_type) @type
    (map_type) @type
  ])

(method_declaration
  name: (field_identifier) @variable
  result: [
    (parameter_list
      .
      (parameter_declaration
        type: (_) @type))
    (type_identifier) @type
    (pointer_type) @type
    (qualified_type) @type
    (generic_type) @type
    (slice_type) @type
    (map_type) @type
  ])

(method_elem
  name: (field_identifier) @variable
  result: [
    (parameter_list
      .
      (parameter_declaration
        type: (_) @type))
    (type_identifier) @type
    (pointer_type) @type
    (qualified_type) @type
    (generic_type) @type
    (slice_type) @type
    (map_type) @type
  ])

(type_spec
  name: (type_identifier) @heir
  type: (struct_type
    (field_declaration_list
      (field_declaration
        !name
        type: (_) @base))))

(type_spec
  name: (type_identifier) @heir
  type: (interface_type
    (type_elem
      (_) @base)))
