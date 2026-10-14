; extends

((unquoted_string) @boolean
  (#any-of? @boolean "yes" "no" "on" "off"))

((unquoted_string) @number
  (#lua-match? @number "^%d+%.?%d*%a+$"))
