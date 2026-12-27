# LiteVUE Specification 02: Canvas & Universal Selection Engine

---

### 1. Feature Purpose
Provides high-precision mouse tracking, multi-element selection, inline multiline text editing, and canvas navigation with zero gesture collisions.

---

### 2. Universal Selection Tool (`V`)
* **Trigger**: Click `Select` on toolbar or press `V` key.
* **Element Selectability**:
  * **Concept Nodes**: Single click selects node card exclusively.
  * **Text Notes / Boxes**: Single click selects text element.
  * **Containers**: Single click selects container header or body.
  * **Curved Links**: Click within 28pt Euclidean stroke envelope to select link.
  * **Relation Pills**: Single click on label pill selects link and focuses pill.
* **Multi-Selection**:
  * `Shift + Click` / `Cmd + Click`: Toggles element in/out of current selection set one-by-one.
  * `Cmd + A`: Selects all nodes and links on the entire canvas.

---

### 3. In-Place Multiline Text Editing
* **Activation**:
  * **Double-Click**: Double-click any node card, text note, or link label.
  * **Enter Key**: Press `Return` / `Enter` when any node or link is selected.
* **Editor Component**: Native multiline editor overlaid directly in-place (`axis: .vertical`).
* **Focus & Auto-Select**: Automatically grabs first responder and selects text.
* **Key Commands**:
  * `Return`, `Shift+Return`, `Option+Return`: Inserts a newline (multiline text support).
  * `Cmd+Return` or Keypad `Enter`: Commits new text to graph model.
  * Click Outside / Blur: Auto-commits text via `.onDisappear`.
  * `Escape`: Cancels edit without saving changes.
* **Keyboard Safety Guard**: `Backspace` is strictly isolated—deleting characters inside the editor never triggers canvas node deletion.

---

### 4. Marquee Box Selection & Shift-Drag Force Mode
* **Standard Trigger**: Drag mouse across empty canvas background, or across empty content shelf space inside expanded containers (both Concept Containers and Text Note Containers) in Select mode (`V`).
* **Force Marquee (`Shift + Drag`)**: Holding `⇧` while dragging forces marquee selection frame creation from anywhere on the canvas, even when starting directly on top of node cards or container headers.
* **Visual**: Translucent blue bounding box with 1.5pt solid border.
* **Capture Rules**:
  * Selects all nodes intersecting the selection box.
  * Selects all links whose connected nodes are enclosed or intersect the box.
* **Post-Capture**: Enclosed elements can be moved, grouped (`Cmd+G`), or deleted (`Backspace`) together.

---

### 5. Canvas Direct Manipulation & Option-Drag Duplication
* **Double-Click Canvas**: Instantly spawns a new concept node at mouse cursor.
* **Double-Click Rule** (Phase 39): SwiftUI's two-tap gestures count any two presses within the double-click time, including drags and presses far apart. `CanvasViewModel.acceptsDoubleClick(clickCount:)` accepts only two clicks in place: no pointer drag (node move, handle resize, marquee, pan — `notePointerDrag()`) in the last 0.35 s, and the system click count ≥ 2 when known. Used by the canvas double-click and by node double-click editing (`NodeView.onDoubleClickEdit`); the context menu's Edit Label stays direct.
* **1:1 Mouse Tracking**: Node positions are cached on drag start (`getSelectedNodePositions`); movement follows mouse delta exactly without drift.
* **Option-Drag Duplication (`⌥ + Drag`)**:
  * Holding `⌥` (Option) while dragging any selected concept node, container, or group clones the selection in-place (`offset: 0`, identical label without suffix).
  * Selection switches to the clones, and continuous drag moves the copies with `NSCursor.dragCopy` green `+` badge.
  * Original nodes remain completely stationary. Deep-clones nested subtrees and internal links.
  * Encapsulated in an interaction transaction: a single `⌘Z` (Undo) immediately removes the clones and restores the exact pre-drag state in 1 step.
* **Normal Drag**: Translates selected nodes without modifier interference.
* **Pan Mode (`H`)**: Drag canvas to navigate infinite plane (or hold `Spacebar`, or mechanical middle-click button 2).
* **Zoom Control & Viewport-Centered Scaling**:
  * **Shortcuts & Gestures**: `⌘+` / `⌘=` (Zoom In), `⌘-` (Zoom Out), `⌘0` (Reset 100%), `⌘9` (Zoom to Fit), Command + Scroll Wheel, and Trackpad Pinch-to-Zoom.
  * **Center & Cursor Anchoring**: Smoothly scales invariant around the mouse cursor position (or viewport midpoint) by calculating $P'_{\text{pan}} = A - C_{\text{canvas}} \times s_{\text{new}}$, completely preventing spatial drift.
  * **Smallest zoom**: zooming out stops at whichever comes first: the smallest text would become invisible (below 3 pt on the screen), or the whole map would cover less than a quarter of the screen (formula: spec 01 §2.4). Deleting units that leave a small map brings it back to a visible size.
  * **The limit speaks**: zooming past it, by any key, button or gesture, shows which of the two it is ("Any smaller, and the smallest text is invisible. ⌘1 shows the whole map." or "The whole map fits and fills a quarter of the screen or less."). The message goes away by itself. The same holds for the largest zoom, 400 %.
  * **Text keeps its proportions**: the system font spaces small sizes wider. `Text.zoomed` corrects this, so titles and line breaks are the same at every zoom.

---

### 6. Translucent Cursor-Follow Hover Hint Card
* **Debounce Delay**: 500ms (0.5s) hover delay prevents flickering during rapid pointer traversal across tools and ensures intentional inspection.
* **Translucent Frame**: Frosted `ultraThinMaterial` (75% opacity) + subtle 20% window tint and 10% delicate stroke border, allowing canvas diagram elements underneath to subtly show through.
* **Multiline Typography**: Max width constrained to 175pt with automatic multiline wrapping (no text run-off or truncation).
* **Smart Edge Flip**: Tooltip dynamically reflects to left of cursor when near the right screen edge (e.g. Inspector), and flips above cursor near the bottom window edge.

---

### 7. Floating Balanced Status Pill
* **Layout**: Compact capsule pinned at bottom-center of canvas viewport.
* **Interactive Metrics**:
  * Monospaced zoom scale percentage (e.g. `100%`) — clickable button to instantly reset canvas magnification to 100% (`⌘0`).
  * Current active tool & keyboard shortcut badge (e.g. `Select [V]`).
  * Live contextual status (selection count, container nested item count, link adjustment hint, or canvas statistics + `⌥-drag Clone • ⇧-drag Marquee` instruction).
  * Dynamic action hints when selection is active (`⇧F Auto-Fit • ⇧A Layout • ⌘1 Fit Screen`).

---

### 8. Canvas Framing & Multi-Node Batch Operations

| Feature | Primary Shortcut | Menu / Secondary | Scope & Behavior |
| :--- | :---: | :---: | :--- |
| **Fit to Screen** | `⌘1` / `F` | `⌘9`, `⇧1`, View $\to$ Fit to Screen | Animates canvas pan and zoom scale (down to 5% minimum) so all canvas content fits inside current viewport with comfortable padding. |
| **Batch Auto-Fit Content** | `⇧F` | `⇧⌘F`, Edit $\to$ Auto-Fit Selected Content | Iterates across all selected nodes in a single undo transaction: tight-fits text content padding for regular nodes, packs child bounds + header for containers, and propagates upward to enclosing parents. |
| **Batch Auto-Layout** | `⇧A` | `⇧⌘L`, Edit $\to$ Auto-Layout Selected | Organizes all selected containers into clean internal vertical stacks and aligns standalone selected canvas nodes into a balanced, proportional grid in a single undo transaction. |

* **Single Transaction Undo**: Both batch operations record a single unified undo snapshot before execution, enabling an instant one-step rollback.
* **Inspector & Context Menu Integration**:
  - Multi-Selection Inspector displays batch `Auto-Fit All Content (⇧F)` and `Auto-Layout All (⇧A)` action buttons with item count badge.
  - Right-click canvas context menu and node context menus provide direct access.

---

### 9. Interactive Hit Target & Spacing Optimization
* **Inspector Action Buttons**: Upgraded to `.controlSize(.regular)` with 10–11pt vertical spacing and 32pt height. Prevents accidental clicks between Auto-Fit, Auto-Layout, and Container Grouping actions.
* **Floating Toolbar Buttons**:
  - Spacing increased to 8–9pt between section dividers and 5pt between individual tool buttons.
  - Button frames expanded to 34x32pt (tools) and 32x32pt (operations/actions), with zoom percentage expanded to 44x30pt.
  - Concept creation pill height increased to 32pt with comfortable horizontal padding.

---

### 10. Keyboard Shortcut Architecture & Control+F Disambiguation
* **Robust Keyboard Interception Model**:
  - Global Command shortcuts (`Cmd + 1`, `Cmd + 0`, `Cmd + =`, `Cmd + -`, `Shift + Cmd + F`, `Shift + Cmd + L`, `Cmd + D`, `Cmd + G`, `Shift + Cmd + G`) execute reliably and are never swallowed by inactive or stale `firstResponder` text fields.
  - Tapping or dragging canvas, selecting nodes, resizing handles, or double-tapping automatically resigns `firstResponder` (`NSApp.keyWindow?.makeFirstResponder(nil)`), keeping keyboard shortcuts immediately responsive.
  - Pressing `Escape` while focused in an Inspector text input blurs the input and returns focus directly to the canvas.
* **Control vs. Single-Key Strict Disambiguation**:
  - `Control + F` (`⌃F`), `Shift + Cmd + F`, and `Shift + F` explicitly trigger **Auto-Fit to Content/Text**.
  - `Control + L` (`⌃L`), `Control + A` (`⌃A`), `Shift + Cmd + L`, and `Shift + L` trigger **Auto-Layout**.
  - Single-key shortcuts (`F`, `V`, `N`, `L`, `T`, `G`, `H`) strictly require that **no modifier keys** (`Cmd`, `Shift`, `Control`, `Option`) are pressed. This prevents `Control + F` from ever falling into single-key `F` (Fit to Screen).
* **Fit to Screen & Layout Shortcut Matrix**:
  | Action | Primary Shortcut | Alternate / Single-Key | Behavior when Nothing Selected |
  | :--- | :--- | :--- | :--- |
  | **Fit to Screen** | `Cmd + 1` | `Cmd + 9`, `F` (bare key) | Zooms and pans to fit entire concept map into viewport |
  | **Auto-Fit Text/Content** | `Shift + F` (`⇧F`) | `Control + F` (`⌃F`), `Shift + Cmd + F` | Auto-fits selected nodes to text. When selection is empty, `Shift + F` safely does nothing (prevents unintentional map modifications); `Control + F` auto-fits all nodes. |
  | **Auto-Layout** | `Shift + A` (`⇧A`) | `Control + L` (`⌃L`), `Shift + Cmd + L`, `Shift + L` | Auto-layouts selected hierarchy; if selection empty, organizes entire map |
  | **Fullscreen Window** | `Cmd + Ctrl + F` | Window green zoom button | Toggles standard macOS native fullscreen workspace (`fullScreenPrimary`) |

---

### 11. Proportional Zoom Scaling & Isotropic Transform Invariants
* **Strict Proportionality Under Zoom**:
  - The entire canvas content layer (`ZStack` containing nodes and links) is scaled uniformly via `.scaleEffect(viewModel.zoomScale, anchor: .topLeading)`.
  - Node card dimensions (`width`, `height`), corner radii, border strokes, paddings, and font sizes scale in exact lockstep with identical scaling factor ($\text{scaleX} \equiv \text{scaleY} \equiv \text{zoomScale}$).
  - Text glyphs maintain 100% proportional visual density inside their containers at all zoom levels ($5\% - 400\%+$), avoiding any text shrinkage, truncation, or disproportionality.
  - Zero external layer tampering: avoids setting artificial `contentsScale` overrides that break SwiftUI/AppKit text-to-point mappings.

---

### 12. Inspector Markdown Content Editor with Unified Editing Conventions & Focus-Aware Display
* **Unified Keyboard Interaction Contract (Canvas Node & Inspector)**:
  - **`Shift + Enter`**: Change line (inserts newline `\n` or continues markdown lists: `• ` bullets and `1. ` numbering).
  - **`Enter` (Return alone)**: Confirm editing, commit changes (atomic undo snapshot), and resign focus/first responder.
  - **`Escape`**: Immediately cancel/exit edit mode.
  - **Click Outside**: Clicking anywhere outside the active editable region (canvas background, node, inspector background, or tool controls) immediately confirms changes and resigns first responder.
* **Cursor-Aware Line Targeting with Focus-Aware 底纹 (Color Base)**:
  - Formatting toolbar buttons (`[Title]`, `[Heading]`, `[Body]`, `[• List]`, `[1. List]`) format **strictly the line where the cursor is currently placed**, leaving preceding and succeeding lines untouched. Restricted exclusively to text notes (`shape == .rectangle && isTextNote == true`); concept nodes remain pure bold title text.
  - When focused, the currently active/selected line renders with an accent **color base / 底纹** (`NSColor.controlAccentColor.withAlphaComponent(0.08)`) and an accent left indicator bar, with exact pixel-aligned Y-offset (`lineFragmentRect` + `containerOrigin.y`).
  - When blurred/unfocused, the active line highlight and accent bar completely disappear, presenting a calm, non-trapped display.
  - Editor border renders a subtle blue focus ring (`Color.accentColor.opacity(0.65)`) when focused, and neutral border (`Color.primary.opacity(0.12)`) when resting.
* **Selection Preservation**:
  - Gated cursor line updates in `setSelectedRange` with `if !stillSelecting`, ensuring smooth native mouse drag selection without view jitter or collapsing selection length to 0.

---

### 13. Container-Only Auto-Layout Engine (No Standalone Concept Movement)
* **Zero Unnecessary Movement Invariant**:
  - `autoLayoutSelected()` operates strictly on containers (`node.isContainer == true` or parent container of selected children).
  - Standalone/uncontained concepts on the canvas are **never** rearranged into artificial grids or driven away from their user-placed coordinates ($\Delta = (0, 0)$).
  - When a container and standalone nodes are selected simultaneously, auto-layout organizes only the children within the container and refits the container bounds, leaving all standalone concepts stationary.
* **Convergence & Bound Adjustment**:
  - Deepest nested containers settle first, progressively sizing parent containers bottom-up.
  - Multi-iteration loop (up to 5 passes) guarantees equilibrium convergence within milliseconds without infinite cycling.

---

### 14. Comprehensive All-Node Fit-to-Screen Engine (`zoomToFit`)
* **Accurate Viewport Synchronization**:
  - `CanvasView`'s `GeometryReader` directly binds `geo.size` to `viewModel.viewportSize`. This guarantees that viewport width and height accurately represent the visible canvas area (excluding the docked 280pt Inspector when open).
* **Guaranteed All-Node Inclusion**:
  - `contentBoundingBox()` inspects all active canvas nodes (accounting for collapsed container heights and omitting collapsed hidden children).
  - `zoomToFit` computes required scale `fitScale = min(vp.width / (mapW + 80), vp.height / (mapH + 80))` and sets `targetScale = max(0.05, min(2.0, fitScale))`, with zero arbitrary minimum-scale floor clamping.
  - Centers the canvas bounding box mid-point exactly in the visible viewport.
* **Below the smallest zoom**: Fit to Screen may go below the limit for zooming out by hand, so a large map can always be seen whole.
