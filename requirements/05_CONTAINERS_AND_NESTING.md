# LiteVUE Specification 05: Universal Nesting & Containers

---

### 1. Feature Purpose
Implements arbitrary-depth hierarchical concept containment, dynamic auto-enveloping, multi-column child auto-layout, child preservation on deletion, and sub-graph collapsing with full Tufts VUE parity (`LWNode extends LWContainer`).

---

### 2. Universal Nesting Mechanics
* **Tufts VUE Parity Principle**: Every concept node has innate container capabilities; there is no rigid barrier between a "node" and a "container".
* **Progressive Margin Reduction**:
  * Container padding reduced to a sleek **12.0 pt** (`LayoutConstants.containerPadding = 12.0`).
  * Container title band: `max(22, lines × font × 1.25 + 8)` pt, one formula (`ContainmentEngine.conceptHeaderHeight`) for canvas, layout and export. A 14 pt title takes **26 pt** (was 35 before 2026-12-25).
  * Auto-layout grid spacing reduced to **13.0 pt**.
  * Concept node inner horizontal padding: **6.0 pt**; text note padding: **8.0 pt**.
* **Container Content Squeeze Protection**:
  * `ContainmentEngine.minimumContentBounds(for:in:)` calculates the bounding box enclosing all nested children plus 12pt margins and header.
  * Preset buttons (Compact, Standard, Wide) in the Inspector and manual resizing handles are strictly clamped to `minimumContentBounds`.
  * Prevents containers from ever collapsing below the required area of their nested children, eliminating accidental child ejection or content squishing.
* **Visual Affordance: Colored Header Band, Lighter Body** (Phase 38, 2026-11-30):
  * The header keeps the node's own color: Type A draws its full fill gradient over `ContainmentEngine.headerBandHeight(for:)`; Type B draws its note text area at 0.88 opacity. The body below is lighter (Type A 0.18, Type B 0.42). Type A needs no hairline (the band edge separates); Type B keeps its 0.75 pt divider at the band edge. Export (PNG/PDF) draws the same band.
  * **Header Zone (colored band)**: pointing hand cursor; dragging it moves the container and all nested contents lockstep. `headerBandHeight` is the single source for the drawn band, the header's drag area and `CanvasViewModel.isDraggableNode`.
  * **Body (lighter shelf)**: arrow cursor. Direct interaction with docked children; dragging empty shelf space starts a **marquee selection frame** (`isDraggableNode == false`) without moving the container.
* **Mouse-Driven Drop Target Resolution & Innermost Depth Dominance**:
  * Drop targeting directly evaluates the live mouse cursor position (with an **8.0 pt tolerance capture margin**) rather than the geometric center or bounding box overlap of the dragged elements.
  * **Innermost Depth Dominance**: If the mouse cursor is inside a smaller container or textblock nested within a larger container, the inner container (`depth = 1`) strictly wins over the outer container (`depth = 0`), eliminating ambiguity when dropping into deeply nested hierarchies.
  * **Reposition-in-Place Invariant** (Phase 38): a dragged node's own parent is never a drop target, and while the mouse is still inside that parent, nothing containing the parent (grandparent and up) is a target either. A drag that ends inside the node's box is a reposition: same parent, same font, same size. On release, "left its box" is judged by the mouse position (node center only for keyboard nudges). Verified by test domain 55 for concept and text-note containers.
  * **Roots-Only Docking Invariance**: When dropping a container group into another container, only top-level roots are re-parented; all descendant child nodes retain their original sub-tree parentage without being flattened into the new parent.
* **Semi-Transparent Drag Feedback**:
  * During active dragging (`isDraggingNodes == true`), the dragged nodes, all recursive descendants, and internal links render at **0.65 opacity** with a smooth 0.15s ease-in-out transition.
  * Reveals underlying canvas elements, container borders, and candidate drop targets directly underneath the cursor.
* **Drag-to-Dock & Domain Enclosure**:
  * Drag any concept node, oval, diamond, or textbox over another node or container.
  * Hovered target displays a vibrant **green halo** confirming drop readiness.
  * Releasing mouse docks the child:
    1. Sets target `isContainer = true`.
    2. Registers child ID in target `childIDs`.
    3. Sets child `parentID = targetID`.
  * **Drop Jump / Domain Enclosure**: If by the time the node is dropped it is not fully enclosed in the container's interior domain:
    * The node automatically jumps into the container content area below the header (`y >= container.y + headerHeight + padding`) and within bounds (`x >= container.x + padding`).
    * **Associate Nested Node Translation**: If the dropped node is itself a container with nested children, all associated nested nodes are translated by the exact same jump delta, preserving internal relative layouts perfectly.
  * **Sibling Container Exclusion**: Nodes inside a container are prevented from straddling or penetrating nested sibling child containers; collisions push the node outside the sibling container with neat 12pt margins, **the shortest way** (left, right, above or below, whichever moves it least — Phase 39). The enclosing box grows to fit, so a node let go in the narrow margin beside a box stays on that side instead of jumping to the box's far side (`ContainmentEngine.ensureDomainEnclosure`; checked in domain 56 and by the UI harness "L2 → L1" move).
* **Multi-Node Drag Undocking & Container Invariance**:
  * Selecting multiple children inside a container and dragging them outside the container's perimeter undocks them cleanly onto the root canvas (or into a new target).
  * The original parent container preserves its exact position and dimensions without drifting or expanding over the undocked elements.
* **Auto-Expanding & Tight Bounds Envelope**:
  * Container expands its width and height dynamically with 12pt padding to enclose all children.
  * `tightFitContainerBounds` ensures children never get cut off or positioned outside parent bounds.
* **Hierarchical Coordinate Tracking**:
  * Translating parent container moves all docked children and internal links with 1:1 synchronization and zero lag.

---

### 3. Container Deletion & Child Preservation Semantics
* **Preservation Rule**: Deleting a container node undocks and preserves all nested children to the root canvas, **unless** all children and the container are simultaneously selected.
* **Child Re-parenting**: Preserved children retain their current world canvas coordinates, with `parentID = nil`.

---

### 4. Internal Auto-Layout & Sizing
* **Auto-Layout Children & Multi-Iteration Convergence**:
  * Automatically organizes nested child nodes in balanced multi-column grid layouts with uniform spacing (`LayoutConstants.containerGridSpacing = 13.0 pt`).
  * **Recursive Bottom-Up Processing**: Deepest/innermost child containers are laid out first so internal dimensions settle before ancestor containers position them.
  * **Descendant Lockstep Translation (`translateHierarchy`)**: Moving a container child translates its entire nested subtree by the identical delta vector, ensuring zero dissociation of nested children.
  * **Iterative Convergence Loop**: Runs up to `maxIterations = 5` checking geometric displacement across all nodes with an equilibrium threshold $\epsilon = 0.5$ pt. As soon as all node positions and bounds stabilize, execution halts cleanly, mathematically preventing infinite loops.
  * Triggerable via Inspector button `Auto-Layout Children (⇧A)`, Edit menu (`⇧⌘L`), or right-click Context Menu.
* **Sub-Graph Collapse & Expansion**:
  * Click `[-]` button on container header.
  * Container collapses into a compact summary bar, as wide as its title, with the item count. Its open width is remembered.
  * Enclosed children are hidden from canvas; external links dynamically re-route to container outer boundary.
  * Click `[+]` to restore children and expand container. If it would cover a neighbour, siblings to the right and below move aside by the growth, in their order; otherwise nothing moves (`ContainmentEngine.makeRoom`).

---

### 5. Grouping & Container Controls
* **Group Selected (`Cmd + G`)**:
  * Spawns a new container envelope bounding all selected nodes.
  * Accessible via keyboard shortcut `Cmd + G` or right-click Context Menu ("Group Selected into Container").
* **Ungroup Selected (`Shift + Cmd + G`)**: Removes container envelope and unpacks children back to root canvas.
* **Inspector Container Toggle**: Any concept node can toggle its container header on/off via the "Container Header" toggle switch in the Inspector.
* **Circular Nesting Guard**: Traverses hierarchy upwards (`isAncestor`) to prevent infinite recursive docking loops.
