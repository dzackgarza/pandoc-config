-- Loaded as a library, this file is not PANDOC_SCRIPT_FILE; its own path
-- gives the checkout that the running filter belongs to.
local directory = pandoc.path.directory(debug.getinfo(1, "S").source:sub(2))
local file = assert(io.open(pandoc.path.join({directory, "authoring.json"}), "r"))
local language = pandoc.json.decode(assert(file:read("*a")))
file:close()
local prefixes = {}
language.classes = {}
language.labels = {}
for _, row in ipairs(language.theorems) do
  prefixes[row.prefix] = row.divClass
  language.labels[row.divClass] = row.displayName
  language.classes[row.divClass] = row.divClass
  language.classes[row.prefix] = row.divClass
end
for _, alias in ipairs(language.aliases) do
  prefixes[alias.prefix] = assert(prefixes[alias.family])
  language.classes[alias.prefix] = prefixes[alias.prefix]
end
for class, label in pairs(language.numberedOnly) do
  language.labels[class] = label
  language.classes[class] = class
end
-- Whether a div of this class is a numbered theorem. A proof has no number.
function language.numbers_theorem(class)
  return language.labels[class] ~= nil
end

-- How the TeX template of a document counts.
function language.numbering_scheme(template)
  local numbering = language.numbering
  return numbering.schemes[numbering.templates[template] or numbering.defaultScheme]
end

function language.is_theorem_key(key)
  return prefixes[key:match("^([^:]+):.")] ~= nil
end

local is_theorem_key = language.is_theorem_key

local function is_plain(citation)
  return #citation.prefix == 0 and #citation.suffix == 0
    and citation.mode ~= "SuppressAuthor"
end

-- The theorem class of a key such as thm:main, or nil for another key.
function language.class_of_key(key)
  return prefixes[key:match("^([^:]+):.") or ""]
end

-- Writes the cross references of a citation. `refer(keys, number_only)` gives
-- the inlines for keys that stand together; a key that `is_key` refuses stays
-- a citation of the bibliography. Without `group`, each key stands alone.
function language.resolve_references(el, refer, group, is_key)
  is_key = is_key or is_theorem_key
  local has_key = false
  local all_plain = true
  for _, citation in ipairs(el.citations) do
    if is_key(citation.id) then
      has_key = true
      all_plain = all_plain and is_plain(citation)
    else
      all_plain = false
    end
  end
  if not has_key then
    return nil
  end

  if group and all_plain then
    local keys = {}
    for _, citation in ipairs(el.citations) do
      table.insert(keys, citation.id)
    end
    return refer(keys, false)
  end

  local out = pandoc.Inlines{}
  local run = {}
  local bibliography_run = {}
  local previous = nil
  local function separator(kind)
    if previous == "reference" and kind == "reference" then
      out:insert(pandoc.Str(";"))
      out:insert(pandoc.Space())
    elseif previous ~= nil then
      out:insert(pandoc.Space())
    end
    previous = kind
  end
  local function flush_run()
    if #run > 0 then
      separator("reference")
      out:extend(refer(run, false))
      run = {}
    end
  end
  local function flush_bibliography_run()
    if #bibliography_run > 0 then
      separator("bibliography")
      out:insert(pandoc.Cite({}, bibliography_run))
      bibliography_run = {}
    end
  end
  for _, citation in ipairs(el.citations) do
    if not is_key(citation.id) then
      flush_run()
      table.insert(bibliography_run, citation)
    elseif group and is_plain(citation) then
      flush_bibliography_run()
      table.insert(run, citation.id)
    else
      flush_run()
      flush_bibliography_run()
      separator("reference")
      for _, inline in ipairs(citation.prefix) do
        out:insert(inline)
      end
      if #citation.prefix > 0 then
        out:insert(pandoc.Space())
      end
      out:extend(refer({citation.id}, citation.mode == "SuppressAuthor"))
      for _, inline in ipairs(citation.suffix) do
        out:insert(inline)
      end
    end
  end
  flush_run()
  flush_bibliography_run()
  return out
end

-- The references of a citation as one TeX command, such as \cref.
function language.references(el, format, command_name, group)
  return language.resolve_references(el, function(keys, number_only)
    local command = number_only and "\\ref" or command_name
    return pandoc.Inlines{pandoc.RawInline(format, command .. "{" .. table.concat(keys, ",") .. "}")}
  end, group)
end

function language.render_term(el, lookup, destination)
  local key
  for _, citation in ipairs(el.citations) do
    if citation.id:sub(1, #language.terms.prefix) == language.terms.prefix then key = citation.id; break end
  end
  if not key then return nil end
  local citation = el.citations[1]
  if #el.citations ~= 1 or citation.mode ~= "AuthorInText"
      or #citation.prefix ~= 0 or #citation.suffix ~= 0 then
    error("@" .. key .. ": use one bare semantic term citation")
  end
  local entry = assert(lookup(key), "@" .. key .. ": no declared term form")
  local blocks = pandoc.read(entry.display, "markdown").blocks
  if #blocks ~= 1 or (blocks[1].t ~= "Para" and blocks[1].t ~= "Plain") then
    error("@" .. key .. ": term display must be inline text or mathematics")
  end
  for _, inline in ipairs(blocks[1].content) do
    if inline.t ~= "Str" and inline.t ~= "Space" and (inline.t ~= "Math" or inline.mathtype ~= "InlineMath") then
      error("@" .. key .. ": term display must be unstyled text or inline mathematics")
    end
  end
  local href = destination(entry)
  return pandoc.Link({pandoc.Emph(blocks[1].content)}, href, "",
    pandoc.Attr("", {"defined-term"}, {["data-definition"] = entry.owner}))
end

return language
