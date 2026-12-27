---
name: litevue-map
description: Draw a concept map, plan, process or system diagram for a person with LiteVUE, from plain text. Use when a drawing would explain something better than paragraphs, or when asked to read or change a LiteVUE (.lvue) map.
---

# Draw a map with LiteVUE

LiteVUE works out the layout. You write what exists and how it relates.

This file is all you need. To keep it as a skill, save it as `litevue-map/SKILL.md` in the folder where your AI app looks for skills.

## Rules

Write the map as plain text. Three kinds of line:
1. Unit: one short name per line. Every unit stands alone.
   Optional tag at the end: [start] [end] [decision] [idea] [note] [todo] [doing] [done] [blocked]
   Optional note on the next line: > text
   [note] makes the unit a text note: its > lines are the text.
2. Place: A, B in Box        puts units inside another unit. A unit has at most one box.
   Rough position: A near B (or: above, below, left of, right of). Only for notes and units without links;
   linked units are drawn close by themselves.
3. Link: A -> B : wording    for example  Member -> Library card : holds a
   Never "Member holds a Library card": the arrow and the colon are what makes it a link. Read together, name, wording
   and name form a sentence. Use <-> for both ways, -- for no direction.
Use each name exactly as you declared it. Units without links or a box are fine.
A first map fits on one page and answers one question, also when the subject is large or the person asks for everything.
So decide first what the reader must understand, and draw only the units and links that show it. Detail goes in > notes.
Then say which box you could draw further; the person asks for what they want to see. Add to the map only when asked.
Units that belong together go in a box, under a name that says why. A reader sees the boxes closed first, then opens
one: each of these views should make one point, clear in a few seconds. A box may hold boxes.
Write the map once. LiteVUE does the layout, and the person can move things.
Large map: start each part with "## Part name". Put a link in the part of the unit on its left.
Parts only sort the text and are not drawn; a group the reader should see is a box.
Do not write coordinates, sizes or colours. "// text" is a comment and is not kept; names and wording should explain themselves.

## Draw

`APP` is the LiteVUE program: `/Applications/LiteVUE.app/Contents/MacOS/LiteVUE`. If it is not there, find it with
`mdfind "kMDItemCFBundleIdentifier == 'io.github.kv3100123.litevue'"`.

1. Write the text to a file, e.g. `map.txt`.
2. `APP draw map.txt map.png map.lvue` makes the picture and a map the person can open and edit. It never overwrites a map.
3. If it prints "Check these", correct those lines and draw once more. Otherwise you are done: do not draw again to polish.
4. Give the person `map.lvue` (and the picture, if they cannot open it), and say which box you could draw further.

A large map also gives `map-overview.png` with its boxes closed: that is what the person sees first. A Mermaid flowchart can be drawn the same way.

## Work on a map a person made

1. `APP text map.lvue` prints the map as text. Lines after `//` tell what the text cannot hold, such as colours chosen by hand. `// Marked by the person` names what they want you to look at first. A person's colours and grouping often mean something: ask when it matters and you are not sure.
2. Say back in a sentence or two what you understood. Links without wording are open questions: ask, do not invent.
3. Write only what is new or different, using the names exactly as printed. To rename a unit, write the new name, then `#` and the old name (or its short name): `Estimate #Quote`.
4. `APP update map.lvue changes.txt map.png` changes the map. Everything you do not mention stays, and the person's positions and colours are kept. The version before is saved as `map.before.lvue`.
5. Tell the person what it printed that you changed. LiteVUE marks it on the map, also when the map is open, so change only what they asked for.

To remove things, send the complete text and add the word `remove` at the end of the command. Do this only when the person agreed. A text that holds only changes never removes anything. A new `>` note replaces the old one, so keep the person's words in it.

## Example

```
# Online checkout

Customer [start]
Checkout
Cart
Card valid? [decision]
Receipt [end]
Why retry? [note]
> About 4% of cards fail the first time

Cart, Card valid?, Why retry? in Checkout
Why retry? near Card valid?

Customer -> Cart : adds items to
Cart -> Card valid? : asks
Card valid? -> Receipt : if yes, sends
Card valid? -> Cart : if no, returns to
```
