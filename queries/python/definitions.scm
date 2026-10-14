(class_definition
  name: (identifier) @name) @definition.class

(function_definition
  name: (identifier) @name
  body: (_) @local) @definition.function

(lambda
  body: (_) @local)

(type_alias_statement
  left: (type
    [
      (identifier) @name
      (generic_type
        (identifier) @name)
    ])) @definition.type

(assignment
  left: (identifier) @name
  (#lua-match? @name "^_*[A-Z][A-Z0-9_]*$")) @definition.constant

(assignment
  left: (identifier) @name) @definition.variable

(assignment
  left: (pattern_list
    (identifier) @name)) @definition.variable

(assignment
  left: (attribute
    object: (identifier) @_self
    attribute: (identifier) @name)
  (#eq? @_self "self")
  (#set! member "yes")) @definition.field

(assignment
  left: (pattern_list
    (attribute
      object: (identifier) @_self
      attribute: (identifier) @name))
  (#eq? @_self "self")
  (#set! member "yes")) @definition.field
