; extends

(class_declaration
  name: (type_identifier) @local.definition.type)

(class_declaration
  name: (user_type
    (type_identifier) @local.definition.type))

(protocol_declaration
  name: (type_identifier) @local.definition.type)

(typealias_declaration
  name: (type_identifier) @local.definition.type)

(protocol_function_declaration
  name: (simple_identifier) @local.definition.function)

(class_body
  (property_declaration
    name: (pattern
      bound_identifier: (simple_identifier) @local.definition.field)))
