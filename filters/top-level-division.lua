-- Writes the --top-level-division that the numbering of a TeX template needs:
-- pandoc --to=plain -M numbering-template=uga-dissertation.tex \
--   --lua-filter=top-level-division.lua /dev/null
local directory = pandoc.path.directory(PANDOC_SCRIPT_FILE)
local language = dofile(pandoc.path.join({directory, "authoring.lua"}))

function Pandoc(doc)
  local template = pandoc.utils.stringify(doc.meta["numbering-template"])
  return pandoc.Pandoc {pandoc.Plain {language.numbering_scheme(template).topLevelDivision}}
end
