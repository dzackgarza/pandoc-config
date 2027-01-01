-- Numbers and cross references of a document.
--
-- A reference such as @fig:a or [see @lem:b, part 2] is resolved here for each
-- writer, so that each output has the same words and the same number. In a PDF,
-- TeX counts, and the reference is a \cref. HTML, Word and the others have no
-- counter, so this filter counts as TeX does with the template of the document:
-- the rules are `numbering` of authoring.json, which the editor reads too, and
-- tests/test-cross-references.sh holds them to the PDF.
--
-- pandoc-crossref writes the captions, the labels and the numbers of formulas.
-- It takes each number from the `label` that this filter sets. Its own
-- references are not used: in TeX they drop the text of [see @fig:a, left],
-- and they know no theorem.
--
-- The metadata field `numbering-template` names the TeX template of the
-- document, as an export of a Project to HTML does for the template of its
-- PDF. Without it the rules are those of the default template.
--
-- The metadata field `numbering-context` is for an input that is a part of a
-- document, as the paragraphs that an editor copies. It holds JSON that says
-- how far the document has counted before the part and what its references
-- print:
--
--   sections     the count of each level of headings
--   counts       the count of each other counter
--   scopes       the sections in which each other counter began
--   lastSection  {number, kind, count, scope} of the last numbered heading
--   targets      {number, kind, count, scope, place} of each label that the
--                part refers to, with its place among the others

local directory = pandoc.path.directory(PANDOC_SCRIPT_FILE)
local language = dofile(pandoc.path.join({directory, "authoring.lua"}))
local stringify = pandoc.utils.stringify

local TEX = FORMAT:match "latex" or FORMAT:match "beamer"
local HTML = FORMAT:match "html" or FORMAT:match "^epub"
  or pandoc.List({"revealjs", "slidy", "s5", "dzslides", "slideous"}):includes(FORMAT)
-- The writers that print the number of a heading that has one.
local NUMBERS_HEADINGS = HTML or FORMAT == "docx"

local NUMBERED_MATH = language.numbering.mathEnvironments

---------------------------------------------------------------------------
-- Counters
---------------------------------------------------------------------------

local Counters = {}
Counters.__index = Counters

function Counters.new(scheme)
  return setmetatable({
    scheme = scheme, sections = {}, counts = {}, scopes = {}, last_section = {number = "", kind = "sec", count = 0, scope = ""},
  }, Counters)
end

-- The decoder of JSON gives each count as a float, which Lua writes as 1.0.
local function with_integers(value)
  if type(value) == "table" then
    for key, field in pairs(value) do
      value[key] = with_integers(field)
    end
  end
  return math.type(value) == "float" and math.tointeger(value) or value
end

-- Goes on where the document has counted to before the input.
function Counters:resume(context)
  self.sections, self.counts, self.scopes = context.sections, context.counts, context.scopes
  self.last_section = context.lastSection
end

local function written(style, count)
  local separator, sample = style:match("^(.-)(.)$")
  if sample == "I" then
    return separator .. pandoc.utils.to_roman_numeral(count)
  end
  if sample == "A" then
    return count == 0 and separator or separator .. string.char(64 + count)
  end
  return separator .. count
end

-- The number of the section at a level, as \thesection and its like print
-- it. TeX prints a level that has not begun with the count zero.
function Counters:section_number(level)
  local rules = self.scheme.sections
  local number = ""
  for i = 1, level do
    if i == level or not rules[i].standsAlone then
      number = number .. written(rules[i].number, self.sections[i] or 0)
    end
  end
  return number
end

-- Counts a heading. A level that the template does not number has the
-- number of the section around it, which is what a TeX reference prints.
function Counters:heading(level, numbered)
  local rules = self.scheme.sections
  if not numbered or level > #rules then
    return self.last_section, false
  end
  self.sections[level] = (self.sections[level] or 0) + 1
  if not rules[level].standsAlone then
    for deeper = level + 1, #rules do
      self.sections[deeper] = 0
    end
  end
  self.last_section = {
    number = self:section_number(level), kind = rules[level].word, count = self.sections[level],
    scope = level .. " " .. self:section_number(level - 1),
  }
  return self.last_section, true
end

-- Counts one element of a counter that starts again with each section of a
-- level. A chapter that has not begun has no part in the number of a figure:
-- the report class writes it so.
function Counters:step(counter, within)
  local scope = {}
  for i = 1, within do
    if not self.scheme.sections[i].standsAlone then
      scope[#scope + 1] = self.sections[i] or 0
    end
  end
  local key = table.concat(scope, ".")
  if self.scopes[counter] ~= key then
    self.scopes[counter] = key
    self.counts[counter] = 0
  end
  self.counts[counter] = self.counts[counter] + 1
  local count = tostring(self.counts[counter])
  local begun = within > 0 and (not self.scheme.within[counter] or (self.sections[within] or 0) > 0)
  return begun and self:section_number(within) .. "." .. count or count, self.counts[counter], key
end

function Counters:element(kind)
  return self:step(kind, self.scheme.within[kind] or 0)
end

function Counters:theorem(class)
  local rules = self.scheme.theorems
  local own = pandoc.List(rules.ownCounter):includes(class)
  return self:step(own and class or "theorem", rules.within)
end

-- Only the rows, figures and tables of an environment are counted.
local function counts(tex)
  return tex:find("\\begin", 1, true) ~= nil
end

---------------------------------------------------------------------------
-- Raw TeX
---------------------------------------------------------------------------

-- Gives each row of the numbered math environments of raw TeX its number,
-- and counts the figures and tables that raw TeX sets itself. A row ends at
-- a \\ of the environment itself, not of one inside it.
-- `labelled(id, number)` hears of each \label of a row.
local function number_raw_tex(text, counters, labelled)
  local out, position, stack = {}, 1, {}
  local depth = 0
  local function copy(to)
    out[#out + 1] = text:sub(position, to)
    position = to + 1
  end
  local function end_row(frame)
    if not frame.tagged then
      local number, count, scope = counters:element("eq")
      out[#out + 1] = "\\tag{" .. number .. "}"
      if frame.label then
        labelled(frame.label, number, count, scope)
      end
    end
    frame.tagged, frame.label = false, nil
  end
  while position <= #text do
    local at = text:find("[\\{}%%]", position)
    if not at then
      copy(#text)
      break
    end
    local sign = text:sub(at, at)
    if at > position then
      copy(at - 1)
    end
    local frame = stack[#stack]
    if sign == "%" then
      copy((text:find("\n", at, true) or #text + 1) - 1)
    elseif sign == "{" then
      depth = depth + 1
      copy(at)
    elseif sign == "}" then
      depth = depth - 1
      copy(at)
    else
      local command = text:match("^\\%a+%*?", at) or text:sub(at, at + 1)
      local name = text:match("^%s*{([^{}]*)}", at + #command)
      if command == "\\begin" and name then
        stack[#stack + 1] = {
          name = name, rows = NUMBERED_MATH[name], depth = depth,
          float = (name == "figure" and "fig") or (name == "table" and "tbl") or nil,
        }
      elseif command == "\\end" and frame and frame.name == name then
        if frame.rows then
          end_row(frame)
        end
        stack[#stack] = nil
      elseif frame and frame.rows == "each" and command == "\\\\" and depth == frame.depth then
        end_row(frame)
      elseif frame and frame.rows and (command == "\\tag" or command == "\\tag*"
          or command == "\\notag" or command == "\\nonumber") then
        frame.tagged = true
      elseif frame and frame.rows and command == "\\label" and name then
        -- The number is written out, and the link target of the row is set
        -- beside the formula.
        frame.label = name
        position = at + #text:match("^\\label%s*{[^{}]*}", at)
        goto next
      elseif command == "\\caption" then
        for _, open in ipairs(stack) do
          if open.float then
            counters:element(open.float)
            break
          end
        end
      end
      copy(at + #command - 1)
    end
    ::next::
  end
  return table.concat(out)
end

---------------------------------------------------------------------------
-- Paragraphs with nothing to number
---------------------------------------------------------------------------

-- Most of a document is paragraphs in which nothing is counted, labelled or
-- referred to. Each pass of this filter walks the whole document, and
-- pandoc-crossref is a program that gets it as JSON and answers it as JSON.
-- So a mark with a number goes through them in place of each such paragraph,
-- and their time follows what there is to number.
local ASIDE = "cross-references-aside"

-- Answers the blocks with the marks, and the paragraphs by their number.
local function set_aside(blocks)
  local count, current, after_code = 0, 0, false
  local stays = {}
  local function paragraph()
    count = count + 1
    current = count
    stays[current] = after_code
    after_code = false
  end
  local function stay()
    stays[current] = true
  end
  local function whole()
    return nil, false
  end
  -- A figure, table or code block that is a div has its caption in it.
  local function float(el)
    if el.identifier:match "^%l+:." and not language.numbers_theorem(el.classes[1] or "") then
      return nil, false
    end
  end
  blocks:walk {
    traverse = "topdown",
    Para = paragraph, Plain = paragraph,
    Header = whole, Figure = whole, Table = whole, Div = float,
    -- pandoc-crossref takes the caption of a code block from the paragraph
    -- before or after it.
    CodeBlock = function()
      stay()
      after_code = true
    end,
    Cite = stay, Span = stay, Image = stay,
    -- A formula can have its label after it, and pandoc-crossref numbers each
    -- one with `autoEqnLabels`.
    Math = function(el)
      if el.mathtype == "DisplayMath" then
        stay()
      end
    end,
    RawInline = function(el)
      if counts(el.text) then
        stay()
      end
    end,
    -- The paragraphs of a note stand inside another one.
    Note = function()
      stay()
      return nil, false
    end,
  }

  local paragraphs, at = {}, 0
  local function aside(el)
    at = at + 1
    if not stays[at] then
      paragraphs[at] = el
      return pandoc.Plain {pandoc.RawInline(ASIDE, tostring(at))}, false
    end
    return nil, false
  end
  return blocks:walk {
    traverse = "topdown",
    Para = aside, Plain = aside,
    Header = whole, Figure = whole, Table = whole, Div = float,
  }, paragraphs
end

local function put_back(blocks, paragraphs)
  return blocks:walk {
    Plain = function(el)
      local content = el.content
      local mark = content[#content]
      if mark and mark.t == "RawInline" and mark.format == ASIDE then
        local own = paragraphs[tonumber(mark.text)]
        -- A theorem has its head before its first paragraph.
        if #content > 1 then
          content:remove()
          content:extend(own.content)
          own.content = content
        end
        return own
      end
    end,
  }
end

---------------------------------------------------------------------------
-- The document
---------------------------------------------------------------------------

local function caption_of(element)
  return element.caption and #element.caption.long > 0
end

-- What a reference to a label prints: its kind and number, the count that is
-- the last part of the number and what that count belongs to, and its place in
-- the document.
local targets = {}
local rows = {}

-- The labels that the document has given their numbers. Those that are
-- outside the input have their places among the others.
local function resume_targets(known)
  for id, entry in pairs(known) do
    targets[id] = entry
  end
end

local function target(id, kind, number, count, scope)
  if id ~= "" and not targets[id] then
    targets[id] = {kind = kind, number = number, count = count, scope = scope, place = #targets + 1}
    targets[#targets + 1] = id
  end
end

-- The attributes that pandoc-crossref reads behind a formula or at the end
-- of the caption of a table, and the index of their last inline.
local function attributes_at(inlines, at, kind)
  if not (inlines[at] and inlines[at].t == "Str"
      and inlines[at].text:match("^{#" .. kind .. ":[^%s{}]")) then
    return nil
  end
  for last = at, #inlines do
    if inlines[last].t == "Str" and inlines[last].text:match "}$" then
      local text = pandoc.write(pandoc.Pandoc {pandoc.Plain {table.unpack(inlines, at, last)}}, "plain")
      local span = pandoc.read("[x]" .. text:gsub("[“”]", '"'):gsub("%s+$", ""), "markdown").blocks[1].content[1]
      return span.t == "Span" and span.attr or nil, last
    end
  end
end

-- Sets the number of each element, in the order of the document.
local function labels_formula(inlines)
  local formula = false
  for _, el in ipairs(inlines) do
    local name = el.t
    if formula and name == "Str" and el.text:find("{#eq:", 1, true) == 1 then
      return true
    elseif name ~= "Space" and name ~= "SoftBreak" then
      formula = name == "Math" and el.mathtype == "DisplayMath"
    end
  end
  return false
end

local function numbered(doc, counters)
  local anonymous = 0
  -- pandoc-crossref writes the caption of a labelled element only.
  local function label(element, kind)
    local number, count, scope = counters:element(kind)
    if element.identifier:match("^" .. kind .. ":.") then
      target(element.identifier, kind, number, count, scope)
    else
      anonymous = anonymous + 1
      element.attributes["cross-references-id"] = element.identifier
      element.identifier = kind .. ":cross-references-" .. anonymous
    end
    element.attributes.label = number
    return element
  end

  -- The images of a figure that is a div have the letters a, b and so on.
  local function subfigures(figure)
    local number, count = figure.attributes.label, 0
    figure:walk {
      Image = function(image)
        count = count + 1
        if image.identifier:match "^fig:." then
          target(image.identifier, "fig", number .. string.char(96 + count), count, "figure " .. number)
        end
      end,
    }
  end

  -- Numbers raw TeX. For each \label in it pandoc-crossref gets a formula
  -- with the id and the number, which `finished` empties: the target of the
  -- references.
  local function raw(text)
    local anchors = pandoc.Inlines {}
    if not counts(text) then
      return text, anchors
    end
    text = number_raw_tex(text, counters, function(id, number, count, scope)
      if id:match "^eq:." then
        rows[id] = true
        target(id, "eq", number, count, scope)
        anchors:insert(pandoc.Span(
          {pandoc.Math("DisplayMath", "")}, pandoc.Attr(id, {}, {label = number})))
      end
    end)
    return text, anchors
  end

  return doc:walk {
    traverse = "topdown",
    Header = function(el)
      local section, own = counters:heading(el.level, not el.classes:includes "unnumbered")
      local number = section.number
      el.attributes["cross-references-level"] = tostring(el.level)
      if own then
        el.attributes.number = number
      end
      if el.identifier:match "^sec:." then
        target(el.identifier, section.kind, number, section.count, section.scope)
        -- pandoc-crossref joins the numbers of the levels above a heading.
        -- At the first level the label is the whole number.
        el.attributes.label = number
        el.level = 1
        if el.classes:includes "unnumbered" then
          el.classes = el.classes:filter(function(class) return class ~= "unnumbered" end)
          el.attributes["cross-references-unnumbered"] = "1"
        end
      end
      return el, false
    end,
    Div = function(el)
      local class = el.classes[1]
      if class and language.numbers_theorem(class) then
        local number, count, scope = counters:theorem(class)
        el.attributes.number = number
        target(el.identifier, class, number, count, scope)
        return el
      end
      for _, kind in ipairs {"fig", "tbl", "lst"} do
        if el.identifier:match("^" .. kind .. ":.") then
          label(el, kind)
          if kind == "fig" then
            subfigures(el)
          end
          return el, false
        end
      end
    end,
    Figure = function(el)
      if caption_of(el) then
        return label(el, "fig"), false
      end
    end,
    Table = function(el)
      if caption_of(el) then
        local text = el.caption.long[#el.caption.long].content
        for at = 1, text and #text or 0 do
          local attr, last = attributes_at(text, at, "tbl")
          if attr and last == #text then
            el.attr = attr
            local rest = pandoc.Inlines {table.unpack(text, 1, at - 1)}
            if #rest > 0 and rest[#rest].t == "Space" then
              rest:remove()
            end
            local long = el.caption.long
            long[#long].content = rest
            el.caption = {long = long}
            break
          end
        end
        return label(el, "tbl"), false
      end
    end,
    CodeBlock = function(el)
      if el.identifier:match "^lst:." then
        return label(el, "lst"), false
      end
    end,
    Inlines = function(inlines)
      if not labels_formula(inlines) then
        return nil
      end
      local out = pandoc.Inlines {}
      local i = 1
      while i <= #inlines do
        local el = inlines[i]
        local after = inlines[i + 1]
        local at = after and (after.t == "Space" or after.t == "SoftBreak") and i + 2 or i + 1
        local attr, last
        if el.t == "Math" and el.mathtype == "DisplayMath" then
          attr, last = attributes_at(inlines, at, "eq")
        end
        if attr then
          out:insert(pandoc.Span({el}, attr))
          i = last + 1
        else
          out:insert(el)
          i = i + 1
        end
      end
      return out
    end,
    Span = function(el)
      if el.identifier:match "^eq:." and #el.content == 1 and el.content[1].t == "Math" then
        return label(el, "eq"), false
      end
    end,
    Math = function(el)
      if el.mathtype == "DisplayMath" then
        local anchors
        el.text, anchors = raw(el.text)
        anchors:insert(el)
        return anchors, false
      end
    end,
    RawBlock = function(el)
      if el.format:match "tex" then
        local anchors
        el.text, anchors = raw(el.text)
        return #anchors > 0 and {pandoc.Plain(anchors), el} or el, false
      end
    end,
    RawInline = function(el)
      if el.format:match "tex" then
        local anchors
        el.text, anchors = raw(el.text)
        anchors:insert(el)
        return anchors, false
      end
    end,
  }
end

---------------------------------------------------------------------------
-- References
---------------------------------------------------------------------------

local KINDS = pandoc.List {"sec", "eq", "fig", "tbl", "lst"}

-- @Fig:a is @fig:a at the start of a sentence.
local function key_of(id)
  local lowered = id:gsub("^%u", string.lower)
  return KINDS:includes(lowered:match "^(%l+):.") and lowered or id, lowered ~= id
end

local function is_key(id)
  return language.is_theorem_key(id) or KINDS:includes((key_of(id)):match "^(%l+):.")
end

local function words(kind)
  local pair = language.numbering.words[kind]
  if pair then
    return pair
  end
  local name = language.labels[kind]:lower()
  return {name, (name:gsub("y$", "ie")) .. "s"}
end

-- Joins as cleveref does.
local function join(out, list, last, write)
  for i, item in ipairs(list) do
    if i > 1 then
      out:extend(pandoc.Inlines(i < #list and ", " or #list == 2 and " and " or last))
    end
    write(item)
  end
end

-- Numbers in the order of the document, three or more that follow each other
-- as a range.
local function ranges(items)
  items:sort(function(a, b) return a.target.place < b.target.place end)
  local out = pandoc.List {}
  local first = 1
  while first <= #items do
    local last = first
    while items[last + 1] and items[last + 1].target.count == items[last].target.count + 1
        and items[last + 1].target.scope == items[last].target.scope do
      last = last + 1
    end
    if last - first >= 2 then
      out:insert {items[first], items[last]}
    else
      for i = first, last do
        out:insert {items[i]}
      end
    end
    first = last + 1
  end
  return out
end

-- The words of a reference as \cref prints them: "lemma 1.2",
-- "theorems 1.1 and 1.3", "figs. 1 to 3", "lemma 1.2 and theorem 1.1".
local function refer(keys, number_only)
  local groups = pandoc.List {}
  for _, written_key in ipairs(keys) do
    local key, capital = key_of(written_key)
    local entry = targets[key]
    if not entry then
      io.stderr:write("Undefined cross-reference: " .. key .. "\n")
    end
    local kind = entry and entry.kind or key
    local group = groups:find_if(function(group) return group.kind == kind end)
    if not group then
      group = {kind = kind, capital = capital, items = pandoc.List {}}
      groups:insert(group)
    end
    group.items:insert {key = key, target = entry}
  end

  local out = pandoc.Inlines {}
  local function number(item)
    local text = item.target.number
    out:insert(pandoc.Link(item.target.kind == "eq" and "(" .. text .. ")" or text, "#" .. item.key))
  end
  join(out, groups, ", and ", function(group)
    if not group.items[1].target then
      out:insert(pandoc.Strong("¿" .. group.kind .. "?"))
      return
    end
    if not number_only then
      local word = words(group.kind)[#group.items > 1 and 2 or 1]
      if group.capital then
        word = word:gsub("^%l", string.upper)
      end
      out:insert(pandoc.Str(word .. "\u{a0}"))
    end
    join(out, ranges(group.items), " and ", function(range)
      number(range[1])
      if range[2] then
        out:extend(pandoc.Inlines " to ")
        number(range[2])
      end
    end)
  end)
  return out
end

-- The same reference in TeX. \labelcref is the number as \cref prints it.
local function refer_in_tex(keys, number_only)
  local first, capital = key_of(keys[1])
  for i, key in ipairs(keys) do
    keys[i] = key_of(key)
  end
  local command = capital and "\\Cref" or "\\cref"
  if number_only then
    command = language.is_theorem_key(first) and "\\ref" or "\\labelcref"
  end
  return pandoc.Inlines {pandoc.RawInline("latex", command .. "{" .. table.concat(keys, ",") .. "}")}
end

local function resolved(doc, write, accepts)
  return doc:walk {
    Cite = function(el)
      return language.resolve_references(el, write, true, accepts)
    end,
  }
end

-- Writes the head of a theorem into its first paragraph, as amsthm does.
local function lead_in(blocks, inlines)
  local first = blocks[1]
  if first and (first.t == "Para" or first.t == "Plain") then
    inlines:insert(pandoc.Space())
    inlines:extend(first.content)
    first.content = inlines
    blocks[1] = first
  else
    blocks:insert(1, pandoc.Para(inlines))
  end
  return blocks
end

-- What \cref needs in the preamble. The header of pandoc-crossref uses
-- \AtEndPreamble of etoolbox, which a template of the author's own need not
-- load. Cleveref knows the name of a theorem or a lemma; of the other
-- environments it learns the name from \newtheorem only with some versions of
-- amsthm, and prints "??" with the others. A name that the template sets stays.
local function latex_header()
  local lines = pandoc.List {
    "\\usepackage{etoolbox}", "\\makeatletter", "\\AtEndPreamble{%",
    "\\@ifpackageloaded{cleveref}{}{\\usepackage{cleveref}}%",
  }
  for _, theorem in ipairs(language.theorems) do
    local class = theorem.divClass
    lines:insert(("\\@ifundefined{cref@%s@name}{\\@ifundefined{cref@%s@name@preamble}{\\crefname{%s}{%s}{%s}}{}}{}%%")
      :format(class, class, class, table.unpack(words(class))))
  end
  lines:extend {"}", "\\makeatother"}
  return table.concat(lines, "\n")
end

-- Takes back what pandoc-crossref needed.
local function finished(doc)
  local function unlabel(el)
    local own = el.attributes["cross-references-id"]
    if own then
      el.identifier = own
      el.attributes["cross-references-id"] = nil
    end
    el.attributes.label = nil
    return el
  end
  return doc:walk {
    Header = function(el)
      local number = el.attributes.number
      el.level = tonumber(el.attributes["cross-references-level"])
      el.attributes["cross-references-level"] = nil
      el.attributes.label = nil
      if el.attributes["cross-references-unnumbered"] or not number then
        el.attributes["cross-references-unnumbered"] = nil
        if not el.classes:includes "unnumbered" then
          el.classes:insert "unnumbered"
        end
      elseif not NUMBERS_HEADINGS then
        el.content:insert(1, pandoc.Str(number))
        el.content:insert(2, pandoc.Space())
        el.attributes.number = nil
      end
      return el
    end,
    Div = function(el)
      local class = el.classes[1]
      if class and language.numbers_theorem(class) then
        local head = pandoc.Inlines(language.labels[class] .. " " .. el.attributes.number)
        if el.attributes.title then
          local title = pandoc.read(el.attributes.title, "markdown").blocks[1]
          head:extend(pandoc.Inlines " (")
          head:extend(title and title.content or {})
          head:insert(pandoc.Str ")")
        end
        head:insert(pandoc.Str ".")
        el.content = lead_in(el.content,
          pandoc.Inlines {pandoc.Span({pandoc.Strong(head)}, pandoc.Attr("", {"theorem-head"}))})
        if not HTML then
          el.attributes.number = nil
        end
      end
      return unlabel(el)
    end,
    Figure = unlabel, Table = unlabel, CodeBlock = unlabel,
    Span = function(el)
      if rows[el.identifier] then
        el.content = pandoc.Inlines {}
      end
      return unlabel(el)
    end,
    Image = function(el)
      el.attributes.label = nil
      return el
    end,
  }
end

local function cross_referenced(doc)
  -- The recipes set it for PANDOC_CROSSREF=no-crossref: only theorems are
  -- numbered and referred to, and each other label is left as it is written.
  local crossref = stringify(doc.meta.crossref == nil and "true" or tostring(doc.meta.crossref)) ~= "false"
  local accepts = crossref and is_key or language.is_theorem_key
  local function run(input)
    return crossref and pandoc.utils.run_json_filter(input, "pandoc-crossref", {FORMAT}) or input
  end

  if TEX then
    if doc.meta.cref == nil then
      doc.meta.cref = true
    end
    if crossref then
      local header = pandoc.MetaList {pandoc.MetaBlocks {pandoc.RawBlock("latex", latex_header())}}
      local own = doc.meta["header-includes"]
      if own and pandoc.utils.type(own) == "List" then
        header:extend(own)
      elseif own then
        header:insert(own)
      end
      doc.meta["header-includes"] = header
    end
    return run(resolved(doc, refer_in_tex, accepts))
  end

  local tex_template = doc.meta["numbering-template"]
  local scheme = language.numbering_scheme(tex_template and stringify(tex_template) or "")
  local counters = Counters.new(scheme)
  local context = doc.meta["numbering-context"]
  if context then
    context = with_integers(pandoc.json.decode(stringify(context), false))
    counters:resume(context)
    resume_targets(context.targets)
    doc.meta["numbering-context"] = nil
  end
  doc = resolved(numbered(doc, counters), refer, accepts)

  local settings = {linkReferences = true}
  local method = PANDOC_WRITER_OPTIONS.html_math_method
  if FORMAT:match "gfm" or HTML and (type(method) == "table" and method.method or method) == "mathjax" then
    settings.equationNumberTeX = pandoc.MetaString "\\tag"
    settings.eqnIndexTemplate = pandoc.MetaInlines {pandoc.Math("DisplayMath", "i")}
  end
  local own = {}
  for key, value in pairs(settings) do
    if doc.meta[key] == nil then
      doc.meta[key] = value
      own[key] = true
    end
  end
  doc = finished(run(doc))
  for key in pairs(own) do
    doc.meta[key] = nil
  end
  return doc
end

function Pandoc(doc)
  local paragraphs
  doc.blocks, paragraphs = set_aside(doc.blocks)
  doc = cross_referenced(doc)
  doc.blocks = put_back(doc.blocks, paragraphs)
  return doc
end
