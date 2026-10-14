[
  (function_declaration
    name: (identifier) @name)
  (generator_function_declaration
    name: (identifier) @name)
] @definition.function

(variable_declarator
  name: (identifier) @name
  value: [
    (arrow_function)
    (function_expression)
    (generator_function)
  ]) @definition.function

(variable_declarator
  name: (identifier) @name
  value: (class)) @definition.class

(variable_declarator
  name: (identifier) @name
  value: [
    (call_expression
      function: (identifier) @_require)
    (member_expression
      object: (call_expression
        function: (identifier) @_require))
  ]
  (#eq? @_require "require")) @import

(lexical_declaration
  "const"
  (variable_declarator
    name: (identifier) @name) @definition.constant)

(variable_declarator
  name: (identifier) @name) @definition.variable

(export_statement
  declaration: (_
    (variable_declarator
      name: (object_pattern
        (shorthand_property_identifier_pattern) @name) @definition.constant)))

(variable_declarator
  name: (identifier) @scope.name
  value: (object) @scope)

(pair
  key: (property_identifier) @scope.name
  value: (object) @scope)

(assignment_expression
  left: (member_expression
    object: [
      (identifier) @_exports
      (member_expression
        object: (identifier)
        property: (property_identifier) @_exports)
    ]
    property: (property_identifier) @scope.name)
  right: (object) @scope
  (#eq? @_exports "exports"))

(assignment_expression
  left: (member_expression
    object: (identifier) @scope.name
    property: (property_identifier) @_prototype)
  right: (object) @scope
  (#eq? @_prototype "prototype"))

(class_body
  (method_definition
    name: [
      (property_identifier)
      (private_property_identifier)
      (string)
    ] @name) @definition.method)

(object
  (method_definition
    name: [
      (property_identifier)
      (string)
    ] @name) @definition.function)

(object
  (pair
    key: [
      (property_identifier)
      (string)
    ] @name
    value: [
      (arrow_function)
      (function_expression)
    ]) @definition.function)

(assignment_expression
  left: (member_expression
    object: [
      (identifier) @_exports
      (member_expression
        object: (identifier)
        property: (property_identifier) @_exports)
    ]
    property: (property_identifier) @name)
  right: [
    (arrow_function)
    (function_expression)
  ]
  (#eq? @_exports "exports")) @definition.function

(assignment_expression
  left: (member_expression
    object: [
      (identifier) @_exports
      (member_expression
        object: (identifier)
        property: (property_identifier) @_exports)
    ]
    property: (property_identifier) @name)
  right: [
    (object)
    (array)
    (string)
    (template_string)
    (number)
    (new_expression)
  ]
  (#eq? @_exports "exports")) @definition.constant

(assignment_expression
  left: (member_expression
    object: [
      (identifier) @container
      (member_expression
        object: (identifier) @container
        property: (property_identifier) @_prototype)
    ]
    property: (property_identifier) @name)
  right: [
    (arrow_function)
    (function_expression)
  ]
  (#eq? @_prototype "prototype")) @definition.method

[
  (statement_block) @local
  (arrow_function
    body: (_) @local)
]

(call_expression
  function: [
    (function_expression
      body: (_) @exposed)
    (member_expression
      object: (function_expression
        body: (_) @exposed))
    (parenthesized_expression
      (function_expression
        body: (_) @exposed))
    (parenthesized_expression
      (arrow_function
        body: (_) @exposed))
    (member_expression
      object: (parenthesized_expression
        (function_expression
          body: (_) @exposed)))
  ])
