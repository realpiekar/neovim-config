; inherits: ecma

(nested_type_identifier
  module: (_) @receiver
  name: (_) @member)

(required_parameter
  pattern: (identifier) @variable
  type: (type_annotation
    (_) @type))

(optional_parameter
  pattern: (identifier) @variable
  type: (type_annotation
    (_) @type))

(variable_declarator
  name: (identifier) @variable
  type: (type_annotation
    (_) @type))

(public_field_definition
  name: (_) @variable
  type: (type_annotation
    (_) @type))

(public_field_definition
  name: (_) @variable
  !type
  value: (_) @value)

(property_signature
  name: (_) @variable
  type: (type_annotation
    (_) @type))

(function_declaration
  name: (_) @variable
  return_type: (type_annotation
    (_) @type))

(method_definition
  name: (_) @variable
  return_type: (type_annotation
    (_) @type))

(method_signature
  name: (_) @variable
  return_type: (type_annotation
    (_) @type))

(variable_declarator
  name: (identifier) @variable
  value: (arrow_function
    return_type: (type_annotation
      (_) @type)))

(class_declaration
  name: (_) @heir
  (class_heritage
    [
      (extends_clause
        value: (_) @base)
      (implements_clause
        (_) @base)
    ]))

(abstract_class_declaration
  name: (_) @heir
  (class_heritage
    [
      (extends_clause
        value: (_) @base)
      (implements_clause
        (_) @base)
    ]))

(interface_declaration
  name: (_) @heir
  (extends_type_clause
    type: (_) @base))

(type_alias_declaration
  name: (_) @heir
  value: (intersection_type
    (_) @base))

(call_expression
  function: (member_expression
    object: (_) @element
    property: (_) @_method)
  arguments: (arguments
    .
    (arrow_function
      parameters: (formal_parameters
        .
        (required_parameter
          pattern: (identifier) @variable
          !type))))
  (#any-of? @_method "every" "filter" "find" "findIndex" "findLast" "flatMap" "forEach" "map" "some"))
