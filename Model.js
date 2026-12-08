.pragma library

// Pure helpers for the Better Prompt panel: no QML, no I/O, easy to test.

// Nerd Font glyphs, kept as escapes so editors and fonts can't mangle them.
var glyphs = {
  bar: "",      // magic wand
  paste: "",
  clear: "",
  english: "",  // language
  stop: "",
  copy: "",
  check: "",
  reuse: ""
}

var facets = [
  { id: "polish", name: "Polish", glyph: "", hint: "Balanced everyday upgrade" },
  { id: "agent", name: "Agent", glyph: "", hint: "Brief for a coding agent: goal, context, done-when" },
  { id: "blueprint", name: "Blueprint", glyph: "", hint: "Fully structured with XML tags" },
  { id: "distill", name: "Distill", glyph: "", hint: "Shortest prompt that still nails it" },
  { id: "amplify", name: "Amplify", glyph: "", hint: "Ambitious and rich, for creative work" },
  { id: "interrogate", name: "Interrogate", glyph: "", hint: "Questions to answer, plus a prompt with blanks" }
]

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

function facetIndex(id) {
  for (var i = 0; i < facets.length; i++) {
    if (facets[i].id === id) return i
  }
  return -1
}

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
