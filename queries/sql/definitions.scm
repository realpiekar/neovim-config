(create_table
  (object_reference
    schema: (identifier)? @container
    name: (identifier) @name)) @definition.table

[
  (create_view
    (object_reference
      schema: (identifier)? @container
      name: (identifier) @name))
  (create_materialized_view
    (object_reference
      schema: (identifier)? @container
      name: (identifier) @name))
] @definition.view

(create_type
  (object_reference
    schema: (identifier)? @container
    name: (identifier) @name)) @definition.type

(create_function
  .
  (keyword_create)
  (keyword_function)
  .
  (object_reference
    schema: (identifier)? @container
    name: (identifier) @name)) @definition.function

(create_procedure
  (keyword_procedure)
  .
  (object_reference
    schema: (identifier)? @container
    name: (identifier) @name)) @definition.procedure

(ERROR
  (keyword_create)
  .
  (keyword_or)?
  .
  (keyword_replace)?
  .
  (keyword_function) @definition.function
  .
  (object_reference
    schema: (identifier)? @container
    name: (identifier) @name))

(ERROR
  (keyword_create)
  .
  (keyword_or)?
  .
  (keyword_replace)?
  .
  (keyword_procedure) @definition.procedure
  .
  (object_reference
    schema: (identifier)? @container
    name: (identifier) @name))

(ERROR
  (keyword_create)
  .
  (keyword_or)?
  .
  (keyword_replace)?
  .
  (keyword_temporary)?
  .
  (keyword_table) @definition.table
  .
  (keyword_if)?
  .
  (keyword_not)?
  .
  (keyword_exists)?
  .
  (object_reference
    schema: (identifier)? @container
    name: (identifier) @name))

(ERROR
  (keyword_create)
  .
  (keyword_or)?
  .
  (keyword_replace)?
  .
  (keyword_materialized)?
  .
  (keyword_view) @definition.view
  .
  (keyword_if)?
  .
  (keyword_not)?
  .
  (keyword_exists)?
  .
  (object_reference
    schema: (identifier)? @container
    name: (identifier) @name))
