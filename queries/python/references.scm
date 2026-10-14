(identifier) @name

[
  (function_definition)
  (lambda)
] @scope.function

[
  (list_comprehension)
  (set_comprehension)
  (dictionary_comprehension)
  (generator_expression)
  (class_definition)
  (type_alias_statement)
] @scope

(class_definition
  body: (block) @scope.class)

(function_definition
  return_type: (_) @outside)

(class_definition
  superclasses: (_) @outside)

(typed_parameter
  type: (_) @outside)

(typed_default_parameter
  type: (_) @outside
  value: (_) @outside)

(default_parameter
  value: (_) @outside)

(_
  body: (_)
  .
  (for_in_clause
    right: (_) @outside))

(function_definition
  name: (identifier) @definition.outer)

(class_definition
  name: (identifier) @definition.outer)

(type_alias_statement
  left: (type
    [
      (identifier) @definition.outer
      (generic_type
        .
        (identifier) @definition.outer
        (type_parameter
          (type
            (identifier) @definition)))
    ]))

(_
  type_parameters: (type_parameter
    (type
      [
        (identifier) @definition
        (constrained_type
          .
          (type
            (identifier) @definition))
      ])))

(parameters
  (identifier) @definition @write)

(lambda_parameters
  (identifier) @definition @write)

(default_parameter
  name: (identifier) @definition @write)

(typed_parameter
  .
  (identifier) @definition @write)

(typed_default_parameter
  name: (identifier) @definition @write)

(list_splat_pattern
  (identifier) @definition @write)

(dictionary_splat_pattern
  (identifier) @definition @write)

(assignment
  left: (identifier) @definition)

(assignment
  left: (identifier) @write
  right: (_))

(pattern_list
  (identifier) @definition @write)

(tuple_pattern
  (identifier) @definition @write)

(list_pattern
  (identifier) @definition @write)

(augmented_assignment
  left: (identifier) @definition @write)

(named_expression
  name: (identifier) @definition.function @write)

(for_statement
  left: (identifier) @definition @write)

(for_in_clause
  left: (identifier) @definition @write)

(as_pattern_target
  (identifier) @definition @write)

(case_pattern
  (dotted_name
    .
    (identifier) @definition @write
    .))

(keyword_pattern
  (dotted_name
    .
    (identifier) @definition @write
    .))

(case_pattern
  (as_pattern
    (identifier) @definition @write))

(splat_pattern
  (identifier) @definition @write)

(global_statement
  (identifier) @name.global)

(nonlocal_statement
  (identifier) @name.outer)

(attribute
  attribute: (identifier) @member)

(assignment
  left: (attribute
    attribute: (identifier) @write))

(augmented_assignment
  left: (attribute
    attribute: (identifier) @write))

(for_statement
  left: (attribute
    attribute: (identifier) @write))

(pattern_list
  (attribute
    attribute: (identifier) @write))

(tuple_pattern
  (attribute
    attribute: (identifier) @write))

(as_pattern_target
  (attribute
    attribute: (identifier) @write))

(keyword_argument
  name: (identifier) @label)

(keyword_pattern
  .
  (identifier) @label)

(import_statement
  name: (dotted_name
    .
    (identifier) @definition))

(import_from_statement
  name: (dotted_name
    (identifier) @definition))

(dotted_name
  (identifier)
  (identifier) @member)

(import_from_statement
  module_name: (dotted_name
    (identifier) @module))

(relative_import
  (dotted_name
    (identifier) @module))

(import_statement
  name: (aliased_import
    name: (dotted_name
      (identifier) @module)))

(import_from_statement
  name: (aliased_import
    name: (dotted_name
      (identifier) @member)))

(aliased_import
  alias: (identifier) @definition)
