.pragma library

// Pure helpers for the Better Prompt panel: no QML, no I/O, easy to test.

// Nerd Font glyphs, kept as escapes so editors and fonts can't mangle them.
var glyphs = {
  bar: "\uf0d0",      // magic wand
  paste: "\uf0ea",
  clear: "\uf00d",
  english: "\uf1ab",  // language
  stop: "\uf04d",
  copy: "\uf0c5",
  check: "\uf00c",
  reuse: "\uf01e",
  history: "\uf1da",
  trash: "\uf1f8"
}

// Built-in facets, used until the engine reports the full list (which adds
// the user's own from ~/.config/better-prompt/facets).
var facets = [
  { id: "polish", name: "Polish", glyph: "\uf005", hint: "Balanced everyday upgrade" },
  { id: "agent", name: "Agent", glyph: "\uf121", hint: "Brief for a coding agent: goal, context, done-when" },
  { id: "blueprint", name: "Blueprint", glyph: "\uf0e8", hint: "Fully structured with XML tags" },
  { id: "distill", name: "Distill", glyph: "\uf0b0", hint: "Shortest prompt that still nails it" },
  { id: "amplify", name: "Amplify", glyph: "\uf0e7", hint: "Ambitious and rich, for creative work" },
  { id: "interrogate", name: "Interrogate", glyph: "\uf128", hint: "Questions to answer, plus a prompt with blanks" }
]

var customGlyph = "\uf0eb" // lightbulb

function builtinFacet(id) {
  for (var i = 0; i < facets.length; i++) {
    if (facets[i].id === id) return facets[i]
  }
  return null
}

// Turns `better-prompt --facets --json` into the panel's facet list. Bad
// output falls back to the built-ins so the panel always has something.
function parseFacets(raw) {
  var list
  try { list = JSON.parse(String(raw || "")) } catch (e) { return facets }
  if (!Array.isArray(list) || list.length === 0) return facets

  var result = []
  for (var i = 0; i < list.length; i++) {
    var entry = list[i] || {}
    var id = String(entry.id || "")
    if (id === "") continue
    var builtin = builtinFacet(id)
    result.push({
      id: id,
      name: String(entry.name || (builtin ? builtin.name : id)),
      glyph: String(entry.glyph || (builtin ? builtin.glyph : customGlyph)),
      hint: String(entry.hint || (builtin ? builtin.hint : "Your own facet")),
      custom: entry.custom === true
    })
  }
  return result.length > 0 ? result : facets
}

function indexOfFacet(list, id) {
  for (var i = 0; i < list.length; i++) {
    if (list[i].id === id) return i
  }
  return -1
}

var workingPhrases = [
  "Reading between the lines",
  "Finding the real question",
  "Adding missing context",
  "Sharpening the ask",
  "Trimming the fluff",
  "Defining done",
  "Choosing the right words",
  "Polishing the edges"
]


var SCORE_LINE = /^::facet\s+(\d+)\s*(?:->|→)\s*(\d+)\s*(?:\|\s*(.*))?$/

// Splits the agent's answer into the prompt and its trailing score line:
//   ::facet 34 -> 92 | added audience and output format
// While streaming, a half-written score line ("::fa") is hidden too, so it
// never flashes into the prompt.
function parseCut(text) {
  var lines = String(text || "").split("\n")
  var score = null

  for (var i = lines.length - 1; i >= 0; i--) {
    var line = lines[i].trim()
    if (line === "") continue
    var match = line.match(SCORE_LINE)
    if (match) {
      score = { before: Number(match[1]), after: Number(match[2]), note: (match[3] || "").trim() }
      lines.splice(i, 1)
    } else if (line.indexOf("::") === 0 || "::facet".indexOf(line) === 0) {
      lines.splice(i, 1)
    }
    break
  }

  return { prompt: lines.join("\n").replace(/\s+$/, "").replace(/^\s+/, ""), score: score }
}

// Engine errors arrive prefixed ("better-prompt: ...", "jq: error ...").
function cleanError(text) {
  return String(text || "")
    .trim()
    .split("\n")
    .filter(function(line) { return line.trim() !== "" })
    .map(function(line) { return line.replace(/^better-prompt:\s*/, "").replace(/^jq: error \(at [^)]*\):\s*/, "") })
    .slice(-3)
    .join("\n")
}

// "just now", "5m ago", "3h ago", "2d ago", then a short date.
function timeAgo(seconds, nowMs) {
  var diff = Math.max(0, Math.floor((nowMs / 1000) - Number(seconds || 0)))
  if (diff < 60) return "just now"
  if (diff < 3600) return Math.floor(diff / 60) + "m ago"
  if (diff < 86400) return Math.floor(diff / 3600) + "h ago"
  if (diff < 7 * 86400) return Math.floor(diff / 86400) + "d ago"
  var date = new Date(Number(seconds) * 1000)
  var months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
  return months[date.getMonth()] + " " + date.getDate()
}

// The first non-blank line of a history entry's input, for the list.
function historyTitle(entry) {
  var lines = String((entry && entry.input) || "").split("\n")
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i].trim()
    if (line !== "") return line
  }
  return "(empty)"
}

// Rebuilds the agent's raw answer from a history entry so the panel can
// render it exactly like a fresh result, score meter included.
function historyOutput(entry) {
  var text = String((entry && entry.prompt) || "")
  var score = entry ? entry.score : null
  if (score && score.before !== undefined && score.after !== undefined)
    text += "\n\n::facet " + score.before + " -> " + score.after + (score.note ? " | " + score.note : "")
  return text
}

function parseHistory(raw) {
  try {
    var list = JSON.parse(String(raw || ""))
    return Array.isArray(list) ? list.filter(function(entry) { return entry && entry.prompt }) : []
  } catch (e) {
    return []
  }
}
