(member_expression
  object: (_) @receiver
  property: (_) @member)

(variable_declarator
  name: (identifier) @variable
  value: (_) @value)

(assignment_expression
  left: (member_expression
    property: (_) @variable)
  right: (_) @value)

(for_in_statement
  left: (identifier) @variable
  right: (_) @element)
