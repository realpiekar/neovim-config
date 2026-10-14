return function(text)
  local words = {}
  for word in text:gmatch("%S+") do
    words[word] = true
  end
  return words
end
