require("jit.opt").start("sizemcode=256", "maxmcode=16384", "maxtrace=8000")
local M = {}

local byte, huge = string.byte, math.huge
local space, punctuation, other = 0, 1, 2
local max_label, max_nested = 999, 32

local function pairs_of(chars)
  local result = {}
  for plain, char in chars:gmatch("([%d+-])([\128-\255]+)") do
    result[plain] = char
  end
  return result
end

local superscript = pairs_of("0⁰1¹2²3³4⁴5⁵6⁶7⁷8⁸9⁹+⁺-⁻")
local subscript = pairs_of("0₀1₁2₂3₃4₄5₅6₆7₇8₈9₉+₊-₋")

local entities = {}
local entity_names = [[
  160 nbsp iexcl cent pound curren yen brvbar sect uml copy ordf laquo not shy reg macr deg plusmn sup2 sup3 acute micro
  para middot cedil sup1 ordm raquo frac14 frac12 frac34 iquest Agrave Aacute Acirc Atilde Auml Aring AElig Ccedil Egrave
  Eacute Ecirc Euml Igrave Iacute Icirc Iuml ETH Ntilde Ograve Oacute Ocirc Otilde Ouml times Oslash Ugrave Uacute Ucirc
  Uuml Yacute THORN szlig agrave aacute acirc atilde auml aring aelig ccedil egrave eacute ecirc euml igrave iacute icirc
  iuml eth ntilde ograve oacute ocirc otilde ouml divide oslash ugrave uacute ucirc uuml yacute thorn yuml
  913 Alpha Beta Gamma Delta Epsilon Zeta Eta Theta Iota Kappa Lambda Mu Nu Xi Omicron Pi Rho 931 Sigma Tau Upsilon Phi
  Chi Psi Omega 945 alpha beta gamma delta epsilon zeta eta theta iota kappa lambda mu nu xi omicron pi rho sigmaf sigma
  tau upsilon phi chi psi omega 977 thetasym upsih 982 piv
  9 Tab NewLine 33 excl quot num dollar percnt amp apos lpar rpar ast plus comma 46 period sol 58 colon semi lt equals gt
  quest commat 91 lsqb bsol rsqb Hat lowbar grave 91 lbrack 93 rbrack 123 lcub verbar rcub 123 lbrace vert rbrace
  260 Aogon aogon Cacute cacute 280 Eogon eogon 321 Lstrok lstrok Nacute nacute 346 Sacute sacute 377 Zacute zacute
  Zdot zdot 268 Ccaron ccaron 282 Ecaron ecaron 344 Rcaron rcaron 352 Scaron scaron 381 Zcaron zcaron
  338 OElig oelig 376 Yuml 402 fnof 710 circ 732 tilde 8194 ensp emsp 8201 thinsp 8203 ZeroWidthSpace zwnj zwj lrm rlm
  8211 ndash mdash 8216 lsquo rsquo sbquo 8220 ldquo rdquo bdquo 8224 dagger Dagger bull 8230 hellip 8240 permil
  8242 prime Prime 8249 lsaquo rsaquo 8254 oline 8260 frasl 8364 euro 8465 image 8470 numero 8472 weierp 8476 real
  8482 trade 8501 alefsym 8592 larr uarr rarr darr harr 8629 crarr 8656 lArr uArr rArr dArr hArr 8704 forall 8706 part
  exist 8709 empty 8711 nabla isin notin 8715 ni 8719 prod 8721 sum minus 8727 lowast 8730 radic 8733 prop infin
  8736 ang 8743 and or cap cup int 8756 there4 8764 sim 8773 cong 8776 asymp 8800 ne equiv 8804 le ge 8834 sub sup nsub
  8838 sube supe 8853 oplus 8855 otimes 8869 perp 8901 sdot 8968 lceil rceil lfloor rfloor 10216 lang rang
  9633 squ 9633 square 9674 loz 9733 starf star 9824 spades 9827 clubs 9829 hearts diams 10003 check 10007 cross
]]

local function set(names)
  local result = {}
  for name in names:gmatch("%S+") do
    result[name] = true
  end
  return result
end

local formats = {
  b = "MarkdownStrong",
  strong = "MarkdownStrong",
  i = "MarkdownEmphasis",
  em = "MarkdownEmphasis",
  cite = "MarkdownEmphasis",
  dfn = "MarkdownEmphasis",
  var = "MarkdownEmphasis",
  s = "MarkdownStrike",
  del = "MarkdownStrike",
  strike = "MarkdownStrike",
  code = "MarkdownCode",
  kbd = "MarkdownCode",
  samp = "MarkdownCode",
  tt = "MarkdownCode",
}
local phrases = set([[
  a abbr acronym area audio base basefont bdi bdo big button canvas colgroup col data datalist embed font img input ins
  label map mark meta meter nobr object optgroup option output param picture progress q rb rp rt ruby select slot small
  source span sub sup template time track u video wbr
]])
local blocks = set([[
  address article aside blockquote body caption center dd details dialog dir div dl dt fieldset figcaption figure footer
  form h1 h2 h3 h4 h5 h6 head header hgroup hr html legend li link main menu menuitem nav ol p pre search section summary
  table tbody tfoot thead tr ul
]])
local cells = { td = true, th = true }
local media = set("audio img source video")
local flags = set([[
  allowfullscreen async autofocus autoplay checked controls default defer disabled hidden inert ismap itemscope loop
  multiple muted nowrap open playsinline readonly required reversed selected
]])
local link_schemes = set("mailto tel sms xmpp magnet")

local code_style = { hl = "MarkdownCode", verbatim = true }
local math_style = { hl = "MarkdownMath", verbatim = true }

local ascii = {}
for code = 0, 127 do
  local char = string.char(code)
  ascii[code] = char:find("[%s%z]") and space or char:find("%p") and punctuation or other
end

local wide = setmetatable({}, {
  __index = function(cache, char)
    local code, class = vim.fn.char2nr(char, true), nil
    if code == 0xA0 then
      class = space
    elseif code < 0x100 then
      local symbol = code < 0xC0 and not ("ª²³µ¹º¼½¾"):find(char, 1, true) or char == "×" or char == "÷"
      class = symbol and punctuation or other
    else
      class = math.min(vim.fn.charclass(char), other)
    end
    cache[char] = class
    return class
  end,
})

local function encode(code)
  if code == 0 or code > 0x10FFFF or code >= 0xD800 and code < 0xE000 then
    code = 0xFFFD
  end
  return code < 32 and " " or vim.fn.nr2char(code, true)
end

local next_code = 0
for word in entity_names:gmatch("%S+") do
  if word:find("^%d") then
    next_code = tonumber(word)
  else
    entities[word] = next_code
    next_code = next_code + 1
  end
end

local function class_after(text, pos)
  local code = byte(text, pos)
  return not code and space or ascii[code] or wide[text:match("^[^\128-\191]?[\128-\191]*", pos)]
end

local function class_before(text, pos)
  if pos == 1 then
    return space
  end
  local start = pos - 1
  while start > 1 and pos - start < 4 and text:find("^[\128-\191]", start) do
    start = start - 1
  end
  return ascii[byte(text, pos - 1)] or wide[text:match("^[\192-\255][\128-\191]*", start) or text:sub(pos - 1, pos - 1)]
end

local function decode_entity(text, pos)
  local name, finish = text:match("^&(%a%w*);()", pos)
  if name then
    if entities[name] then
      return encode(entities[name]), finish
    end
    return
  end
  local digits
  digits, finish = text:match("^&#(%d+);()", pos)
  if digits and #digits < 8 then
    return encode(tonumber(digits)), finish
  end
  digits, finish = text:match("^&#[xX](%x+);()", pos)
  if digits and #digits < 7 then
    return encode(tonumber(digits, 16)), finish
  end
end

local function unescape(text, special)
  special = special or "[\\&]"
  if not text:find(special) then
    return text
  end
  local pieces, from = {}, 1
  while true do
    local at = text:find(special, from)
    if not at then
      break
    end
    pieces[#pieces + 1] = text:sub(from, at - 1)
    local char, finish = text:match("^\\(%p)()", at)
    if not char then
      char, finish = decode_entity(text, at)
    end
    pieces[#pieces + 1] = char or text:sub(at, at)
    from = finish or at + 1
  end
  pieces[#pieces + 1] = text:sub(from)
  return table.concat(pieces)
end

function M.normalize(label)
  label = label:gsub("%z", "\239\191\189"):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
  return label:find("[\128-\255]") and vim.fn.tolower(label) or label:lower()
end

local function file_name(url)
  if url:find("^data:") then
    return "image"
  end
  local name = url:gsub("[?#].*$", ""):gsub("/+$", ""):match("[^/]*$")
  local decoded = name:gsub("%%(%x%x)", function(digits)
    return string.char(tonumber(digits, 16))
  end)
  return name == "" and url or decoded:find("%c") and name or decoded
end

local function seek(ctx, needle, from)
  local at = ctx.found[needle]
  if not at or at < from then
    at = ctx.text:find(needle, from, true) or huge
    ctx.found[needle] = at
  end
  return at
end

local function line_at(ctx, pos)
  while ctx.newline < pos do
    ctx.line = ctx.line + 1
    ctx.newline = ctx.text:find("\n", ctx.newline + 1, true) or huge
  end
  return ctx.line
end

local function add(ctx, pos, text, style)
  local token = { text = text, line = line_at(ctx, pos), style = style }
  ctx.tokens[#ctx.tokens + 1] = token
  return token
end

local function add_break(ctx, pos)
  add(ctx, pos, "").line_break = true
end

local function add_lines(ctx, pos, text, style, keep_breaks)
  local from = 1
  while true do
    local newline = text:find("\n", from, true)
    if not newline then
      break
    end
    add(ctx, pos + from - 1, text:sub(from, newline - 1) .. (keep_breaks and "" or " "), style)
    if keep_breaks then
      add_break(ctx, pos + newline - 1)
    end
    from = newline + 1
  end
  add(ctx, pos + from - 1, text:sub(from), style)
end

local function start_line(ctx, pos)
  ctx.lead, ctx.line_tag = ctx.text:match("^[ \t]*()", pos), #ctx.tags + 1
  return ctx.lead
end

local function end_line(ctx, pos)
  if ctx.lead == pos then
    for index = ctx.line_tag, #ctx.tags do
      ctx.tags[index].solo = true
    end
  end
end

local function flush(ctx, pos, suffix)
  if ctx.from < pos then
    add(ctx, ctx.from, ctx.text:sub(ctx.from, pos - 1) .. (suffix or ""))
  elseif suffix then
    add(ctx, ctx.from, suffix)
  end
  ctx.from = pos
end

local function consume(ctx, pos)
  ctx.from = pos
  return pos
end

local function remove_delimiter(ctx, delimiter)
  if delimiter.previous then
    delimiter.previous.next = delimiter.next
  end
  if delimiter.next then
    delimiter.next.previous = delimiter.previous
  else
    ctx.delimiter = delimiter.previous
  end
end

local function drop_delimiters(ctx, floor)
  while ctx.delimiter and ctx.delimiter.index > floor do
    ctx.delimiter = ctx.delimiter.previous
  end
  if ctx.delimiter then
    ctx.delimiter.next = nil
  end
end

local function matches(opener, closer)
  return opener.can_open and opener.char == closer.char
    and (opener.char == "~" or not (opener.can_close or closer.can_open)
      or (opener.size + closer.size) % 3 ~= 0 or opener.size % 3 == 0)
end

local function use(delimiter, side, entry, size)
  local token = delimiter.token
  if token[side] then
    table.insert(token[side], entry)
  else
    token[side] = { entry }
  end
  delimiter.left = delimiter.left - size
  token.text = delimiter.char:rep(delimiter.left)
end

local function join(ctx, opener, closer)
  local size = (opener.left > 1 and closer.left > 1) and 2 or 1
  local entry = {
    hl = opener.char == "~" and "MarkdownStrike" or size == 2 and "MarkdownStrong" or "MarkdownEmphasis",
  }
  use(opener, "opens", entry, size)
  use(closer, "closes", entry, size)
  opener.next, closer.previous = closer, opener
  if opener.left == 0 then
    remove_delimiter(ctx, opener)
  end
  if closer.left > 0 then
    return closer
  end
  remove_delimiter(ctx, closer)
  return closer.next
end

local function process_emphasis(ctx, floor)
  local closer = ctx.delimiter
  if not closer or closer.index <= floor then
    return
  end
  while closer.previous and closer.previous.index > floor do
    closer = closer.previous
  end
  local floors = {}
  while closer do
    if not closer.can_close then
      closer = closer.next
    else
      local key = closer.char .. closer.size % 3 .. (closer.can_open and "o" or "c")
      local limit, opener = floors[key] or floor, closer.previous
      while opener and opener.index > limit and not matches(opener, closer) do
        opener = opener.previous
      end
      if opener and opener.index > limit then
        closer = join(ctx, opener, closer)
      else
        floors[key] = closer.index - 1
        local following = closer.next
        if not closer.can_open then
          remove_delimiter(ctx, closer)
        end
        closer = following
      end
    end
  end
  drop_delimiters(ctx, floor)
end

local function add_delimiter(ctx, pos, finish, can_open, can_close)
  if not can_open and not can_close then
    return finish
  end
  flush(ctx, pos)
  ctx.delimiter_count = ctx.delimiter_count + 1
  local delimiter = {
    token = add(ctx, pos, ctx.text:sub(pos, finish - 1)),
    char = ctx.text:sub(pos, pos),
    size = finish - pos,
    left = finish - pos,
    can_open = can_open,
    can_close = can_close,
    index = ctx.delimiter_count,
    previous = ctx.delimiter,
  }
  if ctx.delimiter then
    ctx.delimiter.next = delimiter
  end
  ctx.delimiter = delimiter
  return consume(ctx, finish)
end

local function flanks(text, pos, finish)
  local before, after = class_before(text, pos), class_after(text, finish)
  local left = after ~= space and (after ~= punctuation or before ~= other)
  local right = before ~= space and (before ~= punctuation or after ~= other)
  return left, right, before, after
end

local function on_star(ctx, pos)
  local finish = ctx.text:match("^%*+()", pos)
  local left, right = flanks(ctx.text, pos, finish)
  return add_delimiter(ctx, pos, finish, left, right)
end

local function on_underscore(ctx, pos)
  local finish = ctx.text:match("^_+()", pos)
  local left, right, before, after = flanks(ctx.text, pos, finish)
  return add_delimiter(ctx, pos, finish, left and (not right or before == punctuation),
    right and (not left or after == punctuation))
end

local function on_tilde(ctx, pos)
  local finish = ctx.text:match("^~+()", pos)
  if finish - pos ~= 2 then
    return finish
  end
  return add_delimiter(ctx, pos, finish, flanks(ctx.text, pos, finish))
end

local function on_newline(ctx, pos)
  local text, stop = ctx.text, pos
  end_line(ctx, pos)
  while stop > ctx.from and text:find("^[ \t]", stop - 1) do
    stop = stop - 1
  end
  if pos - stop > 1 and text:sub(pos - 2, pos - 1) == "  " then
    flush(ctx, stop)
    add_break(ctx, pos)
  else
    flush(ctx, stop, " ")
  end
  return consume(ctx, start_line(ctx, pos + 1))
end

local function on_backslash(ctx, pos)
  local text = ctx.text
  if text:find("^\n", pos + 1) then
    flush(ctx, pos)
    add_break(ctx, pos)
    return consume(ctx, start_line(ctx, pos + 2))
  elseif text:find("^%p", pos + 1) then
    flush(ctx, pos)
    consume(ctx, pos + 1)
    return pos + 2
  end
  return pos + 1
end

local function on_ampersand(ctx, pos)
  local char, finish = decode_entity(ctx.text, pos)
  if not char then
    return pos + 1
  end
  flush(ctx, pos)
  add(ctx, pos, char)
  return consume(ctx, finish)
end

local function closing_ticks(ctx, start, size)
  if ctx.ticks_scanned then
    return (ctx.ticks[size] or 0) >= start
  end
  local from = start
  while true do
    local first, last = ctx.text:find("`+", from)
    if not first then
      ctx.ticks_scanned = true
      return false
    end
    ctx.ticks[last - first + 1] = first
    if last - first + 1 == size then
      return true
    end
    from = last + 1
  end
end

local function on_backtick(ctx, pos)
  local text = ctx.text
  local start = text:match("^`+()", pos)
  local size = start - pos
  if not closing_ticks(ctx, start, size) then
    return start
  end
  local first, last = start, nil
  repeat
    first, last = text:find("`+", last and last + 1 or start)
  until last - first + 1 == size
  local content = text:sub(start, first - 1)
  if content:find("^[ \n]") and content:find("[ \n]$") and content:find("[^ \n]") then
    content, start = content:sub(2, -2), start + 1
  end
  flush(ctx, pos)
  add_lines(ctx, start, content, code_style)
  return consume(ctx, last + 1)
end

local function closing_dollar(ctx, from)
  local text, at = ctx.text, ctx.dollar
  if at < from then
    at = from - 1
    repeat
      at = text:find("$", at + 1, true) or huge
    until at == huge or text:find("^[^%s\\$]%$", at - 1) and not text:find("^[%w${]", at + 1)
    ctx.dollar = at
  end
  return at
end

local function on_dollar(ctx, pos)
  local text = ctx.text
  local display = text:find("^%$%$", pos) ~= nil
  local start = pos + (display and 2 or 1)
  local content, close = text:find("%S", start), huge
  if display then
    close = seek(ctx, "$$", start)
  elseif content == start then
    close = closing_dollar(ctx, start + 1)
  end
  if close == huge or content >= close or seek(ctx, "`", start) < close then
    return text:match("^%$+()", pos)
  end
  local finish = close + (display and 2 or 1)
  flush(ctx, pos)
  add_lines(ctx, pos, text:sub(pos, finish - 1), math_style, display)
  return consume(ctx, finish)
end

local function footnote_at(ctx, pos)
  local label = ctx.text:match("^%[%^([^%s%[%]]+)%]", pos)
  return label and ctx.footnotes[M.normalize(label)] and label
end

local function open_bracket(ctx, pos, image)
  flush(ctx, pos)
  local finish = pos + (image and 2 or 1)
  local previous = ctx.brackets[#ctx.brackets]
  if previous then
    previous.nested = true
  end
  ctx.brackets[#ctx.brackets + 1] = {
    token = add(ctx, pos, ctx.text:sub(pos, finish - 1)),
    start = finish,
    image = image,
    active = true,
    floor = ctx.delimiter_count,
  }
  return consume(ctx, finish)
end

local function on_open_bracket(ctx, pos)
  local label = footnote_at(ctx, pos)
  if not label then
    return open_bracket(ctx, pos, false)
  end
  local shown = label:find("^%d+$") and label:gsub("%d", superscript) or "[" .. label .. "]"
  flush(ctx, pos)
  add(ctx, pos, shown, { hl = "MarkdownFootnote", url = "#fn-" .. M.normalize(label) })
  return consume(ctx, pos + #label + 3)
end

local function on_bang(ctx, pos)
  if ctx.text:find("^%[", pos + 1) and not footnote_at(ctx, pos + 1) then
    return open_bracket(ctx, pos, true)
  end
  return pos + 1
end

local function parse_destination(text, pos)
  local from, nested = pos, 0
  if text:find("^<", pos) then
    while true do
      from = text:find("[<>\n\\]", from + 1)
      local char = from and text:sub(from, from)
      if char == ">" then
        return unescape(text:sub(pos + 1, from - 1)), from + 1
      elseif char ~= "\\" then
        return
      elseif text:find("^%p", from + 1) then
        from = from + 1
      end
    end
  end
  while true do
    local at = text:find("[%s%c()\\]", from) or #text + 1
    local char = text:sub(at, at)
    if char == "(" then
      nested = nested + 1
      if nested > max_nested then
        return
      end
    elseif char == ")" and nested > 0 then
      nested = nested - 1
    elseif char == "\\" then
      at = text:find("^%p", at + 1) and at + 1 or at
    else
      if nested == 0 then
        return unescape(text:sub(pos, at - 1)), at
      end
      return
    end
    from = at + 1
  end
end

local title_ends = { ['"'] = '["\\]', ["'"] = "['\\]", ["("] = "[()\\]" }

local function skip_title(text, pos)
  local pattern = title_ends[text:sub(pos, pos)]
  while pattern do
    pos = text:find(pattern, pos + 1)
    local char = pos and text:sub(pos, pos)
    if not char or char == "(" then
      return
    elseif char ~= "\\" then
      return pos + 1
    end
    pos = pos + 1
  end
end

local function parse_target(text, pos)
  local url, after = parse_destination(text, text:match("^%(%s*()", pos))
  if not url then
    return
  end
  local title = text:match("^%s+()", after)
  if title then
    after = text:match("^%s*()", skip_title(text, title) or title)
  end
  if text:find("^%)", after) then
    return url, after + 1
  end
end

local function parse_label(text, pos)
  local at = pos
  while true do
    at = text:find("[%[%]\\]", at + 1)
    if not at or at - pos > max_label + 1 or text:find("^%[", at) then
      return
    elseif text:find("^%]", at) then
      return text:sub(pos + 1, at - 1), at + 1
    end
    at = at + 1
  end
end

local function parse_reference(ctx, opener, pos)
  if not next(ctx.links) then
    return
  end
  local label, finish
  if ctx.text:find("^%[", pos + 1) then
    label, finish = parse_label(ctx.text, pos + 1)
  end
  if not label or label == "" then
    finish = finish or pos + 1
    if opener.nested or pos - opener.start > max_label then
      return
    end
    label = ctx.text:sub(opener.start, pos - 1)
  end
  return ctx.links[M.normalize(label)], finish
end

local function deactivate_links(ctx)
  for index = #ctx.brackets, 1, -1 do
    local bracket = ctx.brackets[index]
    if not bracket.image then
      if not bracket.active then
        return
      end
      bracket.active = false
    end
  end
end

local function on_close_bracket(ctx, pos)
  local opener = table.remove(ctx.brackets)
  if not opener or not opener.active then
    return pos + 1
  end
  local url, finish
  if ctx.text:find("^%(", pos + 1) then
    url, finish = parse_target(ctx.text, pos + 1)
  end
  if not url then
    url, finish = parse_reference(ctx, opener, pos)
  end
  if not url or url == "" and opener.start == pos then
    return pos + 1
  end
  flush(ctx, pos)
  local entry = {
    hl = opener.image and "MarkdownImage" or "MarkdownLink",
    url = url,
    opaque = opener.image,
    fallback = opener.image and file_name(url) or url,
  }
  opener.token.text, opener.token.opens = "", { entry }
  add(ctx, pos, "").closes = { entry }
  process_emphasis(ctx, opener.floor)
  if not opener.image then
    deactivate_links(ctx)
  end
  return consume(ctx, finish)
end

local function tag_name(name)
  local lower = name:lower()
  return (name == lower or name == name:upper() or lower == "br") and lower or name
end

local function parse_tag(text, pos)
  local name, finish = text:match("^</(%a[%w-]*)%s*>()", pos)
  if name then
    return { name = tag_name(name), closing = true, attributes = {} }, finish
  end
  local at
  name, at = text:match("^<(%a[%w-]*)()", pos)
  if not name then
    return
  end
  local attributes, valued, odd = {}, false, false
  while true do
    local key, after = text:match("^%s+([%a_:][%w_.:-]*)()", at)
    if not key then
      break
    end
    key = key:lower()
    local value, start = "", text:match("^%s*=%s*()", after)
    valued = valued or start ~= nil or flags[key] ~= nil
    odd = odd or not start and not flags[key]
    if start then
      local quote = text:match("^[\"']", start)
      if quote then
        after = text:find(quote, start + 1, true)
        if not after then
          return
        end
        value, after = text:sub(start + 1, after - 1), after + 1
      else
        value, after = text:match("^([^%s\"'=<>`]+)()", start)
        if not value then
          return
        end
      end
    end
    attributes[key] = attributes[key] or unescape(value, "&"):gsub("%s*\n%s*", " ")
    at = after
  end
  local slash
  slash, finish = text:match("^%s*(/?)>()", at)
  if finish then
    return {
      name = tag_name(name),
      attributes = attributes,
      valued = valued,
      odd = odd,
      alone = slash == "/",
    }, finish
  end
end

local function add_media(ctx, pos, tag)
  local url, alt = tag.attributes.src or "", vim.trim(tag.attributes.alt or "")
  if alt ~= "" or url ~= "" then
    flush(ctx, pos)
    add(ctx, pos, alt ~= "" and alt or file_name(url), { hl = "MarkdownImage", url = url, opaque = true })
  end
end

local function add_tag(ctx, pos, finish, tag)
  local raw = ctx.text:sub(pos, finish - 1)
  if media[tag.name] then
    add_media(ctx, pos, tag)
  end
  flush(ctx, pos)
  if tag.name == "br" then
    add_break(ctx, pos)
    start_line(ctx, finish)
  elseif formats[tag.name] or phrases[tag.name] or blocks[tag.name] or cells[tag.name] then
    tag.token = add(ctx, pos, (raw:gsub("%s*\n%s*", " ")))
    tag.leading = ctx.lead == pos
    if tag.leading then
      ctx.lead = ctx.text:match("^[ \t]*()", finish)
    end
    ctx.tags[#ctx.tags + 1] = tag
  else
    add_lines(ctx, pos, raw)
  end
  return consume(ctx, finish)
end

local function on_less(ctx, pos)
  local text = ctx.text
  local scheme, rest, finish = text:match("^<(%a[%w+.-]+):([^%s%c<>]*)>()", pos)
  if scheme and #scheme <= 32 then
    local target = scheme .. ":" .. rest
    local known = rest:find("^//.") or rest ~= "" and link_schemes[scheme:lower()]
    flush(ctx, pos)
    if known then
      add(ctx, pos, target, { hl = "MarkdownLink", url = target })
    else
      add(ctx, pos, "<" .. target .. ">")
    end
    return consume(ctx, finish)
  end
  local mail
  mail, finish = text:match("^<([%w.!#$%%&'*+/=?^_`{|}~-]+@%w[%w-]*%.[%w.-]*)>()", pos)
  if mail and not mail:find("%.%.", mail:find("@", 1, true)) and mail:find("%w$") then
    flush(ctx, pos)
    add(ctx, pos, mail, { hl = "MarkdownLink", url = "mailto:" .. mail })
    return consume(ctx, finish)
  end
  if text:find("^<!%-%-", pos) then
    local close = text:match("^<!%-%-%-?()>", pos) or seek(ctx, "-->", pos + 4) + 2
    if close < huge then
      flush(ctx, pos)
      add(ctx, pos, "").hidden = true
      if ctx.lead == pos then
        ctx.lead = text:match("^[ \t]*()", close + 1)
      end
      return consume(ctx, close + 1)
    end
    return pos + 1
  end
  local tag
  tag, finish = parse_tag(text, pos)
  return tag and add_tag(ctx, pos, finish, tag) or pos + 1
end

local function next_scheme(ctx, from)
  local text, at = ctx.text, from
  while true do
    local colon = seek(ctx, "://", at)
    if colon == huge then
      return huge
    end
    local scheme = text:sub(math.max(colon - 5, from), colon - 1):lower():match("https?$")
    local start = scheme and colon - #scheme
    if start and text:find("^[%w\128-\255]", colon + 3) and (start == 1 or not text:find("^%w", start - 1)) then
      return start
    end
    at = colon + 3
  end
end

local function next_host(ctx, from)
  local text, at = ctx.text, from
  while true do
    local start = seek(ctx, "www.", at)
    if start == huge or text:find("^[%w\128-\255]", start + 4)
      and (start == 1 or not text:find("^[%w/.@\\-]", start - 1)) then
      return start
    end
    at = start + 4
  end
end

local brackets = { [")"] = "(", ["]"] = "[", ["}"] = "{" }

local function address_end(text, start)
  local depth, at = { ["("] = 0, ["["] = 0, ["{"] = 0 }, start
  while true do
    at = text:find("[%s%c<>\"`|()%[%]{}*~\194\226\227]", at) or #text + 1
    local char = text:sub(at, at)
    local open = brackets[char]
    if depth[char] then
      depth[char] = depth[char] + 1
    elseif open and depth[open] > 0 then
      depth[open] = depth[open] - 1
    elseif open or char:find("^[%s%c<>\"`|]") or char == "" or text:find("^%*%*", at) or text:find("^~~", at)
      or text:find("^\194[\160\171\187]", at) or text:find("^\226\128", at) or text:find("^\227\128[\128-\130]", at) then
      break
    end
    at = at + 1
  end
  local last = at - 1
  while last >= start do
    local entity = text:find("^;", last) and text:sub(math.max(start, last - 12), last):match("&#?%w+;$")
    if entity then
      last = last - #entity
    elseif text:find("^[?!.,:;*_~'\\(%[{]", last) then
      last = last - 1
    else
      break
    end
  end
  return last
end

local function add_address(ctx, pos)
  local text = ctx.text
  local stop = address_end(text, pos)
  local shown = unescape(text:sub(pos, stop))
  if not shown:find("^%a+://[%w\128-\255]") and not shown:find("^www%.[%w\128-\255]") then
    return pos + 4
  end
  flush(ctx, pos)
  add(ctx, pos, shown, { hl = "MarkdownLink", url = shown:find("^www%.") and "http://" .. shown or shown })
  return consume(ctx, stop + 1)
end

local handlers = {
  ["\n"] = on_newline,
  ["\\"] = on_backslash,
  ["`"] = on_backtick,
  ["*"] = on_star,
  ["_"] = on_underscore,
  ["~"] = on_tilde,
  ["["] = on_open_bracket,
  ["]"] = on_close_bracket,
  ["!"] = on_bang,
  ["&"] = on_ampersand,
  ["<"] = on_less,
  ["$"] = on_dollar,
}
local by_byte = {}
for char, handler in pairs(handlers) do
  by_byte[byte(char)] = handler
end

local function tokenize(ctx)
  local text, pos, at = ctx.text, 1, 0
  while true do
    if ctx.address < pos then
      ctx.address = math.min(next_scheme(ctx, pos), next_host(ctx, pos))
    end
    while at < pos or at < huge and not by_byte[byte(text, at)] do
      at = text:find("[%c%p]", math.max(at + 1, pos)) or huge
    end
    if ctx.address < at then
      pos = add_address(ctx, ctx.address)
    elseif at == huge then
      break
    else
      pos = by_byte[byte(text, at)](ctx, at)
    end
  end
  end_line(ctx, #text + 1)
  flush(ctx, #text + 1)
end

local function pair_tags(tags)
  local waiting = {}
  for _, tag in ipairs(tags) do
    local names = waiting[tag.name] or {}
    waiting[tag.name] = names
    if not tag.closing then
      names[#names + 1] = not tag.alone and tag or nil
    elseif #names > 0 then
      tag.opener = table.remove(names)
      tag.opener.closer = tag
    end
  end
end

local function apply_tags(ctx)
  pair_tags(ctx.tags)
  for _, tag in ipairs(ctx.tags) do
    local name, token, attributes = tag.name, tag.token, tag.attributes
    local block = blocks[name] or cells[name]
    local placed = tag.solo or block and (tag.leading or tag.closing) or name == "hr" or name == "wbr"
    if tag.opener or tag.closer or tag.valued or placed and not tag.odd then
      token.text, token.hidden = "", true
      token.gap = blocks[name] and "\n" or cells[name] and " " or nil
      if not tag.closing and not tag.alone then
        local entry = {
          hl = formats[name] or name == "a" and attributes.href and "MarkdownLink" or nil,
          url = name == "a" and attributes.href or nil,
          digits = name == "sup" and superscript or name == "sub" and subscript or nil,
        }
        if next(entry) then
          token.opens = { entry }
          if tag.closer then
            tag.closer.token.closes = { entry }
          end
        end
      end
    end
  end
end

local function with(groups, extra)
  local result = {}
  for index = 1, #groups do
    if groups[index] == extra then
      return groups
    end
    result[index] = groups[index]
  end
  result[#result + 1] = extra
  return result
end

local function extend(state, style)
  if state.opaque then
    return state
  end
  return {
    hl = style.hl and with(state.hl, style.hl) or state.hl,
    url = state.url or style.url,
    digits = style.digits or state.digits,
    opaque = style.opaque,
    verbatim = style.verbatim,
  }
end

local function finish_span(out)
  if out.count == 0 then
    return
  end
  local state = out.state
  out.spans[#out.spans + 1] = {
    text = table.concat(out.parts, "", 1, out.count),
    hl = state.hl[1] and with(state.hl) or nil,
    url = state.url,
    line = out.line,
  }
  out.count = 0
end

local function write_break(out, line)
  finish_span(out)
  local spans = out.spans
  local last = spans[#spans]
  while last and not last.hl and not last.url and last.text:find("[ \t]$") do
    last.text = last.text:gsub("[ \t]+$", "")
    if last.text == "" then
      spans[#spans] = nil
    end
    last = spans[#spans]
  end
  spans[#spans + 1] = { text = "\n", line = line }
  out.fresh, out.gap = true, nil
end

local function write(out, text, state, line)
  local collapsed = out.hidden and (out.count == 0 or out.parts[out.count]:find("[ \t]$"))
  if (out.fresh or out.gap or collapsed) and not state.verbatim then
    text = text:gsub("^[ \t]+", "")
  end
  if text == "" then
    return
  end
  if out.gap == "\n" then
    write_break(out, line)
  elseif out.gap then
    out.gap = nil
    write(out, " ", out.states[0], line)
  end
  if state.digits and not state.verbatim and text:find("^[%d+-]+$") then
    text = text:gsub(".", state.digits)
  end
  if state ~= out.state or line ~= out.line then
    finish_span(out)
    out.state, out.line = state, line
  end
  out.count = out.count + 1
  out.parts[out.count] = text
  out.fresh, out.hidden = false, false
  if not out.visible or out.visible < out.serial then
    out.visible = text:find("%S") and out.serial or out.visible
  end
end

local function open_entry(out, entry)
  local depth = #out.open + 1
  out.serial = out.serial + 1
  entry.serial = out.serial
  out.open[depth] = entry
  out.states[depth] = extend(out.states[depth - 1], entry)
end

local function close_entry(out, entry, line)
  if entry.fallback and (out.visible or 0) < entry.serial then
    write(out, entry.fallback, out.states[#out.open], line)
  end
  local depth = #out.open
  while depth > 0 and out.open[depth] ~= entry do
    depth = depth - 1
  end
  if depth == 0 then
    return
  end
  table.remove(out.open, depth)
  out.states[#out.open + 1] = nil
  for index = depth, #out.open do
    out.states[index] = extend(out.states[index - 1], out.open[index])
  end
end

local function render(tokens)
  local out = { spans = {}, parts = {}, count = 0, open = {}, states = { [0] = { hl = {} } }, serial = 0 }
  local style, base, styled
  for _, token in ipairs(tokens) do
    if token.closes then
      for _, entry in ipairs(token.closes) do
        close_entry(out, entry, token.line)
      end
    end
    out.hidden = out.hidden or token.hidden
    local started = out.count > 0 or out.spans[1] and not out.fresh
    if token.gap and started and out.gap ~= "\n" then
      out.gap = token.gap
    end
    if token.line_break then
      write_break(out, token.line)
    elseif token.text ~= "" then
      local state = out.states[#out.open]
      if token.style then
        if token.style ~= style or state ~= base then
          style, base, styled = token.style, state, extend(state, token.style)
        end
        state = styled
      end
      write(out, token.text, state, token.line)
    end
    if token.opens then
      for index = #token.opens, 1, -1 do
        open_entry(out, token.opens[index])
      end
    end
  end
  finish_span(out)
  return out.spans
end

function M.parse(text, refs)
  if text == "" then
    return {}
  elseif not text:find("[\n\\`*_~%[&<$]") and not text:find("://", 1, true) and not text:find("www.", 1, true) then
    return { { text = text, line = 0 } }
  end
  local ctx = {
    text = text,
    links = refs and refs.links or {},
    footnotes = refs and refs.footnotes or {},
    tokens = {},
    tags = {},
    brackets = {},
    ticks = {},
    found = {},
    from = 1,
    lead = text:match("^[ \t]*()"),
    line_tag = 1,
    line = 0,
    newline = text:find("\n", 1, true) or huge,
    address = 0,
    dollar = 0,
    delimiter_count = 0,
  }
  tokenize(ctx)
  process_emphasis(ctx, 0)
  if ctx.tags[1] then
    apply_tags(ctx)
  end
  return render(ctx.tokens)
end

return M
