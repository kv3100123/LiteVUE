---
title: "LiteVUE: Design Document and Index"
abstract: "What LiteVUE is for, the few principles every change is measured against, how people and AIs work on one map, what is decided, what comes next, and where each detailed specification is. Read this first; open a specification only for the area you change."
date: 2026-12-27
keywords: [design objective, principles, human and AI, roadmap, decisions, index]
status: "active"
---

# LiteVUE: Design Document

## 1. Objective

**LiteVUE is a place where a person can see a complex idea at a glance, and where people and AIs think on the same picture.**

A long text hides its structure. A map shows it: what exists, what belongs together, and how things relate. AIs explain in long texts, and people think in pictures. LiteVUE sits between the two.

It has to be good at three things, in this order:

1. **For a person alone**: a fast, calm, native Mac app to think in. It must be worth using without any AI.
2. **From AI to person**: an AI explains something complex as a map that is understood in seconds and explored box by box.
3. **From person to AI, and back**: the person draws or changes the map, the AI understands what was meant, and both go on with the same map.

## 2. Principles

When two solutions compete, the one that serves these better wins. The first principle weighs most.

1. **One look, one point.** Whatever is on the screen is understood in a few seconds. Detail waits in closed boxes and notes. Clarity decides, not a number of units.
2. **Units first, then relations.** Every unit stands alone. It may be linked, with words that read as a sentence, and it may be inside one box. Nothing else is needed.
3. **The person's work is never lost silently.** Positions, colours and words stay unless the person changes them. Every change by an AI is marked, and one undo takes it back.
4. **Meaning is written, looks follow.** Text says what things are; LiteVUE decides how they look. A look chosen by hand wins.
5. **As easy for an AI as Markdown.** An AI can write and read a map after reading one short page. The text is also readable without LiteVUE.
6. **Small and native.** No account, no server, no dependencies. A feature that is seldom used goes into a menu, not onto the screen.
7. **Right the first time.** Drawing serves the conversation. An AI writes a map once, small enough for one page, and adds to it only when asked.

## 3. How it fits together

```
        person                              AI
   draws, moves, colours            writes and reads text
          |                                 |
          v                                 v
      the canvas  <---- one map ---->  the map language
   (.lvue keeps everything)      (units, places, links, notes)
          ^                                 |
          |     changes marked, undoable    |
          +---------------------------------+
```

- The map file (`.lvue`) holds everything. The text holds the meaning. Text is brought back into the map; it never replaces it.
- LiteVUE does the layout, because AIs are good at meaning and poor at positions.
- An AI learns LiteVUE from one guide file that the person exports and puts where they like. A chat needs no file: the copied map explains itself.
- Both sides point at things in the same way: orange marks, set by the person (`M`) or by LiteVUE for what an AI changed.

## 4. Decided

| Question | Decision | Why |
| :--- | :--- | :--- |
| Colours in the text? | No, only meaning (`[decision]`, `[done]` …) | Principle 4 |
| Fixed limit on units? | No. A first map fits on one page, and grows on request | Principles 1 and 7 |
| MCP server? | Not now. Guide file and copy and paste do the same with less | Principle 6. Again when §5 "Shared canvas" starts |
| Smallest zoom? | Whichever comes first: the smallest text would become invisible, or the whole map would cover less than a quarter of the screen. LiteVUE says which | Nobody gets lost in empty space |
| Where does the AI guide go? | The person chooses. LiteVUE writes nothing into other apps' folders | Every AI app has its own place |

## 5. Direction

| | What | State |
| :--- | :--- | :--- |
| Now | One map, person and AI in turns: text in, text out, changes marked | Built, being tried by the owner. The person can mark, too |
| Now | **Links that are always visible and easy to follow**: where they start and end, how they bend, also between a box and what is inside it | Built, being tried by the owner: [rules, with pictures](SPECIAL_LINK_DESIGN.md) |
| Next | **Several maps at once**, as Mac window tabs | Possible; planned as Phase 34 in `.ai/ACTIVE_SESSION.md` |
| Later | **Shared canvas**: person and AI on one live map, the AI pointing and asking on the map itself | An aim, not a plan. Until then, do nothing that blocks it: all changes go through one place (`MapUpdate`), are compared by meaning (`MapChanges`), and carry stable identities |

## 6. How to work on it

- Start from the objective, not from the detail. If a change does not serve §1, leave it out.
- Look at real maps, as pictures, before and after. Numbers alone have been misleading more than once.
- Prefer removing a special case to adding a setting.
- Details belong in the specifications below. This page stays short.

---

# Index

| Specification | Open it for |
| :--- | :--- |
| [01 Architecture and math](01_SYSTEM_ARCHITECTURE_AND_MATH.md) | Layers, coordinates, curves, zoom limits, file format |
| [02 Canvas and selection](02_CANVAS_AND_SELECTION.md) | Tools, selecting, panning, zooming, shortcuts, hints |
| [03 Units and resizing](03_NODES_AND_8_HANDLE_SIZING.md) | Shapes, sizes, the eight handles, typing |
| [04 Links](04_LINKS_AND_CURVED_SPLINES.md) | Curves, labels, several links between two units, link inspector |
| [05 Boxes and nesting](05_CONTAINERS_AND_NESTING.md) | Putting in and taking out, closing, making room, grouping |
| [06 Style](06_STYLING_AND_AUTO_CONTRAST.md) | Palette, contrast |
| [07 Presenting and files](07_PRESENTATION_AND_IO.md) | Pathways, `.vue` import, PNG, PDF, outline, autosave |
| [08 Verification](08_VERIFICATION_MATRIX.md) | What the tests cover, invariants |
| [09 Maps as text, layout, looks, AI](09_MAP_LANGUAGE_AND_AUTO_LAYOUT.md) | The map language, auto-layout, bringing text back, marks, AI setup |

**Notes on single questions**: [saving extra copies](SPECIAL_ARCHIVE_COPIES_ON_SAVE_DESIGN.md) (owner has not decided) · [features taken from Tufts VUE](SPECIAL_VUE_FEATURE_PARITY.md) · [font levels in nested boxes](SPECIAL_NESTED_SCALE_AND_SIZE_LEVELS_DESIGN.md). Release and signing: [publication/](../publication/README.md).

**Always true**: opens Tufts VUE maps · 120 frames per second, no work while idle · no crash and no cycle in the box tree · a resize handle is never taken by a drag · all specifications are in this folder.
