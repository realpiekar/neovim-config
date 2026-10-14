; inherits: ecma

(class_declaration
  name: (identifier) @name) @definition.class

(class_body
  (field_definition
    property: [
      (property_identifier)
      (private_property_identifier)
    ] @name) @definition.property)
