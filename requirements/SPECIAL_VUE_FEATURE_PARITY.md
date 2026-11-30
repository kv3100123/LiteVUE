---
title: "Special: Tufts VUE Feature Parity Audit for LiteVUE"
abstract: "Audit of the original Tufts VUE feature set (VUE2/src/tufts/vue/Actions.java, ~120 actions, plus LWNode/LWComponent behaviour) against LiteVUE as of 2026-11-26, ranked by value to a light concept-mapping tool. Lists what LiteVUE already matches, what it should inherit (Tier 1: resource links on nodes with VUE import, align/distribute/row/column, copy/paste style, bring to front/send to back, find, collapse/expand all, select all nodes/links, Markdown outline export), what can come later (Tier 2) and what stays out to keep LiteVUE light (Tier 3). Read before adding any VUE-inspired feature; each Tier 1 row names the VUE source, the LiteVUE home and its shortcut."
date: 2026-11-26
keywords: [vue_parity, Actions.java, align_distribute, resources, find, copy_style, z_order, outline_export]
status: "active"
---

# Tufts VUE Feature Parity Audit

Source read: `VUE2/src/tufts/vue/Actions.java` (action list, shortcuts), `LWNode.java`, `LWComponent.java`,
`VueResources.properties`. LiteVUE read: `CanvasViewModel` public operations, menus in `main.swift`, `USER_GUIDE.md`.

## 1. Already matched (no work)
Nodes and 5 shapes, text nodes, curved links with arrows and labels, nesting (node-in-node), group/ungroup,
collapse, duplicate, cut/copy/paste, undo/redo, nudge (arrows, ⇧ for 10), select all, zoom in/out/fit/100%,
pathways with notes and presentation, VUE file import, PDF/PNG export, Inspector (VUE's Info/Format panels),
font smaller/bigger (now as 5 levels, `⌘[` `⌘]`).

## 2. Tier 1 — inherit now (high value, small, testable)

| # | Feature | VUE source | Why it matters | LiteVUE home | Shortcut |
|---|---|---|---|---|---|
| 1 | **Resource link on a node** (URL or file), open with a click; import VUE `<resource spec>` | `AddURLAction`, `AddFileAction`, `LWComponent.resource` | VUE's core research use: a map of sources. Imported VUE maps currently lose every link. | `NodeModel.resource`, link badge in `NodeView`, Inspector field, importer | double-click badge / context menu |
| 2 | **Align** left/right/top/bottom/centers, **distribute** H/V, **make row/column** | `ArrangeAction` (AlignTopEdges … MakeColumn) | Tidy maps without dragging pixel by pixel. | `Engine/ArrangeEngine.swift`, Arrange menu | ⌥⌘ + arrows, ⌥⌘H/V, ⌥⌘1/2 |
| 3 | **Copy style / paste style** | `CopyStyle`, `PasteStyle` | Restyle many nodes like one. | view model + Edit menu | ⌥⌘C / ⌥⌘V |
| 4 | **Bring to front / send to back** | `BringToFront`, `SendToBack` | Overlaps are otherwise stuck in creation order. | `nodeOrder` + Arrange menu | ⇧⌘] / ⇧⌘[ |
| 5 | **Find** in labels and notes, select matches, frame them | `SearchFilterAction`, `FocusToSearchField` | Large maps are unusable without it. | view model + toolbar field | ⌘F |
| 6 | **Collapse all / expand all** containers | `ToggleGlobalCollapse` | Overview of big maps. | view model + View menu | ⌘K |
| 7 | **Select all nodes / select all links** | `SelectAllNodes`, `SelectAllLinks` | Bulk restyling. | view model + Edit menu | — |
| 8 | **Export outline (Markdown)**: hierarchy, notes, links, resources | `NodeNotesOutline`, outline export | Readable by people and AI; first half of the LiteVUE Outline format. | `ExportEngine` + File menu | — |

## 3. Tier 2 — later (useful, larger)
Images inside nodes (`AddImageAction`, `ImageBigger/Smaller`); keywords/metadata (`KeywordAction`);
outline / hierarchy view panel (`HierarchyView`); view back/forward history; push out / pull in (`PushOut`, `PullIn`);
revert to saved; several maps in tabs (Phase 34); bold/italic per node.

## 4. Tier 3 — leave out (keeps LiteVUE light)
Slides and master slide, handout exports (speaker notes, 8 per page), Zotero, OSID repositories and data sources,
ontologies, data-set clustering (`MakeCluster`, `MakeDataLists`), dockable windows (`GatherWindows`),
quad vs cubic curve types (LiteVUE's one curvature handle covers both).

## 5. Implementation log
2026-11-26 — all 8 Tier 1 items implemented; Test Domain 52 (39 checks); 685 / 685 pass; app builds.

| # | Where | Notes / review findings |
|---|---|---|
| 1 | `NodeModel.resource`, `resourceURL`; importer `<resource spec>`; link badge + Open/Remove in `NodeView`; Inspector field with Open and Choose File | Only the node's own resource is imported (not an image child's), VUE-internal `resource:/` skipped. Inspector typing is one undo step (`coalesce: true`); other edits each get their own. Containers show no badge (header is full); use the context menu or Inspector. |
| 2 | `Engine/ArrangeEngine.swift`; Arrange menu (⌥⌘←→↑↓, ⌥⌘1 row, ⌥⌘2 column) | Moves whole subtrees; nested nodes are re-seated and their container refit. Row/column follow reading order. |
| 3 | `copyStyle` / `pasteStyle` (⌥⌘C / ⌥⌘V) | Text notes keep their note shape; containers keep theirs. |
| 4 | `ArrangeEngine.reorder` (⇧⌘] / ⇧⌘[) | Top level reorders `nodeOrder`; nested nodes reorder inside their container. |
| 5 | `find` + find bar (⌘F) | Case and accent insensitive; a match in a collapsed container selects the container; frames matches (max 150 %). |
| 6 | `setAllContainersCollapsed` (⌘K toggles) | Hidden nodes and links leave the selection. |
| 7 | `selectAllNodes` / `selectAllLinks` (Edit menu) | Only visible items. |
| 8 | `ExportEngine.markdownOutline` (File > Export Outline) | LiteVUE Outline format; repeated names written as `Parent/Name`. |

Fixes made during review: the key monitor swallowed ⌥⌘C / ⌥⌘V / ⌥⌘1 (it matched ⌘C / ⌘V / ⌘1 by key code), so every ⌥⌘ shortcut now passes to the menu bar; test output is unbuffered so a crash names the last test.
