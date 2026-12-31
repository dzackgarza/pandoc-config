local directory = pandoc.path.directory(PANDOC_SCRIPT_FILE)
local file = assert(io.open(pandoc.path.join({directory, "citation-forms.json"}), "r"))
local forms = pandoc.json.decode(assert(file:read("*a")))
file:close()

local function resolve(key)
  for _, form in ipairs(forms) do
    local id = key:match(form.pattern)
    if id then return form, id end
  end
end

local function cite(element)
  local result = pandoc.Inlines({element})
  for _, citation in ipairs(element.citations) do
    local form, id = resolve(citation.id)
    if form then
      citation.id = form.key
      result:insert(pandoc.Space())
      result:insert(pandoc.Str("["))
      result:insert(pandoc.Link(form.label .. id, form.url .. id))
      result:insert(pandoc.Str("]"))
    end
  end
  if #result > 1 then
    result[1] = element
    return result
  end
end

return {{Cite = cite}}
