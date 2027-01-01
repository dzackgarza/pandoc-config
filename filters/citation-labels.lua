--[[
citation-labels.lua - gives each cited work the label that the PDF prints.

The PDF prints the alphabetic labels of biblatex, e.g. [Bac01] or [BBS13a].
citeproc makes another label of its own from the same work. A work with a
`citation-label` keeps that one in citeproc, so this filter writes the label of
biblatex there. A style without labels prints the same as before.

It runs immediately before citeproc. It puts the cited works with their labels
in the metadata, in the place of the bibliography, so citeproc does not read the
.bib files a second time. Where the output has the metadata of the document
(Markdown with its front matter), the filter runs again after citeproc and
gives it back as the document has it.

The rule is that of biblatex and biber (the style `alphabetic`):
  - \DeclareLabelalphaTemplate in biblatex.def: the shorthand alone; or else the
    field `label` or the names, then the last two characters of the year.
  - One name gives three characters, and up to three names give one each. Of a
    longer list, the first name and `+` stand for all (maxalphanames=3,
    minalphanames=1).
  - normalise_string_label in Biber/Utils.pm: punctuation has no place in a
    label.
  - extraalpha: works with the same label get a, b, ... in the order of the
    bibliography, by name, year, title and volume.
The editor has the same rule (Zettlr, alphabetic-labels.ts), and both are
compared with one table of labels that biber gave
(tests/fixtures/citation-labels.json).
]]

-- Pandoc reads neither `shorthand` nor `label` nor `shortauthor`, and keeps no
-- year that is not a number ("1975--1976"). Those come from the text of the
-- .bib files: the text of each entry by its key.
local entries = {}

local function read_entries(meta)
  local files = meta.bibliography
  if files == nil then
    return
  end
  if pandoc.utils.type(files) ~= "List" then
    files = { files }
  end
  for _, file in ipairs(files) do
    local name = pandoc.utils.stringify(file)
    if name:lower():match("%.bib$") or name:lower():match("%.bibtex$") then
      local _, text = pandoc.mediabag.fetch(name)
      text = "\n" .. text
      local key, start
      for before, next_key, after in text:gmatch("()\n%s*@%a+%s*{%s*([^%s,{}]+)%s*(),") do
        if key then
          entries[key] = entries[key] or text:sub(start, before)
        end
        key, start = next_key, after
      end
      if key then
        entries[key] = entries[key] or text:sub(start)
      end
    end
  end
end

-- A field of a work as the .bib file has it, or nil.
local function source_field(key, field)
  local entry = entries[key]
  if entry == nil then
    return nil
  end
  local _, equals = entry:lower():find("[,\n]%s*" .. field .. "%s*=%s*")
  if equals == nil then
    return nil
  end
  local rest = entry:sub(equals + 1)
  local value = rest:match("^%b{}") or rest:match('^"[^"]*"')
  return value and value:sub(2, -2) or rest:match("^[^%s,}]+")
end

-- The same field as Pandoc reads it when it is another field (`title`, `author`).
local function read_field_as(key, field, as)
  local value = source_field(key, field)
  if value == nil then
    return nil
  end
  local entry = ("@book{key, %s = {%s}}"):format(as, value)
  return pandoc.utils.references(pandoc.Pandoc({}, {
    references = pandoc.read(entry, "biblatex").meta.references,
    nocite = { pandoc.Cite("", { pandoc.Citation("*", "NormalCitation") }) },
  }))[1][as]
end

-- Opening, closing and other punctuation and symbols. Dashes stay.
local PUNCTUATION = {}
for character in
  ([[!"#$%&'()*+,./:;<=>?@[\]^_`{|}~¡¢£¤¥¦§¨©«¬®¯°±´¶·¸»¿×÷‘’‚‛“”„‟†‡•…‹›′″]])
    :gmatch(utf8.charpattern)
do
  PUNCTUATION[character] = true
end

local function plain(text)
  text = text:gsub(utf8.charpattern, function(character)
    return PUNCTUATION[character] and "" or nil
  end)
  return (text:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
end

-- The first characters. An accent that is a character of its own counts to the
-- character before it.
local function first(text, count)
  local taken = {}
  for _, code in utf8.codes(text) do
    local combines = code >= 0x300 and code <= 0x36F
    if not combines then
      if count == 0 then
        break
      end
      count = count - 1
    end
    table.insert(taken, utf8.char(code))
  end
  return table.concat(taken)
end

-- The letters of one name. A particle that belongs to the name goes before it.
local function letters(name, count, useprefix)
  local family = name.family or name.literal or name.given or ""
  local particle = name["non-dropping-particle"]
  if particle == nil then
    return first(plain(family), count)
  end
  if useprefix then
    local initials = plain(particle):gsub("(%S)%S*%s*", "%1")
    return initials .. first(plain(family), count)
  end
  return first(plain(particle .. " " .. family), count)
end

local function last_two(text)
  local length = utf8.len(text)
  return length > 2 and text:sub(utf8.offset(text, -2)) or text
end

local function year_of(work)
  local issued = work.issued
  local start = issued and issued["date-parts"] and issued["date-parts"][1]
  -- The year 0 is the open start of a range: biblatex prints no year for it.
  local year = start and start[1] and tonumber(start[1]) ~= 0 and tostring(start[1])
  return source_field(work.id, "year") or year or ""
end

-- The names that stand for a work, and whether `+` stands for more of them.
local function names_of(work)
  local names = pandoc.List(
    read_field_as(work.id, "shortauthor", "author")
      or work.author
      or read_field_as(work.id, "shorteditor", "editor")
      or work.editor
      or {}
  )
  local more = #names > 0 and names[#names].literal == "others"
  if more then
    names:remove(#names)
  end
  if #names > 3 then
    return pandoc.List({ names[1] }), true
  end
  return names, more
end

local function base_label(work)
  local shorthand = read_field_as(work.id, "shorthand", "title")
  if shorthand then
    return plain(pandoc.utils.stringify(shorthand))
  end
  local year = last_two(plain(year_of(work)))
  local label = read_field_as(work.id, "label", "title")
  if label then
    return plain(pandoc.utils.stringify(label)) .. year
  end
  local names, more = names_of(work)
  local useprefix = (source_field(work.id, "options") or ""):match("useprefix%s*=%s*true") ~= nil
  local text = ""
  for _, name in ipairs(names) do
    text = text .. letters(name, #names == 1 and 3 or 1, useprefix)
  end
  return text .. (more and "+" or "") .. year
end

-- A text whose order in Pandoc is its order in biber, where a space goes before
-- punctuation, and punctuation before digits and letters. Pandoc compares word
-- by word and passes over punctuation, so both become the start of a word.
local function collated(text)
  text = text:gsub("%s+", " "):gsub(utf8.charpattern, function(character)
    return character == " " and " 0" or PUNCTUATION[character] and " 1" or nil
  end)
  -- A style puts an empty text last, and biber puts it first.
  return "0 " .. text
end

-- What biblatex sorts by: the names, the year, the title and the volume. A year
-- that is no number goes last.
local function sort_keys(work)
  local as_written = source_field(work.id, "author") or source_field(work.id, "editor") or ""
  local names = names_of(work):map(function(name)
    local particle = name["non-dropping-particle"] or ""
    local given = name.given or ""
    -- Pandoc reads "V.V." as "V. V.".
    local together = given:gsub("%. ", ".")
    if as_written:find(together, 1, true) then
      given = together
    end
    return ("%s %s %s"):format(particle, name.family or name.literal or "", given)
  end)
  local year = tonumber(year_of(work))
  local volume = pandoc.utils.stringify(work.volume or "")
  return {
    collated(table.concat(names, " ")),
    year and ("%08d"):format(year) or "last",
    collated(pandoc.utils.stringify(work.title or "")),
    collated(("0"):rep(8 - #volume) .. volume),
  }
end

-- Pandoc compares the texts by the Unicode collation in the sort of a style.
local ORDER = [[<?xml version="1.0" encoding="utf-8"?>
<style xmlns="http://purl.org/net/xbiblio/csl" version="1.0" class="in-text">
  <info><title>Order</title><id>order</id><updated>2027-01-01T00:00:00+00:00</updated></info>
  <citation><layout><text variable="title"/></layout></citation>
  <bibliography>
    <sort>
      <key variable="title"/><key variable="container-title"/>
      <key variable="collection-title"/><key variable="publisher"/>
    </sort>
    <layout><text variable="title"/></layout>
  </bibliography>
</style>]]

local function in_order(works)
  local by_id = {}
  for _, work in ipairs(works) do
    by_id[work.id] = work
  end
  local sorted = pandoc.utils.citeproc(pandoc.Pandoc({}, {
    references = works:map(function(work)
      local keys = sort_keys(work)
      return {
        id = work.id,
        type = "book",
        title = keys[1],
        ["container-title"] = keys[2],
        ["collection-title"] = keys[3],
        publisher = keys[4],
      }
    end),
    nocite = works:map(function(work)
      return pandoc.Cite("", { pandoc.Citation(work.id, "NormalCitation") })
    end),
    csl = "data:text/xml," .. ORDER:gsub("[^%w]", function(character)
      return ("%%%02X"):format(character:byte())
    end),
  }))
  return sorted.blocks[#sorted.blocks].content:map(function(entry)
    return by_id[entry.identifier:sub(#"ref-" + 1)]
  end)
end

-- 1 is a, 26 is z, 27 is aa.
local function suffix(number)
  local text = ""
  while number > 0 do
    text = string.char(97 + (number - 1) % 26) .. text
    number = (number - 1) // 26
  end
  return text
end

-- The metadata as the document has it, between the two runs.
local WRITTEN = "citation-labels-written"

function Pandoc(doc)
  local written = doc.meta[WRITTEN]
  if written then
    doc.meta.references = written.references
    doc.meta.bibliography = written.bibliography
    doc.meta[WRITTEN] = nil
    return doc
  end
  local works = pandoc.utils.references(doc)
  if #works == 0 then
    return nil
  end
  read_entries(doc.meta)
  local with_label = {}
  for _, work in ipairs(works) do
    work["citation-label"] = work["citation-label"] or base_label(work)
    local label = work["citation-label"]
    with_label[label] = with_label[label] or pandoc.List()
    with_label[label]:insert(work)
  end
  for label, same in pairs(with_label) do
    if #same > 1 then
      for number, work in ipairs(in_order(same)) do
        work["citation-label"] = label .. suffix(number)
      end
    end
  end
  doc.meta[WRITTEN] = { references = doc.meta.references, bibliography = doc.meta.bibliography }
  doc.meta.references = works
  doc.meta.bibliography = nil
  return doc
end
