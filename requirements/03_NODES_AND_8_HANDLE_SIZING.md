# LiteVUE Specification 03: Nodes, Creation & 8-Handle Sizing Engine

---

### 1. Feature Purpose
Provides complete creation and sizing control for concept cards, shapes, and containers, matching Tufts VUE (`ResizeControl.java`, `NodeTool.java`) with zero gesture preemption.

---

### 2. Dual-Mode Node & Text Creation Mechanics
LiteVUE supports two direct creation modes for the Node (`N`) and Textbox (`T`) tools:
1. **Click Creation (Default Size & Shifted Presets)**:
   * Single click on canvas spawns element centered or top-left anchored at mouse coordinates:
     * **Concept Nodes**: Standard default dimensions $115 \times 44\,\text{pt}$ (comfortably holds on average 2 words without awkward wrapping).
     * **Text Notes / Textboxes**: Standard default dimensions $160 \times 50\,\text{pt}$ (comfortably holds at least 7 words across a line).
   * **Preset Shift (One Level Down)**:
     * **Compact**: $85 \times 34\,\text{pt}$ (tight single-word tokens).
     * **Standard (Default on Creation)**: $115 \times 44\,\text{pt}$ (previous compact is now standard).
     * **Wide**: $160 \times 56\,\text{pt}$ (previous standard is now wide).
   * Instantly focuses the inline label editor for immediate typing.
2. **Drag Creation (Custom Size)**:
   * Press mouse down and drag across the canvas.
   * Renders a real-time preview boundary box $[x_0, y_0, \Delta x, \Delta y]$.
   * Releasing mouse instantiates the node with the exact dragged dimensions, clamped to minimum boundaries ($40 \times 24\,\text{pt}$).
   * Automatically selects the new node and opens the inline text editor.

---

### 3. Tufts VUE 8-Handle Resizing Engine
* **Visual Presentation**:
  * 8 white-filled square handles (8×8pt) with blue border (`#3B82F6`).
  * Displayed on selected, non-collapsed nodes and containers.
  * Centered directly on corners and edge midpoints.
* **Handle Layer & Hit Square** (Phase 39, 2026-11-30):
  * Handles are drawn by `CanvasView` in **Layer 4**, above every node and link (not inside `NodeView`): no node's drag area can clip them and no other node can cover them.
  * Each handle answers on a square of ±`LayoutConstants.resizeHandleHitRadius` = 9 **screen** pt around its point, at every zoom, inside and outside the node edge. The square is laid out with `.position` (an `.offset` view keeps its layout frame at the origin and still answers there; that sent presses in a leaf's top-left corner to the Left handle).
  * `CanvasViewModel.resizeHandle(at:)` is the single model of that square (radius ÷ zoom in canvas units). The hover cursor, the canvas click/marquee logic (`isControlHandle`) and the view agree by construction.
  * Overlap rule: handles are drawn in `ResizeHandlePosition.drawOrder` (edges, then corners on top); `resizeHandle(at:)` checks in reverse, so on a small zoomed-out node the corner wins in both.
* **Handle Roles**:
  | Index | Handle | Direction | Pinned Anchor | Cursor Type |
  | :--- | :--- | :--- | :--- | :--- |
  | **0** | Top-Left (NW) | Up & Left | Bottom-Right corner | Diagonal frame-resize (macOS 15+), crosshair on 14 |
  | **1** | Top (N) | Up / Down | Bottom edge | Frame-resize up/down (`↕`) |
  | **2** | Top-Right (NE) | Up & Right | Bottom-Left corner | Diagonal frame-resize (macOS 15+), crosshair on 14 |
  | **3** | Right (E) | Left / Right | Left edge | Frame-resize left/right (`↔`) |
  | **4** | Bottom-Right (SE) | Down & Right | Top-Left corner | Diagonal frame-resize (macOS 15+), crosshair on 14 |
  | **5** | Bottom (S) | Up / Down | Top edge | Frame-resize up/down (`↕`) |
  | **6** | Bottom-Left (SW) | Down & Left | Top-Right corner | Diagonal frame-resize (macOS 15+), crosshair on 14 |
  | **7** | Left (W) | Left / Right | Right edge | Frame-resize left/right (`↔`) |
  * Cursor source: `ResizeHandlePosition.cursor` (Views/NodeView.swift), set by `CanvasView.updateResizeCursor` on every hover move while over a handle square.

* **Anchor Pinning Formulation**:
  * Top/Left drags modify origin $(x, y)$ while fixing opposite bounds $(x_{\max}, y_{\max})$.
  * Bottom/Right drags modify $(width, height)$ while fixing origin $(x, y)$.
* **Boundary Inversion Clamping**:
  * Concepts and notes clamped to minimum $50 \times 30\,\text{pt}$ (handle drag); model floor $36 \times 22$.
  * Containers clamped to minimum $120 \times 80\,\text{pt}$.
  * **Box content clamp** (`updateNodeRect`): each edge is clamped on its own — left ≤ children − 12, top ≤ children − 12 − `effectiveHeaderHeight`, right/bottom ≥ children + 12 — so the dragged edge stops at the contents and the opposite edges never move.
* **Gesture Isolation Invariant**:
  * Handles sit in their own top layer, a sibling of every node, so a press on a handle never reaches a node's drag gesture.
  * Their `DragGesture` runs as `.highPriorityGesture`; the canvas marquee skips presses where `resizeHandle(at:)` answers.
  * Guarantees resizing never accidentally moves the node.
* **Verification**: test domain 56 (model) and the UI harness `LiteVUE/Tests/UIHarness/` (real `CanvasView`, synthetic mouse events, screenshots): every handle × grab point (center, outside, inside) × concept/note/shapes/boxes × nesting depth 0–3 × zoom 0.6/1.0/1.6, inward shrink, moves in place and between levels, and press/cursor hit maps.

---

---

### 4. Inspector & Auto-Fit Controls
* **Dimensions Panel (`Cmd + I`)**: Numeric point inputs for width and height.
* **Auto-Fit to Label (`Shift + Cmd + F` / `Shift + F`)**: Calculates required dimensions based on number of lines and longest line width, refitting the node boundary without clipping.

---

### 5. Concept Nodes vs. Text Notes & Apple Notes Formatting Architecture
* **Distinct Visual & Semantic Invariants**:
  * **Concept Node (`isTextNote == false`)**:
    * Diagrammatic concept entity: $14\,\text{pt}$ semibold, centered label alignment.
    * Thicker border stroke ($1.0\,\text{pt}$ or $1.5\,\text{pt}$ for containers).
    * Primary colors (`#D5E3F8` soft pastel blue default).
  * **Text Note / Annotation (`isTextNote == true`)**:
    * Document/note entity: Left-aligned, slimmer border ($0.75\,\text{pt}$), soft pastel yellow (`#FEF08A`) default.
    * Apple Notes font size and weight hierarchy:
      * **Heading 1 / Title**: $14\,\text{pt}$ bold (same prominent size as concept default).
      * **Heading 2**: $12\,\text{pt}$ semibold.
      * **Body Text**: $11\,\text{pt}$ regular (slimmer and smaller than concept nodes).
      * **Bullet List**: Prefixed with `• ` (subtle hanging indent).
      * **Numbered List**: Prefixed with auto-incrementing numbers (`1. `, `2. `).
* **Markdown Typing Triggers & Apple Notes Auto-Continuation**:
  * Typing `# ` at line start transforms line into Title.
  * Typing `## ` at line start transforms line into Heading 2.
  * Typing `- ` or `* ` at line start auto-converts to bullet `• `.
  * Pressing `Return` on a bulleted/numbered line automatically continues the list on the next line (`• ` or next number).
  * Pressing `Return` on an empty bullet/number line exits list mode and reverts to plain body text.
* **Real-time Live Synchronization**:
  * Live keystrokes and multiline returns synchronize in real time to the document model and the right-hand Inspector Content pane without requiring blur or re-selection.
  * Live typing does not pollute the undo history; only committed edits record undo checkpoints.
* **Right-Hand Formatting Toolbar**:
  * Dedicated format strip in the right Inspector panel: `[Title]`, `[Heading]`, `[Body]`, `[• List]`, `[1. List]`.

---

### 6. Text Block Fixed Width Invariance & Dynamic Auto-Wrap Length Addition
* **Fixed Width Invariance Principle**:
  * The initial default width ($160\,\text{pt}$ for text notes, $115\,\text{pt}$ for concept nodes) establishes the user's intended column layout.
  * When typing live into a text note, horizontal width remains **strictly invariant** (`node.width` does not expand or add horizontal space).
  * Auto-wrap automatically wraps words to the next line once text exceeds the note's column width.
* **Dynamic Downward Length (Height) Expansion**:
  * `calculateWrappedTextHeight(for:label:)` measures the vertical pixel height needed by the wrapped text lines.
  * `node.height` dynamically expands downwards as content wraps, seamlessly keeping all lines visible and auto-enveloping parent containers.
* **Auto-Fit Behavior**:
  * Text notes preserve their current column width while fitting height tightly to text content.
  * Concept nodes fit snugly around text without excessive horizontal padding.

