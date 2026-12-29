local headings = {}

function Header(header)
  local level = header.level
  for depth in pairs(headings) do
    if depth >= level then headings[depth] = nil end
  end
  if header.identifier == "" then return end
  headings[level] = header.identifier
  local ids = {}
  for depth = 1, level do
    if headings[depth] then table.insert(ids, headings[depth]) end
  end
  local label = pandoc.Str("[" .. table.concat(ids, "/") .. "]")
  header.content:insert(pandoc.RawInline("latex", "\\textsuperscript{\\,\\,\\textcolor{gray}{\\tiny\\texttt{"))
  header.content:insert(label)
  header.content:insert(pandoc.RawInline("latex", "}}}"))
  return header
end
