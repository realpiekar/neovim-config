(identifier) @column

(object_reference
  name: (identifier) @table)

(object_reference
  schema: (identifier) @schema)

(object_reference
  database: (identifier) @schema)

(relation
  alias: (identifier) @table)

(cte
  .
  (identifier) @table)

(invocation
  (object_reference
    name: (identifier) @function))

(create_function
  .
  (keyword_create)
  (object_reference
    name: (identifier) @function))

(create_index
  column: (identifier) @index)

(function_language
  (identifier) @language)

(assignment
  left: (field
    name: (identifier) @write))
