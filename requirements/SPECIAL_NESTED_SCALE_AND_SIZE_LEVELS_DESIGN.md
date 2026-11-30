---
title: "Special Design: Depth-Scaled Nesting, 5-Level Size Ladder & AI Plan Canvas"
abstract: "Current behaviour = Revision 5 (§0.1): fonts are independent; dropping into a container steps the dropped subtree's text down once (6 pt floor), drag-out restores it, editing a font never changes another node. History: Revision 3 is implemented (§0.1): box size stays free, five font levels follow nesting depth; §0.1 also compares with Tufts VUE (0.75 compounding child scale) and lists manual checks. Originally a design proposal for three linked requests. (1) Depth-scaled nesting: the size shown is computed, never stored: eff = clamp(choice, subtreeHeight+1, parent-1), so children shrink one rung per level and a small top level grows to make room; with 5 rungs and max depth 4 the clamp is proven always valid (§2.3). (2) Editing sizes and fonts inside a tree: stored values are intent, layout never writes them; fonts fine-tune only inside non-overlapping per-rung bands, so parent font > child font on every edge; property-test invariants listed (§2.6). (3) AI plan canvas via LiteVUE Outline, a 6-line indentation format (~half the characters of Mermaid for the same graph, measured) with tolerant parsing, a sidecar layout file and a git-diff feedback loop (§5). Open decisions D1-D8 in §6. Read before implementing Phase 33 or touching ContainmentEngine.dockNode, InspectorView size/font controls, or the .lvue AI protocol."
date: 2026-11-26
keywords: [nesting, depth_limit, size_ladder, font_bands, outline_dsl, ContainmentEngine, InspectorView, presets, ai_plan, lvue_protocol]
status: "active"
---

# Special Design: Depth-Scaled Nesting, 5-Level Size Ladder & AI Plan Canvas

Status: discussion only. Nothing here is implemented. Companion to
[SPECIAL_AI_INTERACTION_AND_LVUE_DESIGN.md](SPECIAL_AI_INTERACTION_AND_LVUE_DESIGN.md).

## 0. Baseline observed on disk (2026-11-26)

| Item | Current state | Source |
|---|---|---|
| Tests | 585 passed, 0 failed | `LiteVUE/compile_tests.sh` |
| Docking | `dockNode` never changes child size; no depth limit | `Engine/ContainmentEngine.swift:6` |
| Presets | 3 buttons: Compact 85×34, Standard 115×44, Wide 160×56 | `Views/InspectorView.swift:163` |
| Presets on a filled container | all three buttons call `autoFitSelectedNodes`, so they do the same thing | `Views/InspectorView.swift:165-195` |
| Font | free slider 10-28 pt, independent of size | `Views/InspectorView.swift:123` |
| Free W/H fields | any integer accepted | `Views/InspectorView.swift:137-160` |

## 0.1 Revision 3: implemented (2026-11-26)

Owner direction: **box size stays free; the levels govern the font.** §1's box column and §3/§4's
"Custom box…" are superseded by this section; the font rules of §2 and §2.6 are implemented as written.

### What was built
| Piece | Where |
|---|---|
| `FontLevel` (5 levels, bands, depth limit 4) | `Engine/ContainmentEngine.swift` (end of file) |
| `NodeModel.chosenFontSize` (the choice; `fontSize` is now the shown font) | `Models/DocumentModel.swift` |
| `shownFontLevels` / `applyFontHierarchy` / `settleGeometry` / `normalizeFonts` | `Engine/ContainmentEngine.swift` |
| Normalization on every document change (single funnel: `document.didSet`, `init`) | `ViewModels/CanvasViewModel.swift` |
| Depth check on hover, red target, refused drop returns to start, grouping limit | `CanvasViewModel.updateDropTarget`, `endNodeMove`, `groupSelectedIntoContainer` |
| Box scales with font on drag-in / drag-out (`scaleHierarchy`, `reseatHierarchy`) | `CanvasViewModel.scaleBoxesAfterNesting` |
| Inspector: 5 level buttons, fine-tune −/+ inside band, orange explanation; box presets hidden on filled containers | `Views/InspectorView.swift` |
| Context menu Font Level (5 items), `⌘]` / `⌘[` | `Views/NodeView.swift`, `main.swift`, `MainWindowView.swift` |
| Test Domain 51 (37 checks incl. 300 random trees) | `Tests/VerificationSuite.swift` |

### Comparison with Tufts VUE (source read: `VUE2/src/tufts/vue/LWNode.java`, `LWComponent.java`)
| Aspect | Tufts VUE | LiteVUE (this design) | Kept from which |
|---|---|---|---|
| Nested size rule | each child drawn at `ChildScale = 0.75` of its parent, compounding (`getMapScale`) | font one level below parent, box scaled by the font ratio on drop | VUE's idea of shrinking with depth |
| Stored values | untouched; scale is a render transform, reset to 1.0 on removal | `chosenFontSize` untouched; shown font derived; box restored on drag-out | VUE's "derive, never overwrite" |
| Floor / limit | none: depth 4 = 32 %, depth 5 = 24 % (a 10 pt top gives 3 pt text) | XS 10 pt floor, max depth 4, small tops grow to make room | LiteVUE (readability) |
| Font choices | 18-item list 8…90 pt (`VueResources.properties: fontSizes`) | 5 levels + fine-tune band | LiteVUE (owner request) |
| Box inside parent | managed column layout, not freely placed | free position and free resize; auto-layout optional | LiteVUE |
| Groups | `LWGroup` children are not scaled | grouping does not scale boxes; fonts still follow depth | VUE for boxes |

### Revision 4 (same day): 6 pt floor, header width, text notes
- Ladder now has 7 levels: you pick XS 10 … XL 20; nesting can also reach **8 and 6 pt** (`FontLevel.pickable = 3...7`, `minimumSize = 6`).
  Result: a default M top holds 4 levels (14, 12, 10, 8, 6) without being forced bigger; §2.3's proof still holds (7 ≥ 5 tiers).
- Container headers: `ContainmentEngine.headerMinimumWidth` measures the bold title and adds the icon, count badge and
  collapse button; `refitContainerBounds` and renaming keep the container at least that wide, so titles no longer wrap mid-word.
- Text notes, checked against VUE: in `LWNode.isLikelyTextNode` a text node is a translucent rectangle node **without children**,
  and nested text nodes get the same 0.75 child scale as any node. LiteVUE matches: notes follow the same level rule, a note
  with children becomes a container. Open point: VUE scales a child by its *own* font (14 × 0.75 = 10.5 pt), LiteVUE caps it
  below the *parent's* font, so a concept inside an 11 pt note shows at 8 pt.
  **Owner decision (2026-11-26): keep 8 pt.** The one rule (child below parent) applies to notes too; no special case.

### Revision 5 (same day): fonts are independent — owner direction
"I do not want the inner node font to change when I edit the upper level … make them independent."
Supersedes the live rule of §2.2–§2.6 (computed `clamp(choice, lo, hi)` on every change) and the "raise the top" rule.
- `fontSize` is stored and is what is drawn; `chosenFontSize` is the node's own size, remembered for drag-out.
- The nesting step happens **once, at the drop**: `ContainmentEngine.applyNestingFonts(rootID:)` runs at the end of
  `dockNode` and `undockNode`, on the moved subtree only: each node gets `nestedFontSize(chosen, parentFont)` = its own
  size if already a level below its new parent, else the level just below (6 pt floor). Out at the top level: own size back.
- Editing a font (`updateNodeFontSize`, `setFontLevel`, `stepFontLevel`) changes that node only (`setOwnFonts`), then
  re-seats its children if its header grew. No container is ever enlarged by its contents.
- Removed: `document.didSet` normalization, `shownFontLevels`, `applyFontHierarchy`, `normalizeFonts`.
- Tests: Domain 51 rewritten; property test over 300 random maps with random docks, undocks and edits checks that a
  dropped subtree sits below its container, undock restores the own size, and an edit never changes another node.

### Behaviour to check by hand
1. Drag an M concept into an M container: text 14→12, box shrinks ~14 %; drag out: both return.
2. Nest 4 levels in a default M box: 14, 12, 10, 8, 6 pt. Change the top box's level: nothing inside changes. Change an inner node: only it changes.
4. Drag onto a depth-4 node: red outline, hint "Nesting limit reached", node returns on release.
5. Text note with a concept inside: note stays 11 pt, the concept shows at 8 pt (decided: keep).
6. Open an older `.lvue` with nested nodes: nested text now looks smaller, but the map is not marked as edited.

### Revision 6 (2026-11-30): repositioning, and style changed inside a box
Owner report: "the text size rule is not there any more?" and "when the user adjusts style inside the container, what should we do?"
- **Why the rule looked gone.** The rule was intact (Domain 51 passes). A drag bug (Phase 38, B2) re-parented a node
  dragged *within* its box to the grandparent, so the one-time nesting step ran again against the bigger grandparent
  font and the box was rescaled. Fixed: a drag that stays inside the node's box is a reposition, never a re-dock, so fonts
  and box size do not change (Domain 55).
- **Rule for style changed inside a box (recommended, and what the code does):** an edit made inside a box *is* the node's
  own size (`setOwnFonts` writes `fontSize` and `chosenFontSize`). It stays as set inside, changes no other node, and is
  kept when the node is dragged out. A node that was never edited inside gets its pre-drop size back on drag-out.
  Dragging into another box steps it down once from that size again. Locked by Domain 55.
- **Open for the owner (not built):** a soft Inspector hint when an inner node is set as large as or larger than its box's
  title ("Larger than its box's title, 14 pt"), keeping fonts independent but making a broken hierarchy visible.

## 1. One ladder for both problems

Nesting-shrink and size presets are the same idea: a small set of discrete sizes.
Docking a node moves it **down** the ladder; choosing a preset moves it to a rung.

| Level | Name | W × H (pt) | Font (pt) | Ratio to previous |
|---|---|---|---|---|
| 5 | XL | 200 × 72 | 20 | — |
| 4 | L | 160 × 56 | 17 | 0.80 / 0.85 |
| 3 | M (default) | 115 × 44 | 14 | 0.72 / 0.82 |
| 2 | S | 90 × 36 | 12 | 0.78 / 0.86 |
| 1 | XS | 70 × 28 | 10 | 0.78 / 0.83 |

Why these numbers:
- M = 115×44 / 14 pt is today's default, so existing maps keep their look.
- L = 160×56 is today's Wide preset; it stays a rung.
- XS floor: 10 pt is the current slider minimum and the smallest size that reads at 100% zoom; 28 pt height keeps the 6 pt inner padding plus one 10 pt line (≈ 13.5 pt line height) with room, and stays above `minNodeHeight = 22`.
- Font steps are gentler than box steps on purpose: boxes should get visibly smaller with depth, text should stay readable.
- Text notes keep their own width rule (fixed column, height from wrapped text); only font and the default column width follow the ladder (notes: 220 / 190 / 160 / 140 / 120 pt wide).

## 2. Depth-scaled nesting (revised: the small-top-level case)

### 2.1 The problem with "shrink only, floor at XS"
The first draft only shrank children (`child = min(child, parent − 1)`, floor XS).
If the top container is already XS or S and you nest 4 levels, every level below hits the floor
and the whole tree renders at XS: the hierarchy becomes invisible. Shrinking alone cannot work;
the tree also has to be able to push the upper levels **up**.

### 2.2 The rule: a size is computed, not stored
Store only the user's choice `pref(n)` (1…5). The shown size `eff(n)` is computed from the tree every time:

```
h(n)     = height of n's subtree       (leaf = 0, a container of leaves = 1, ...)
lo(n)    = h(n) + 1                    // room for every level below n
hi(n)    = eff(parent) − 1             // strictly smaller than the parent; root: 5 (XL)
eff(n)   = clamp(pref(n), lo(n), hi(n))
```
Top-down shrink comes from `hi`; bottom-up growth comes from `lo`.

### 2.3 Why it never fails
Claim: `lo(n) ≤ hi(n)` for every node, as long as depth ≤ 4.
- Root: `lo = h(root) + 1 ≤ 4 + 1 = 5 = hi`.
- Child c of p: `hi(c) = eff(p) − 1 ≥ lo(p) − 1 = h(p) ≥ h(c) + 1 = lo(c)`.

So the clamp is always well-defined. This is exactly why the depth limit (4 below the top) and the
number of rungs (5) must match: 5 rungs can hold at most 5 strictly decreasing tiers.

### 2.4 What the user sees
| Situation | Result |
|---|---|
| M concept dropped into an L container | stays M (already below L) |
| L concept dropped into an M container | shown as S, remembers L |
| Top container set to XS, 4 levels nested inside | top shown XL, then L, M, S, XS: hierarchy always visible |
| Those inner levels removed again | top shrinks back to its chosen XS by itself |
| Drop that would make depth 5 | refused (see 2.5) |

Undo/undock needs no special handling: `pref` never changes on dock, so dragging a node out
automatically shows its own size again.
The Inspector shows both values when they differ: `XS — shown as XL to fit 4 levels inside`.
A container's box already auto-fits its children, so "growing" a container mostly means a larger header
font and minimum box; children are not moved.

### 2.5 Depth limit
Maximum depth: 4 below the top (5 tiers total).
A drop is refused when `depth(target) + 1 + h(dragged) > 4`.
While hovering such a target the highlight turns red and the status bar says "Max nesting depth (4) reached".
On release the node returns to where it started.

### 2.6 Changing size or font inside a nested tree
Principle: **stored values are the user's intent; layout never writes them.** Everything shown is
recomputed from intent by one pure function, so no sequence of edits can leave the tree inconsistent.

| Edit | What happens | Why it stays consistent |
|---|---|---|
| Top level set bigger (M → XL) | `hi` of children rises; children whose own choice was cut off grow back toward it | children's stored choice never changed |
| Top level set smaller (XL → XS) with 4 levels inside | top stays shown at XL; Inspector says "XS — shown as XL to fit 4 levels" | `lo` from depth wins |
| Inner node set bigger than its parent allows | stored as chosen, shown at `parent − 1`; rungs above that are greyed with "limited by parent" | a child never pushes its parents up (see D7) |
| Inner node set smaller | allowed down to `lo`; its own children shrink with it | same clamp |
| Fine font tweak on any node | allowed only inside that rung's font band (table below) | bands don't overlap, so a parent's font is always larger than its child's |

Font bands (fine-tuning stays inside the rung):

| Rung | XS | S | M | L | XL |
|---|---|---|---|---|---|
| Default font | 10 | 12 | 14 | 17 | 20 |
| Allowed band | 10–11 | 12–13 | 14–16 | 17–19 | 20–24 |

A stored font outside the shown rung's band (e.g. after a dock moves it down) is **shown** clamped
into the band, but not rewritten; drag it back out and the original font returns.

Invariants (checked by a property test over a few thousand random trees and random edit sequences):
1. `eff(child) < eff(parent)` and `font(child) < font(parent)` on every edge.
2. Every shown rung is within 1…5 and every font within its band.
3. Layout, dock, undock and export never modify `sizeLevel` or the stored font.
4. Canvas, hit-testing and PDF/PNG export call the same function (the pattern `LinkGeometry` already uses).

### 2.7 Why fixed steps, not a percentage
Scaling by ×0.85 per level gives sizes like 83.1×31.8 and fonts like 11.9 pt that never match a preset,
and repeated dock/undock drifts through rounding. Fixed steps are exact and reversible, and they make 2.3 provable.

## 3. Model change (minimal)

```swift
public var sizeLevel: Int?   // pref(n): 1...5, nil = custom (hand-resized or legacy file)
```
- One stored field. `eff(n)` is computed on every layout pass (`ContainmentEngine.effectiveLevel`), never saved.
- Decoded with `decodeIfPresent`; old `.lvue` and VUE imports load as `nil` (custom), no visual change.
- Dragging a resize handle sets `sizeLevel = nil`. A custom node keeps its own box; for its children it counts as the rung closest to its font size. Only below a custom node can `lo > hi` happen (2.3 assumes every ancestor is on the ladder); then `lo` wins, so nothing under it drops below XS. Depth limits still apply.
- Containers: the level sets header font and the minimum box; the actual box still auto-fits children (current protection kept).

## 4. Inspector UI

Replace the 3 preset buttons, the W/H fields and the free 10–28 font slider with:
```
Size   [ XS | S | M | L | XL ]      chosen rung outlined, shown rung filled, out-of-range rungs greyed
       XS — shown as XL to fit 4 levels inside      (only when chosen ≠ shown)
Font   [ − ] 14 pt [ + ]            moves only inside the rung's band
       ▸ Custom box…                (W, H — power users; marks the node custom)
```
Keyboard: step the selection up/down one rung (proposed `⌘]` / `⌘[`, see D4).
Multi-selection: the segment shows the shared rung or a mixed state.

## 5. AI plan canvas

Mapping that makes a LiteVUE map a readable plan for both a person and an agent:

| Plan concept | LiteVUE element |
|---|---|
| Mission | root container (depth 0) |
| Phase / subtask / step | nested containers and concepts (depth 1-4; the depth limit matches a sane plan hierarchy) |
| Dependency | link (arrow = "must finish before") |
| Execution order | pathway (`PathwayEngine`) — walk the plan step by step |
| Status | fill color: grey pending, blue in progress, green done, red blocked |
| Rationale / Definition of Done | node notes |

### 5.1 LiteVUE Outline: a text format an AI learns from 6 lines
Goal: an agent should be able to write a map after reading a rule card of ~80 tokens, with no ids,
no braces, no section headers and no coordinates. Indentation already means "inside" to every model,
because that is how Markdown lists and plans are written.

The entire rule card (this is all the agent is given):
```
LiteVUE Outline:
- Each line is a box. Indent 2 spaces to put it inside the line above.
- A -> B is a link (A <-> B both ways, A -- B no arrow). Add ": text" for a label.
- End a line with [todo] [doing] [done] or [blocked] to set its status color.
- A line starting with > is a note on the box above it.
- Refer to boxes by their text; if two share a name, write Parent/Name.
- Line order is the walkthrough order. No sizes, colors or positions: LiteVUE does layout.
```

Example plan:
```
Ship v2
  Design
    Spec UI [done]
    Spec API [doing]
    > Done when the schema is reviewed
  Build
    Code UI
    Code API
Spec UI -> Code UI
Spec API -> Code API : needs schema
```

Same graph, measured on disk (`wc`):

| Encoding | Characters | Words | Things the model must know |
|---|---|---|---|
| Mermaid `flowchart` + `subgraph` | 282 | 33 | header, ids, `[ ]` shapes, `subgraph`/`end`, `classDef`, `:::` |
| Companion doc v2 (`container [id: Label] { }`) | 248 | 45 | 4 section headers, ids, braces, modifiers |
| **LiteVUE Outline** | **145** | **27** | indent, `->`, `[status]` |

Tolerant parsing, so an agent's ordinary output works without retries:
- `-`, `*`, `1.` bullets are stripped, so a normal Markdown plan already parses.
- Tabs count as 2 spaces; odd indents snap to the nearest level.
- A link to an unknown name creates a top-level box instead of failing.
- Unknown `[tags]` stay as label text; nesting deeper than 4 is flattened to depth 4 with a warning.
- Sizes come from §2 automatically (depth sets size), so the agent never thinks about them.

Where layout lives: a sidecar `name.lvue.layout.json` (positions, curves, custom sizes), keyed by the
`Parent/Name` path. The agent reads and writes only the outline and never spends context on
coordinates. (The companion doc kept layout in a comment at the bottom of the same file; a sidecar
is cheaper for the agent because it is never in the file the agent reads. See D8.)

Relation to the companion doc: Outline replaces its v2 text grammar as the AI-facing layer;
its import confirmation sheet and layout synthesis pipeline still apply.
Its "> 99% generation success" figure is unmeasured; validate it with a real test set before quoting it.

### 5.2 The loop
1. Agent writes `plan.lvue` (Outline).
2. LiteVUE watches the file and redraws on every change; new boxes get auto-layout, existing boxes keep their positions from the sidecar.
3. The person edits visually: drag to reorder or re-nest, relink, change status, add notes.
4. On save LiteVUE rewrites the outline in a stable order (unchanged lines stay byte-identical), so `git diff plan.lvue` is exactly the person's feedback, and the agent reads only that diff.

Smallest useful first step: Outline parser + writer, file-watch reload, sidecar layout.

## 6. Decision points for the owner

- **D1 Ladder values**: accept the rungs in §1 and font bands in §2.6?
- **D2 Size rule**: computed `clamp(choice, room needed below, parent − 1)` from §2.2 (recommended; it handles a small top level by growing it), or the simpler "shrink only, floor XS"?
- **D3 Depth limit**: 4 below the top (recommended; required by §2.3 with 5 rungs), or 3 with 4 rungs?
- **D4 Keyboard**: `⌘]` / `⌘[` for rung up/down?
- **D5 Custom box**: keep a hidden "Custom box…" W/H area (recommended), or remove free sizes entirely?
- **D6 AI plan first step**: Outline parser/writer + live reload (recommended) before the import sheet?
- **D7 Child pushes parent**: when you enlarge an inner node past its limit, keep it capped (recommended) or grow its ancestors to make room?
- **D8 Layout storage**: sidecar `.layout.json` (recommended) or a comment block inside the `.lvue` file?
