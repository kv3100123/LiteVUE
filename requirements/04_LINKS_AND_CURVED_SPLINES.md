# LiteVUE Specification 04: Curved Links & Relationship Engine

---

### 1. Feature Purpose
Provides fluid, aesthetically superior curved Bézier connections, perimeter snapping, relationship text annotations, directional arrowheads, and robust Euclidean hit-testing.

---

### 2. Cubic Bézier Spline Engine
* **Mathematical Definition**:
  $$\mathbf{B}(t) = (1-t)^3 \mathbf{P}_0 + 3(1-t)^2 t \mathbf{P}_1 + 3(1-t) t^2 \mathbf{P}_2 + t^3 \mathbf{P}_3, \quad t \in [0, 1]$$
* **Anchor Perimeter Snapping**:
  * Evaluates intersection ray between node center and target center. Curved links aim at their own control point instead, so links in a bundle fan out along the perimeter rather than sharing one end point.
  * Dynamically computes exact boundary exit $\mathbf{P}_0$ and entry $\mathbf{P}_3$ on the drawn outline, including rounded-rect corner arcs and capsule end arcs, and using the collapsed outline of collapsed containers.
  * `LinkGeometry` is the single source of link geometry: `LinkView`, `hitTestLink` and `ExportEngine` must all resolve links through it.
  * Splines never penetrate node interiors or obscure labels.

---

### 3. Multi-Link Bundle Separation & Curvature Control
* **Canonical Edge Bundle Lane Routing**:
  * Between any pair of nodes with multiple links back and forth, links are ordered by canonical node UUIDs.
  * Links automatically receive alternating symmetrical lane offsets ($\pm 36.0\,\text{pt}$) multiplied by reverse-normal direction parity.
  * Guarantees that links forged back and forth multiple times never overlap or occupy the same spatial lane.
  * Only auto-routed links take lanes. A curve shaped by hand (`isCurvatureManual`) is left exactly as drawn when sibling links are added or deleted; straightening it returns it to automatic routing.
* **Translucent Apex Curvature Handle**:
  * Selecting a link reveals a circular control handle at curve midpoint ($t = 0.5$).
  * Rendered at **50% opacity** (`white.opacity(0.50)` with `blue.opacity(0.55)` border) when idle to prevent obscuring underlying text or nodes.
  * Smoothly transitions to 85% opacity during mouse hover or active drag.
  * Dragging handle bows curve perpendicularly around obstacles.
  * Double-clicking apex handle snaps curve back to straight chord ($\text{offset} = 0$).
  * When the label covers the midpoint (any straight link), the handle steps aside along the curve normal so both stay clickable.

* **Loops** (rules 3.1 and 3.6 in [SPECIAL_LINK_DESIGN.md](SPECIAL_LINK_DESIGN.md)):
  * A link between a unit and an open box around it, at any depth, or from a unit to itself is one cubic curve: out through an edge and back to it, its turn 24 outside. The words sit on the turn. Never through the title of an open box.
  * Which of two units is the box: the larger one, when the middle of the other lies in its body.
  * `LayoutEngine.layingLoops` chooses edge and place while the visible links are computed: near first, then clear of units, words and other lines. That choice is not saved, so loops settle after every change and stay put during a drag.
  * `LinkModel.loop` holds a loop laid by hand (edge, distance outside, place along the edge), which LiteVUE never moves.
  * `curvatureOffset` has no effect while a link is a loop. It is kept, and is used again when the unit leaves the box.

* **Handles above the units**: `LinkView` draws a selected link in two parts, its line under the units and its words and handles above them. `hitTarget(at:)` therefore gives the words of a selected link precedence over a unit.
* **Arrows keep a distance** (rule 3.3, `Engine/LinkSpacing.swift`): ends closer than 13 at one unit slide apart along the drawn outline, by the smallest total move that keeps their order. Loops and hand-shaped curves stay; the others give way. Computed with the visible links, never saved; during a drag only for the units concerned.
* **Ways** (rules 3.4, 3.5, 3.7, `Engine/LinkRouter.swift`):
  * `LinkModel.way` is a curve with two bends, relative to the line between the middles of its units: bends `curvatureOffset ± skew`, at the parts `from` and `to` of that line. Dragging the handle changes only `curvatureOffset`, so the curve keeps its form. Saved in the file; missing in older ones.
  * A way is judged by what a reader notices: behind a unit, over a title, covered words, hidden ends, crossings, lines side by side, detour. Ways are tried from the shortest on; the search ends when no longer one can win.
  * `route`: all given links anew (automatic layout, new links of an updated map). `settle(ids)`: only those in trouble (new link, new words, an opened box). `settle(since:)`: after a move (rule 3.9), lines of the moved units and lines now covered; what moved together stays as it is. Called in `commitInteraction`, so it belongs to the undo step of the move, and after moves by keyboard and Arrange commands.
  * Closing a box changes no line.
* **Hidden parts** (rule 3.8, `Engine/HiddenLines.swift`): the parts of a curve under plain units and closed boxes are drawn again above them, as exactly the same curve: 0.8 of the line's width at 30 %, with dashes of 0.55 of the width; light on dark units. Canvas, presentation and export.
* **Speed** (measured 2026-12-26): hospital map 0.05 s for all lines, 0.1 to 0.3 s for a full auto-layout; 1,200 lines on 400 units: 6 ms per drag step, 59 ms to settle after a move.

---

### 4. Tufts VUE Canvas-Drop Connection (`comboMode`)
* **Trigger**: Drag link out from source node and release on empty canvas.
* **Behavior**:
  1. Automatically creates a new concept node at drop position.
  2. Forges link connecting source node to the new node.
  3. New node immediately enters in-place label editing.
* **Benefit**: Rapid concept brainstorming without manual tool switching.

---

### 5. Relationship Annotations & 360° Golden Ratio Positioning
* **360° Coordinate-Invariant Golden Ratio Label Parameter Math**:
  * Dynamic parameter:
    $$t_{\text{label}} = 0.500 + 0.118 \cdot \tanh\left(\frac{C}{50.0}\right) \in [0.382, 0.618]$$
  * **Straight Line ($C = 0$)**: $t = 0.500$ (exact midpoint of chord).
  * **Bending Left ($C > 0$)**: $t \to 0.618$ (Golden Section $\psi = \frac{1}{\Phi}$), placing the apex handle dot to the left of the label box.
  * **Bending Right ($C < 0$)**: $t \to 0.382$ (Conjugate Golden Section $1 - \psi = \psi^2$), placing the apex handle dot to the right of the label box.
  * **Golden Ratio Limit**: As $|C| \to \infty$, the segment division strictly converges to the Golden Ratio $\Phi \approx 1.618$.
  * **Collision Immunity**: Apex handle dot at $t = 0.500$ and label pill are separated by $>30\,\text{pt}$, eliminating visual overlap completely.
  * **Rotational Invariance**: Operates natively in curve parameter space $t$, functioning identically for horizontal, vertical, and diagonal orientations.
* **Pinned Label Pill & Dynamic Canvas Centering**:
  * Enclosed in frosted glass capsule with subtle border.
  * Dynamically centered at $(x, y)$ via centered 0×0 overlay and `.fixedSize()` (eliminating hardcoded offsets and centering text of any character length).
  * Size of the words: 0.8 × the smaller font of the two units shown, rounded to 0.5, between 6 and 11 (`LinkGeometry.labelFontSize`). The space around them shrinks along. Canvas, clicks, layout and export share it (`LinkGeometry.labelRect(for:)`).
  * In-place canvas editor expands to fit up to $360\,\text{pt}$ width.
  * Double-click label or press `Enter` to edit text in-place.
* **Arrowhead Direction Cycling**:
  * Click the cycler on the curve just short of the target, or choose in Inspector / Context Menu:
    * `Target` ($\rightarrow$)
    * `Both` ($\leftrightarrow$)
    * `None` ($-$)
    * `Source` ($\leftarrow$)
* **Euclidean Hit-Testing**:
  * Evaluates perpendicular Euclidean distance to the cubic curve within 12 screen points at every zoom level.
  * Includes distance to dynamic golden label pill and apex handle.
  * Eliminates ZStack gesture conflicts, ensuring any link can be clicked and selected regardless of creation order.
  * Clicks resolve in paint order (`hitTarget(at:)`): the words of selected links, then leaf nodes and collapsed containers, then links, then expanded containers. Handles own their presses (`isControlHandle(at:)`), so a handle drag never also starts a marquee.
  * Selecting a link softly highlights the units at both ends, without selecting them. A closed box is highlighted for a unit inside it.
  * Several links between a closed box and the same unit are drawn as one line, "N links" (`Engine/VisibleLinks.swift`). Selecting it selects all of them; its words cannot be edited.
  * The link under the pointer highlights, and shows `+ Label` when unlabeled. Right-clicking a link selects it so the canvas menu offers its actions.

---

### 6. Link Inspector Multi-Line Annotation Textbox
* Upgraded from single-line input to an auto-expanding multi-line text editor (`axis: .vertical`, `lineLimit(3...8)`).
* Includes real-time character count indicator (e.g. `68 chars`).
* Ample vertical space displays long link labels comfortably without clipping or horizontal overflow.
