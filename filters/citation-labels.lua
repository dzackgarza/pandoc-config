local path, system = pandoc.path, pandoc.system
local STYLES = path.join({ path.directory(path.directory(PANDOC_SCRIPT_FILE)), "styles" })

local function files_of(value)
  if value == nil then
    return pandoc.List()
  end
  local list = pandoc.utils.type(value) == "List" and value or { value }
  return pandoc.List(list):map(pandoc.utils.stringify)
end

local function located(name)
  for _, folder in ipairs({ ".", table.unpack(PANDOC_STATE.resource_path) }) do
    local file = path.is_absolute(name) and name
      or path.join({ system.get_working_directory(), folder, name })
    if path.exists(file, "file") then
      return file
    end
  end
end

local function prints_labels(meta)
  local style = files_of(meta.csl)[1]
  if style == nil then
    return false
  end
  local read, _, source = pcall(pandoc.mediabag.fetch, style)
  return not read or source:find("citation-label", 1, true) ~= nil
end

local function run(program, arguments)
  local status, output, messages = system.command(program, arguments)
  if status then
    error(program .. " stopped with status " .. status .. "\n" .. output .. messages, 0)
  end
  return output
end

local function printed_labels(works, libraries)
  local keys = works:map(function(work) return work.id end)
  keys:sort()
  local source = table.concat({
    [[\documentclass{article}]],
    "% " .. STYLES,
    [[\usepackage[T1]{fontenc}]],
    [[\usepackage{dzg-biblatex}]],
    table.concat(libraries:map(function(file) return ("\\addbibresource{%s}\n"):format(file) end)),
    [[\addbibresource{pandoc.bib}]],
    [[\DeclareCiteCommand{\printedlabel}{}{\usebibmacro{cite}}{}{}]],
    [[\pagestyle{empty}]],
    [[\begin{document}]],
    [[\pdfnoligatures\font]],
    table.concat(keys:map(function(key) return ("\\printedlabel{%s}\\clearpage"):format(key) end), "\n"),
    [[\end{document}]],
  }, "\n")
  local cache = os.getenv("XDG_CACHE_HOME") or path.join({ os.getenv("HOME"), ".cache" })
  local folder = path.join({ cache, "pandoc-citation-labels", pandoc.utils.sha1(source) })
  system.make_directory(folder, true)
  local document = path.join({ folder, "labels" })
  system.write_file(document .. ".tex", source)
  system.write_file(path.join({ folder, "pandoc.bib" }),
    pandoc.write(pandoc.Pandoc({}, { references = works }), "biblatex"))
  run("flock", {
    folder, "env", "TEXINPUTS=" .. STYLES .. ":" .. (os.getenv("TEXINPUTS") or ""),
    "latexmk", "-norc", "-cd", "-pdf", "-interaction=nonstopmode", document .. ".tex",
  })
  local labels = {}
  for page in run("pdftotext", { document .. ".pdf", "-" }):gmatch("([^\f]*)\f") do
    labels[table.remove(keys, 1)] = page:match("^%s*(.-)%s*$")
  end
  return labels
end

local WRITTEN = "citation-labels-written"

function Pandoc(doc)
  local written = doc.meta[WRITTEN]
  if written then
    doc.meta.references = written.references
    doc.meta.bibliography = written.bibliography
    doc.meta[WRITTEN] = nil
    return doc
  end
  local works = prints_labels(doc.meta) and pandoc.utils.references(doc) or {}
  if #works == 0 then
    return nil
  end
  local libraries = files_of(doc.meta.bibliography)
    :filter(function(name) return name:lower():match("%.bib$") or name:lower():match("%.bibtex$") end)
    :map(located)
  local made, labels = pcall(printed_labels, works, libraries)
  if not made then
    pandoc.log.warn("[citation-labels] LaTeX gives no labels, so they are not those of the PDF: " .. tostring(labels))
    return nil
  end
  for _, work in ipairs(works) do
    work["citation-label"] = work["citation-label"] or labels[work.id]
  end
  doc.meta[WRITTEN] = { references = doc.meta.references, bibliography = doc.meta.bibliography }
  doc.meta.references = works
  doc.meta.bibliography = nil
  return doc
end
