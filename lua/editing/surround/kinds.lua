local brackets = require("editing.surround.brackets")
local delimiters = require("editing.delimiters")
local quotes = require("editing.surround.quotes")
local tag = require("editing.surround.tag")

local round, square, curly = { open = "(", close = ")" }, { open = "[", close = "]" }, { open = "{", close = "}" }
local angle = { open = "<", close = ">" }

local kinds = {
  b = {
    name = "brackets",
    find = function()
      return brackets.find({ round, square, curly })
    end,
  },
  q = {
    name = "quotes",
    find = function()
      return quotes.find(delimiters.quotes)
    end,
  },
  t = { name = "tag", find = tag.find, ask_text = tag.ask },
}

for _, text in ipairs({ round, square, curly, angle }) do
  for _, char in pairs(text) do
    kinds[char] = {
      name = char,
      text = text,
      find = function()
        return brackets.find({ text })
      end,
    }
  end
end

for _, char in ipairs({ "*", "_", unpack(delimiters.quotes) }) do
  kinds[char] = {
    name = char,
    text = { open = char, close = char },
    find = function()
      return quotes.find({ char })
    end,
  }
end

return kinds
