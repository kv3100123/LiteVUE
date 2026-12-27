---
title: "LiteVUE: Link lines that are always visible"
abstract: "How link lines are drawn so that a reader can follow every one: the nine cases, the rule the owner chose for each with a picture (loops, ends, bows, soft curves, dotted parts, word size, the glow of a selected unit), and the build plan. The rules are decided and all seven steps are built; the owner still has to judge them. Read it with spec 04 before changing link drawing or routing."
date: 2026-12-26
keywords: [links, curves, loops, label size, anchors, routing, collision, visibility, selection glow, build plan]
status: "active"
---

# Link lines that are always visible

**Goal**: a reader can follow every link from its start to its end, and read its words, without moving anything.

## 1. What is wrong today

A unit linked to its own box. "Till reports to Shop" has almost no line: the unit sits just below the box title, so there is no room. The words cover the title and hide the arrow.

![A unit linked to its own box](images/link_inside_its_box_today.png)

A dense map with one box open. Lines run behind units, share one end point, and words cover each other.

![A dense map](images/link_dense_today.png)

## 2. Every case, and its rule

| # | Case | Today | Rule |
| :--- | :--- | :--- | :--- |
| 1 | Two units, enough room | Good | Keep |
| 2 | Two units too close for the words | Units cover the words, words hide the line | **Chosen: bow out**, see 3.4 |
| 3 | **A unit and its own box** | No visible line | **Chosen: a loop outside the box**, see 3.1 |
| 4 | A box and something two or more levels inside it | A line across the title of the inner box | **Chosen: the same loop**, see 3.1 |
| 5 | A unit linked to itself | Not possible by hand or in the map text (ignored). One from an old VUE map is kept but not drawn | **Chosen: the same loop as to a box**, see 3.6 |
| 6 | Several links between two units | Good: side by side | Keep |
| 7 | Something stands in the way | Sometimes bends around, sometimes runs behind | **Chosen: a soft curve around it**, see 3.7; dotted where no way is free, see 3.8 |
| 8 | Many lines end at one unit | Arrows pile up in one spot | **Chosen: as now, but arrows keep a distance**, see 3.3 |
| 9 | A line enters a box from outside | Crosses the title at times | **Chosen: in through a side**, see 3.5 |

## 3. Rules the owner has chosen

### 3.1 A unit and a box it is inside: a loop outside (chosen 2026-12-26)

- The line leaves the unit, goes out through the nearest edge of the box, turns, and ends on that same edge from outside. A link from the box to the unit is the same loop with the arrow at the unit.
- Never through the title, so the top edge is not used.
- The words sit on the turn of the loop, outside the box, and leave both ends of the line visible.
- LiteVUE takes another edge, or another place on it, when the nearest one is taken by a unit, by words or by another line. The person can drag the loop to any other edge; it then stays there.
- The box never grows for it. Any number of levels works the same way; the loop then also crosses the edges of the boxes in between.
- Known limits: it needs some space beside the box. A unit with neighbours on every side has to get past them first, see 3.7 and 3.8.

![Loop outside the box](images/link_loop_outside_chosen.png)

Not chosen: a loop inside the box and a loop to the title. In both, a full box would have to grow.

### 3.2 Size of the words: follow the smaller unit (chosen 2026-12-26)

- Size = 0.8 × the smaller font of the two linked units, never above 11 (today's size) and never below 6.
- So 14 → 11, 12 → 9.5, 10 → 8, 8 → 6.5. The space around the words shrinks with them.
- The same size on the canvas, for clicks, and in exported pictures (export uses 10 today).

![Words that follow the smaller unit](images/link_word_size_chosen.png)

Not chosen: a size between the two units, and a lower limit of 8.

### 3.3 Many lines at one unit: as now, but arrows keep a distance (chosen 2026-12-26)

- Each line aims at the middle of the unit, as today. A single line does not change.
- Where ends would be closer than 13 (a little more than one arrow is wide), they slide apart along the outline, also round a corner. Their order stays the order in which they arrive.
- Ends have no fixed places, so they glide along the outline while a unit is dragged. No jumps from side to side.

![Arrows keep a distance](images/link_ends_chosen.png)

Not chosen: even places along one side (too few fit, and lines jump while dragging), and one shared arrow (no longer clear which line is which).

### 3.4 Two units too close for the words: bow out (chosen 2026-12-26)

- When the straight line is too short to show its words and its arrow, it bows out to a free side, and the words sit on the bow.
- It goes back to straight when the units are moved apart.
- LiteVUE never moves a person's units to make room.

![Bow out](images/link_too_close_chosen.png)

Not chosen: words beside a short straight line, and pushing the units apart.

### 3.5 A line from outside to a unit inside a box: in through a side (chosen 2026-12-26)

- The line enters through a side or the bottom of the box, not through the title.
- When the way round would be very long, the line may cross the title, as a last resort.

![In through a side](images/link_into_box_chosen.png)

Not chosen: a straight line that passes under the title.

### 3.6 A unit linked to itself: the same loop as to a box (chosen 2026-12-26)

- The loop of 3.1, on the side of the unit with the most free space.
- New: such a link can then also be drawn by hand and written in the map text. Today both are ignored.

![Linked to itself](images/link_to_itself_chosen.png)

Not chosen: a loop at a corner.

### 3.7 Crowded maps: soft curves with a better way (chosen 2026-12-26)

- Lines stay soft curves. LiteVUE tries more shapes than today (two bends instead of one) and keeps the one a reader can follow best: not behind a unit, not over a title, words free, few crossings, no needless detour.
- The words may slide along their line to a free spot.
- All lines look equal, also when a unit is selected. Nothing fades.

![The hospital map with better ways](images/link_crowded_map_chosen.png)

A trial on this map (45 lines, no unit moved):

| | Today | Trial |
| :--- | ---: | ---: |
| A line runs behind a unit | 18 | 1 |
| Words cover other words | 11 | 0 |
| A line crosses a box title | 10 | 4 |

Not chosen: right-angled lines (many close parallel lines, and curves shaped by hand do not fit in).

### 3.8 No free way: dotted where a unit hides the line (chosen 2026-12-26)

- The line stays behind the unit. Where it is hidden it shows through: a half-transparent solid line with dots on it.
- **It is one curve.** The hidden part is the same curve as the visible part, only shown through the unit, so it never shifts or bends at the edge.
- Thinner than the visible line (2): the half-transparent line about 1.6, the dots about 1.1.
- It passes beside the name of the unit, not through it, where there is room.

![One curve, dotted where hidden](images/link_behind_a_unit_chosen.png)

Not chosen: the line in front of the unit with a light edge.

### 3.9 After a move: lines settle when the person lets go (chosen 2026-12-26)

- While dragging, lines only follow. On release, lines that are now covered find a new way, and so do the lines of the moved unit if they need one. Other lines stay as they are.
- The move and its new ways are one undo step.
- Today a covered line stays covered until the next auto-layout.

![After letting go](images/link_after_a_move_chosen.png)

Not chosen: new ways all the time while dragging.

### 3.10 A selected unit: a clear glow (chosen 2026-12-26)

- A light gap, a blue ring and a glow around the unit. **The busier it is around the unit, the stronger they are**: a thin ring and a soft glow in calm surroundings, a strong ring and a wide glow in a crowd.
- Busy = the number of other visible units and lines within 70 of the unit. An open box does not count what it holds. The glow grows evenly up to 14 of them, then stays at full strength.
- Low cost: LiteVUE counts once when a unit is selected and once when a move ends, never while dragging, panning or zooming. In the trial one count took 0.001 ms on the hospital map and 0.02 ms on a map 30 times as large. The glow itself is one blur, as today.
- Zooming out never makes the glow smaller on screen; today it shrinks with the map.
- It lies under the lines, so arrow tips at the unit stay visible.

![Calm, in between, crowded](images/selected_unit_glow_chosen.png)

Not chosen: fading the other lines or units. It changes too much on every click.

## 4. Build plan (approved by the owner 2026-12-26, starts when Phase 40 is committed)

Each step can be used and judged on its own. Each ends with all tests passing, the app building, and a picture of the hospital map.

| Step | What the owner gets | Where |
| ---: | :--- | :--- |
| 1 (built 2026-12-26, for the owner to test) | Words that follow the smaller unit (3.2), a glow that follows how busy it is (3.10) | `GeometryMath`, `LinkView`, `ExportEngine`, `NodeView`, `CanvasView` |
| 2 (built 2026-12-26, for the owner to test) | Loops: a unit and its box (3.1), a unit and itself, also by hand and in the map text (3.6) | `GeometryMath`, `VisibleLinks`, `CanvasViewModel`, `MapLanguage`, `MapUpdate` |
| 3 (built 2026-12-26, for the owner to test) | Arrows that keep a distance (3.3) | `LinkSpacing`, `VisibleLinks` |
| 4 (built 2026-12-26, for the owner to test) | Better ways: bow out (3.4), in through a side (3.5), crowded maps (3.7), for auto-layout, opening a box and new links | `LinkRouter`, `LayoutEngine`, `DocumentModel` |
| 5 (built 2026-12-26, for the owner to test) | Lines settle on release (3.9) | `LinkRouter`, `CanvasViewModel` |
| 6 (built 2026-12-26, for the owner to test) | Dotted where hidden (3.8), on screen and in exported pictures | `HiddenLines`, `HiddenLineView`, `ExportEngine` |
| 7 (done 2026-12-26) | User guide and spec 04 updated, before-and-after pictures | documents |

- **Old maps** open as before: units and curves shaped by hand do not change. One exception: a bend given by hand to a link between a unit and its own box has no use on a loop. It is drawn as a loop, and the bend is kept in the file for when the unit leaves the box. Word size, loops and arrow distance apply at once; other lines get a better way at the next auto-layout, when a box opens, or when a move covers them.
- **Speed** is the main risk. The trial needs about 1 s for the whole hospital map. Goal: 0.3 s for the whole map, 0.05 s after a move, and under 8 ms per frame while dragging. If step 4 misses this, it tries fewer shapes.
- **Reached** (2026-12-26): 0.05 s for all lines of the hospital map; on a map with 1,200 lines 6 ms per drag step and 59 ms after a move.
- **Before the start**: the other work in the same files (Phase 40) is finished and committed.

### What it looks like

The hospital map with "Quality and safety" opened, before (committed version) and after. No unit was arranged by hand. Opening each of its seven boxes in turn, LiteVUE counts 31 lines behind a unit or through another box instead of 68, and 47 covered words instead of 158.

![Before](images/link_hospital_before.png)

![After](images/link_hospital_built.png)

Close units, something in the way, many arrows at one unit:

![Built cases](images/link_cases_built.png)

**Known limits**: a line into a box deep inside others may still cross a title or the text of a note box, when the way round would be very long (rule 3.5). A full auto-layout comes out about as clear as before, because the old one already bent lines there.

## 5. What must stay true

- One place computes a link for the screen, for clicks and for export (`LinkGeometry`).
- A curve shaped by hand is never changed.
- Dragging stays smooth: routing during a drag must take well under 8 ms.
- Judge by pictures of real maps, not by counts alone.
