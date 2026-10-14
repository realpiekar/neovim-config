(identifier) @name

(type_identifier) @name

[
  (function_declaration)
  (method_declaration)
  (func_literal)
  (function_type)
  (method_elem)
  (type_spec)
  (type_alias)
  (if_statement)
  (for_statement)
  (expression_switch_statement)
  (type_switch_statement)
  (expression_case)
  (type_case)
  (default_case)
  (communication_case)
] @scope

(if_statement
  [
    consequence: (block)
    alternative: (block)
  ] @scope)

(for_statement
  body: (block) @scope)

(statement_list
  (block) @scope)

(short_var_declaration) @declaration

(range_clause) @declaration

(receive_statement) @declaration

(statement_list
  [
    (var_declaration
      [
        (var_spec) @declaration
        (var_spec_list
          (var_spec) @declaration)
      ])
    (const_declaration
      (const_spec) @declaration)
  ])

(type_switch_statement
  value: (_) @outside)

(import_spec
  name: (package_identifier) @definition)

(qualified_type
  package: (package_identifier) @name
  name: (type_identifier) @member)

(package_clause
  (package_identifier) @package)

(function_declaration
  name: (identifier) @definition.outer)

(type_spec
  name: (type_identifier) @definition.outer)

(type_alias
  name: (type_identifier) @definition.outer)

(type_parameter_declaration
  name: (identifier) @definition)

(method_declaration
  receiver: (parameter_list
    (parameter_declaration
      type: [
        (generic_type
          type_arguments: (type_arguments
            (type_elem
              (type_identifier) @definition)))
        (pointer_type
          (generic_type
            type_arguments: (type_arguments
              (type_elem
                (type_identifier) @definition))))
      ])))

(parameter_declaration
  name: (identifier) @definition @write)

(variadic_parameter_declaration
  name: (identifier) @definition @write)

(const_spec
  (identifier) @definition @write)

(var_spec
  name: (identifier) @definition)

(var_spec
  name: (identifier) @write
  value: (_))

(short_var_declaration
  left: (expression_list
    (identifier) @definition @write))

(range_clause
  left: (expression_list
    (identifier) @definition @write)
  ":=")

(receive_statement
  left: (expression_list
    (identifier) @definition @write)
  ":=")

(type_switch_statement
  alias: (expression_list
    (identifier) @definition @write))

(assignment_statement
  left: (expression_list
    (identifier) @write))

(range_clause
  left: (expression_list
    (identifier) @write)
  "=")

(receive_statement
  left: (expression_list
    (identifier) @write)
  "=")

(inc_statement
  (identifier) @write)

(dec_statement
  (identifier) @write)

(field_identifier) @member

(assignment_statement
  left: (expression_list
    (selector_expression
      field: (field_identifier) @write)))

(inc_statement
  (selector_expression
    field: (field_identifier) @write))

(dec_statement
  (selector_expression
    field: (field_identifier) @write))

(keyed_element
  key: (literal_element
    (identifier) @member @write))

(composite_literal
  type: [
    (map_type)
    (slice_type)
    (array_type)
    (implicit_length_array_type)
  ]
  body: (literal_value
    (keyed_element
      key: (literal_element
        (identifier) @name))))

(label_name) @jump
