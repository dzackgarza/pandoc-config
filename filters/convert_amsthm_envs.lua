-- Theorem divs and theorem references. A TeX writer gets the environments of
-- the macro tree and \cref; TeX counts. Each other writer gets the class
-- `proofenv` for its style sheet, and cross-references.lua counts.
local directory = pandoc.path.directory(PANDOC_SCRIPT_FILE)
local language = dofile(pandoc.path.join({directory, "authoring.lua"}))

local function is_latex_output()
  return FORMAT:match 'latex' or FORMAT:match 'pdf' or FORMAT:match 'beamer'
end

function Cite(el)
  if is_latex_output() then
    return language.references(el, 'latex', '\\cref', true)
  end
end

function Div(el)
  local env = el.classes[1]
  if not (env and (env == "proof" or language.numbers_theorem(env))) then
    return el
  end

  if FORMAT:match 'markdown' then
    return el
  end

  if is_latex_output() then
    local beginString = "\\begin{" .. env .. "}"
    if el.attributes["title"] ~= nil then
      beginString = beginString .. "[" .. el.attributes["title"] .. "]"
    end
    if el.attributes["ref"] ~= nil then
      beginString = beginString .. "\\label{" .. el.attributes["ref"] .. "}"
    elseif env ~= "proof" and el.identifier ~= "" and not el.identifier:match(":$") then
      beginString = beginString .. "\\label{" .. el.identifier .. "}"
    end

    local out = {pandoc.RawBlock('latex', beginString)}
    for _, block in ipairs(el.content) do
      table.insert(out, block)
    end
    table.insert(out, pandoc.RawBlock('latex', "\\end{" .. env .. "}"))
    return out
  else
    el.classes[#el.classes+1] = "proofenv"
    return el
  end
end

