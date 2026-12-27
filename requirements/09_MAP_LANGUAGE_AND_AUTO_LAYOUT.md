---
title: "LiteVUE Specification 09: Maps as Text, Auto-Layout and Looks"
abstract: "How a map is written as plain text by people and AIs, how LiteVUE lays it out, and how meaning tags become shapes and colours. Covers the three line types, reading rules, Mermaid input, the layout method and its limits, bringing changed text back into a person's map, the marks that show what changed, files changed outside, the command line, how an AI learns about LiteVUE, and why there is no MCP server. Read it before changing MapLanguage, LayoutEngine, Readability, LookTable or MapCommand."
date: 2026-12-26
keywords: [map language, auto-layout, look table, Mermaid, SKILL.md, command line, AI models, rule card]
status: "active"
---

# LiteVUE Specification 09: Maps as Text, Auto-Layout and Looks

## 1. Idea

Every unit is independent. Two separate relations are added on top:

1. **Linked or orphan.** A link has wording and reads as a sentence.
2. **Nested or free.** A unit is inside one box, or free on the canvas.

This is one set of nodes with a link graph and a nesting tree. `DocumentModel` stores them apart (`links`, `parentID`).

## 2. The language

The rules an AI receives are `MapLanguage.ruleCard`. `LiteVUE rules` prints them. `Resources/litevue-map/SKILL.md` contains the same text, and a test compares the two.

| Line | Meaning |
| :--- | :--- |
| `Name [tag]` | A unit. `> text` below it is its note. |
| `A, B in Box` | Nesting. One box per unit. |
| `A near B` (`above`, `below`, `left of`, `right of`) | Rough position, for notes and units without links |
| `A -> B : wording` | A link. `<->` both ways, `--` no direction |
| `# Title`, `## Part` | Title. A part only sorts the text and is not drawn |
| `// text` | A comment, whole line only, not kept |

### Reading rules
- The order of lines does not matter. Links and places are read after all units.
- A plain sentence between two declared names (`Member holds Library card`) is read as a link and reported. Small AI models write links this way.
- Other names are never guessed. An undeclared name becomes a new unit and is reported, with "did you mean…?" if it is close to a known one.
- `Catalog in Shop`, where only `Shop` is declared, adds `Catalog` inside `Shop` and reports it.
- Indentation is also read as nesting. The `in` form wins, and only the `in` form is written (owner decision V2-1).
- A `[note]` placed near a unit joins that unit's box unless it has its own.
- At most one kind and one status per unit. The last one wins, and this is reported.
- `"Quoted names"` protect names that look like syntax. `#short` gives a short name, needed when two units share a name.
- Mermaid flowcharts are read as well.

### Writing rules
- From 25 units on, the writer makes one part per top-level box. A link goes in the part of the unit on its left. Other units go under `## On the canvas`.
- Positions are not written. What a person may have given meaning to follows as `//` comments: colours chosen by hand, web links, presentation order.

### How much belongs in one map
**Right the first time.** Drawing serves the conversation; it must not become the work. So the rule card asks for one map, written once:
- A first map fits on one page and answers one question, also when the subject is large. Detail goes in notes. It grows only when the person asks for more about one box.
- There is no fixed number of units and nothing is measured or questioned afterwards. `draw` prints counts, and "Check these" only if something could not be understood. The skill tells the AI not to draw again to polish.
- Crossing lines are not reported to the AI. They are the layout's job.

`LayoutEngine.makeOverview` opens a new map of 25 units or more with its outer boxes closed. Boxes inside a full box (`Readability.load` above 15) are closed too, so opening it shows one look, not everything. `draw` then also gives `…-overview.png`.

## 3. Meaning and look

`Engine/LookTable.swift` holds one text table: `tag group shape colour`. It is the only place that links a meaning to a look. The rule card, Inspector, reader and drawing all read it. To add a tag, add one line.

Lines in `~/Library/Application Support/LiteVUE/Looks.txt` override the table without a rebuild. A line that cannot be read is reported when text is drawn. A look set by hand (`hasOwnLook`) is kept.

## 4. Auto-layout

`LayoutEngine.layoutMap` works from the inside out. Each box is arranged, then treated as one block in the group around it.

1. Split the group into connected parts. Unlinked units go into a grid.
2. Draw each part in layers that follow its links. Try several directions and widths, and keep the best screen shape with the fewest blocked links. Long links reserve a free lane. A long chain turns back in rows. Units that are nearly all linked to each other (4 to 40 units, at least 1.5 linked pairs per unit) have no order to follow; they are also tried around an oval of a screen shape, which wins when it reads better. On an oval no straight link runs through a third unit, and the middle is free for lines and words.
3. Place units with a rough position beside their anchor. Linked pairs keep room for the link's words. `near` between linked units is ignored, because links already bring them together.
4. Steps 1 to 3 are done four times, with more or less weight on free lanes, and `keepBest` takes the finished map that reads best: large text on a screen, few links behind units. A map that already fits a screen gains nothing by being smaller.
5. Give each link the way a reader can follow best, around units, words and box titles (`LinkRouter`, spec 04 §3). Curves shaped by hand are not changed.

**Guaranteed by tests on 60 random maps**: siblings never overlap, children stay inside their box, and the same map always gives the same drawing.

**Tangled maps** (2026-12-27): the closed hospital map of seven boxes was drawn as a strip of 2925 × 73 and is now 1369 × 743. With each of its boxes opened in turn, the shape was 2.9 to 35 times as wide as high and is now 1.2 to 2.2 times. The whole map shows up to twice as large. Lines behind units went from 15 to 12 in total, covered words from 36 to 44.

![Before](images/layout_strip_before.png)

![After](images/layout_ring_after.png)

**Not guaranteed**: that no link crosses a unit. Tree-like maps come out clean. Densely linked maps with many boxes do not (see the end).

## 5. Bringing changed text back (`Engine/MapUpdate.swift`)

A person and an AI work on the same map. The rule is: **nothing of the person's work is lost silently**.

- Units are matched by name or short name. Position, size, look and identity stay.
- Text may hold the whole map or only the changes. What it leaves out stays, and is listed. It is removed only when asked for (`remove`, or **Remove Them** in the app).
- `New name #Old name` renames. In a complete text, a unit with a new name but the same links and box is also recognised.
- A text is **complete** when it repeats at least half of the map's units and links (`isWhole`). Only a complete text can remove something. In a shorter one, other words between two linked units become a second link, because someone who sends only changes does not mention the first.
- A new note replaces the old one, and the old words are shown in the list of changes.
- A new unit gets free room near what it is linked to. Boxes grow, and neighbours to the right and below move aside in their order (`ContainmentEngine.makeRoom`).
- A tag from the text does not replace a colour or shape chosen by hand.
- Text that names nothing in the map is refused as being about another map.

**What changed is marked.** `Engine/MapChanges.swift` compares the map before and after by meaning (names, notes, tags, boxes, links), not by position or colour. It is the one source for the list an AI prints and for the marks a person sees:
- New and changed units get an orange frame with "New" or "Changed", links an orange line. A closed box says "2 inside".
- A bar at the bottom steps through them and says each in a sentence, with the old words of a changed note. **Done** removes these marks. They are never saved in the file.
- They appear after **Update Map from Text**, when another program changed the open file, and when a map is opened that `update` changed last. **AI ▸ Step Through Changes and Marks** brings them back.
- A dialog appears only if there is something to decide or check.

**A person marks things in the same way** (`mark` on a unit or link): `M`, right-click ▸ Mark, or the Inspector, where a few words can be added ("Is this still true?"). The words appear on the canvas. These marks:
- are saved with the map and stay until the person removes them; an update by an AI leaves them alone;
- are stops in the same bar, after the changes;
- are told to an AI as `// Marked by the person: “Stock”: Is this still true?`;
- are not in exported pictures or in presentations.

**Files changed outside LiteVUE**: `MainWindowView` remembers date and size of the open file. When LiteVUE comes to the front and the file has changed, it takes the new version over as one undoable step, or asks first if there are unsaved changes. Before saving over a changed file it asks, with Cancel as the default.

## 6. Use by AI tools

```
LiteVUE rules                              the rule card
LiteVUE draw map.txt map.png [map.lvue]    text or map to picture, and a map file; never overwrites a map
LiteVUE text map.lvue                      map to text
LiteVUE update map.lvue changes.txt [map.png] [remove]   changed text into the same map; keeps map.before.lvue
```

These run without a window and do not touch the autosave (`Engine/MapCommand.swift`). An unknown command word prints help and does not open the app.

### How an AI learns about LiteVUE

| The AI | How it learns | What the person does |
| :--- | :--- | :--- |
| A chat in a browser or phone | The copied map carries the rules as comment lines | **AI ▸ Copy Map as Text**, paste, bring the answer back with **Update Map from Text** |
| An AI app that can run programs (Claude Code, Codex, Gemini CLI …) | One guide file, `SKILL.md`: rules, commands, how to change a person's map, an example | **AI ▸ Export Guide for AI…**, save it anywhere, then attach it or ask the app to add it as a skill |

The guide is built into the app (`Resources/litevue-map/SKILL.md`). Exporting writes the real place of the program into it (`MapCommand.guide`). LiteVUE does not put it into the folders of other apps, because each app has its own place (owner's decision, 2026-12-26). The file itself tells an AI how to keep it as a skill.

**No MCP server** (decision of 2026-12-26). MCP would offer the same four actions to AI apps that have no terminal, at the price of a running service, a second interface to keep in step and one more thing to install. The guide file and copy and paste cover every AI in use today. Look at it again if LiteVUE becomes a live shared canvas (see the design document), or if an AI the owner uses can do neither.

## 7. What tests with seven AI models showed

GPT-6.3 Astra, GPT-6.2 Sol, Gemini 4 Neon, Gemini 4 Hydrogen, Sonnet, Opus and Haiku received only the rule card. One run each, so these are typical mistakes, not a ranking. Full record: `.ai/cold_archive/ai_model_tests_202612.md` (working log, not published).

- The text alone is reliable: 42 of 42 maps of the first test could be drawn.
- Working on a person's map loses nothing: 0 units or links lost in seven answers.
- Looking at the picture finds real problems, but does not reliably make a dense map tidier. That has to come from LiteVUE.
- A fixed number of units was obeyed even where more detail would have helped. "No fixed number" alone let one model draw 386 units. "One page, one question, and offer more" works better: the same model drew 110, three others 33 to 55, and all eight maps were understood without a single correction.

**Known limit**: in densely linked maps some lines still run behind units, and labels touch. This is the next topic: how a link starts, ends, bends and stays visible in every case (spec 04).
