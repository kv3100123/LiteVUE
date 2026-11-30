# LiteVUE: User & Operating Guide
## Native Concept Mapping for macOS

---

## 🚀 1. Quick Start & Launch

LiteVUE is a native macOS app for concept maps. It runs on **macOS 14 Sonoma or later**, on both **Apple Silicon and Intel** Macs, and needs **no other software** (no Java, no internet, no account). It opens maps made with Tufts VUE (`.vue`) and saves its own format (`.lvue`).

### Installing from the zip

1. Double-click `LiteVUE-<version>-macOS.zip`, then drag **LiteVUE** into **Applications**.
2. First open only: if macOS says it cannot verify LiteVUE, click **Done**, open **System Settings ▸ Privacy & Security**, and click **Open Anyway** next to LiteVUE. (Builds signed and notarized by a registered Apple developer open without this step. See `publication/SHARING_GUIDE.md`.)

### Opening maps

* Double-click any `.lvue` file in Finder, or drop it on LiteVUE's Dock icon. Tufts VUE `.vue` maps can be opened the same way (Finder ▸ Open With ▸ LiteVUE).
* Or use **File ▸ Open Concept Map… (`Cmd + O`)**.
* Each map opens fitted to the window: the whole map visible, never enlarged above 100%.
* With no file, LiteVUE reopens the map you had open last.

### Running from the source folder (developers)

* `./run_litevue.sh` opens `dist/LiteVUE.app`, building it first if needed.
* `./LiteVUE/build_app.sh` builds the app and the zip into `dist/`.

---

## 🛠️ 2. Interface Overview

```
+---------------------------------------------------------------------------------------------------------+
| [V] [N] [L] [T] [G] [H] | [Group] [Trash] | [Undo] [Redo] | [- 100% +] | [Save] [Export] [Import] [Present] [?] |
+---------------------------------------------------------------------------------------------------------+
|                                                                                                         |
|   +---------------------------------------+                             +---------------------------+   |
|   | Conceptual Framework          [ - ]   |                             | Concept Inspector         |   |
|   |                                       |                             +---------------------------+   |
|   |   +---------------+   +-----------+   |                             | Label: Concept Alpha      |   |
|   |   | Concept Alpha |   | Concept B |   |                             | Shape: Rounded Rectangle  |   |
|   |   +-------+-------+   +-----^-----+   |                             | Fill:  [Sapphire Blue]    |   |
|   |           \--- Bézier Link -/         |                             | Font:  14 pt              |   |
|   +---------------------------------------+                             +---------------------------+   |
|                                                                                                         |
+---------------------------------------------------------------------------------------------------------+
```

### 2.1 The Floating Toolbar (Top)
The floating glassmorphic toolbar provides immediate access to all tools and actions:
* **Direct Node & Container Creation**:
  * `+ Concept (Cmd + N)`: Instantly spawns a fresh concept node at the center of your viewport.
  * `+ Container`: Instantly spawns a container group at your viewport center.
* **Canvas Direct Placement**:
  * **Double-Click Canvas**: Instantly creates a new concept node directly at your mouse cursor.
  * **Right-Click Context Menu**: Right-click anywhere on the canvas to insert concepts, containers, or zoom to fit.
* **Tool Selectors**:
  * `Select (V)`: Select, drag with 1:1 cursor synchronization, or drag empty canvas for **Marquee Box Selection**.
  * `Node (N)`: Click anywhere on the canvas to place a concept node.
  * `Link (L)`: Click concept A, then click concept B to link them, or drag from edge ports.
  * `Text (T)`: Quick text annotation tool.
  * `Nest (G)`: Create hierarchical container nodes.
  * `Pan (H)`: Hand tool to pan across the infinite canvas (or hold `Spacebar` / 2-finger trackpad drag).
* **Quick Actions**:
  * `Group (Cmd + G)`: Group selected nodes into a container.
  * `Delete (Backspace)`: Delete selected concepts or links.
  * `Undo (Cmd + Z)` / `Redo (Cmd + Shift + Z)`: Step backward/forward in history (capped at 30 states to preserve RAM).
  * `Zoom (-, 100%, +)`: Instant zoom control with 1-click 100% reset (`Cmd + 0`).
  * `Toggle Inspector (Cmd + I)`: Show or hide the right inspector panel.
  * `Save (Cmd + S)`: Save native `.lvue` JSON concept map.
  * `Export (Cmd + E)`: Export high-resolution PNG or vector PDF.
  * `Import`: Direct importer for legacy Tufts VUE XML concept maps (`.vue`).
  * `Present (Cmd + P)`: Fullscreen pathway presentation walkthrough.
  * `Help (?)`: In-App Quick Manual and interactive guide.

### 2.2 The Concept & Link Inspector (Right)
* **When a Node is Selected**:
  * Edit concept label and detailed notes.
  * Choose shapes: **Rounded Rectangle**, **Ellipse / Oval**, **Diamond**, **Capsule**, or **Rectangle**.
  * Instant color swatches (Tailored Apple Silicon dark/light palettes).
  * **Font Level**: five levels, **XS 10 · S 12 · M 14 · L 17 · XL 20 pt**, plus a fine-tune −/+ that stays inside the chosen level (M: 14–16 pt). Shortcuts `Cmd + ]` bigger, `Cmd + [` smaller. Nesting can also show text at **8 pt and 6 pt** (the smallest).
  * When nesting changes how a font is shown, an orange note under the levels explains why (e.g. *shown as S: nested 1 level deep*).
* **When a Link is Selected**:
  * Pinned link annotation textbox (e.g. *"leads to"*, *"causes"*, *"contains"*).
  * Directional arrowheads: **None**, **Target**, or **Both (Bidirectional)**.
  * Curvature arc adjustment slider.

### 2.3 The In-App Help & Quick Manual System (`?` / `Cmd + ?` / `F1`)
LiteVUE includes a dedicated, built-in interactive manual sheet:
* Click the blue **`?`** button on the toolbar or press `Cmd + ?` (or `F1`).
* **Interactive Tabs**:
  1. **🚀 Quick Start**: Fundamental concept mapping workflow.
  2. **⌨️ Shortcuts & Gestures**: Complete cheat-sheet for trackpad and keyboard.
  3. **📦 Hierarchical Nesting**: Grouping, drag-docking, and sub-graph collapsing.
  4. **➰ Curved Bézier Links**: Splines, pinned label textboxes, and ray-casting.
  5. **🔄 Tufts VUE Migration**: Importing legacy `.vue` maps with zero loss.
* **Offline Fallback**: LiteVUE bundles this complete `USER_GUIDE.md` inside `LiteVUE.app/Contents/Resources/USER_GUIDE.md`, accessible anytime from the **Help** menu even without network.

---

## 🎨 3. Core Capabilities & Mechanics

### 3.1 Fluid Curved Bézier Links & Pinned Annotations
* **Effortless Drawing (Link Tool `L` & Edge Port)**:
  * **Link Tool (`L`)**: With the Link tool selected, clicking and dragging *anywhere* on a concept node instantly draws an interactive rubber-band line to the cursor.
  * **Hover Connection Port**: In Select mode (`V`), hovering over any concept node reveals a connection port on its right edge. Dragging from this port starts drawing a link without switching tools.
  * **Candidate Target Halo**: Dragging a link over any node highlights it with a vibrant cyan glow halo, confirming target acquisition before release.
* **Tufts VUE Drag-to-Canvas Drop (`comboMode`)**:
  * Dragging a link out from a concept node and releasing it directly onto an empty area of the canvas automatically creates a brand new concept node at that location and connects it with an arrow!
  * The newly created concept node immediately enters inline text editing so you can name it without extra clicks.
* **Multi-Link Non-Overlapping Curves**:
  * Drawing multiple connections between the same two nodes automatically assigns alternating curvature offsets (±40pt). Links never stack on top of each other.
* **Apex Curvature Handle & Double-Click Reset**:
  * Selecting a link reveals an interactive circular handle at the curve's apex midpoint. Drag it perpendicularly to bow the curve smoothly around other nodes.
  * Double-clicking the apex handle instantly straightens the curve back to a flat chord (`curvatureOffset = 0`).
* **Direct In-Place Label Editing**:
  * Double-click any link or press `Return` / `Enter` when a link is selected to edit its label inline with auto-focused text and frosted glass pill backing.
  * Alternatively, clicking the `[ + Label ]` pill on selected links allows instant annotation.
* **Interactive Arrowhead State Cycling**:
  * Click directly on an arrowhead on the canvas, or cycle its direction in the Inspector:
    `Target` ( $\rightarrow$ ) $\rightarrow$ `Both` ( $\leftrightarrow$ ) $\rightarrow$ `None` ( $-$ ) $\rightarrow$ `Source` ( $\leftarrow$ ).
* **Dynamic Perimeter Ray-Casting**:
  * Links calculate real-time ray-cast intersection points on the perimeters of connected nodes—never penetrating or obscuring node bodies.
* **Generous 28pt Hit-Testing**:
  * Clicking anywhere within a 28pt wide envelope along the curve effortlessly selects the link.

### 3.2 Double-Click Text Editing & Native Context Menus
* **Universal Selection Tool (`V`)**:
  * **Select Any Element**: Click on any node, text note, container, link spline, or relation pill to select it exclusively. Hold `Shift` to add to the existing selection.
  * **Edit Any Element**: Double-click any node or link (or press `Return` / `Enter` when selected) to activate in-place native editing.
  * **Marquee Box Selection**: Click and drag across the canvas background to draw a selection rectangle. All enclosed nodes and connecting links are selected simultaneously.
  * **Delete Any Element**: Press `Backspace` / `Delete` to remove all currently selected nodes and links in one stroke.
* **Instant Double-Click Text Editing**:
  * **A double-click is two clicks in place**: two quick drags (moving or resizing a node twice in a row) never open the editor or create a new node.
  * **Move by grabbing anywhere**: press anywhere on a node, including on its label or note text, and drag; even a nudge of a few points moves it. (A box moves by its colored header band.)
  * **Concepts & Containers**: Double-clicking anywhere on a node card or directly on its label text activates an inline native `NSTextField` with auto-focus and full text selection. Type your changes and press **Return** to commit, or **Esc** to cancel without losing your original text.
  * **Links**: Double-clicking a link curve or its center label pill opens the inline relation editor.
* **Rich Right-Click Context Menus (`NSMenu`)**:
  * **Node Context Menu**:
    * **Edit Label (Enter)**: Immediately enters inline text editing mode.
    * **Shape Submenu**: Switch on-the-fly between *Rounded Rectangle*, *Ellipse / Circle*, *Capsule*, *Diamond / Decision*, and *Rectangle*.
    * **Fill Color Submenu**: One-click palette selection across *Tufts Sky Blue*, *Tufts Soft Green*, *Tufts Sand Gold*, *Yellow Note*, *Classic White Card*, *Modern Blue*, *Slate / Charcoal*, and *Crimson Red*.
    * **Font Level Submenu**: *XL 20 pt*, *L 17 pt*, *M 14 pt*, *S 12 pt*, *XS 10 pt*; the current choice is ticked.
    * **Size Submenu**: Quick sizing controls (*Auto-Fit to Text*, *Compact 100x40*, *Standard 150x60*, *Wide 220x60*, *Large Card 280x120*, *Container Size 360x240*).
    * **Connect Link (L)**: Starts drawing a connection link directly from this node.
    * **Nesting Controls**: *Group into Container (`Cmd+G`)* or *Ungroup Container (`Shift+Cmd+G`)*, plus *Collapse / Expand Sub-graph*.
    * **Duplicate (`Cmd+D`)** & **Delete (`Backspace`)**.
  * **Link Context Menu**:
    * **Edit Label**: Edit relationship annotation inline.
    * **Direction Submenu**: Choose between *Target ($\rightarrow$)*, *Both ($\leftrightarrow$)*, *None ($-$)*, and *Source ($\leftarrow$)*.
    * **Straighten Curve**: Snaps curved spline back to a flat chord.
    * **Stroke Color & Thickness Submenus**: Adjust visual weight (1pt to 4pt) and stroke tints.
    * **Delete Link (`Backspace`)**.
  * **Canvas Background Context Menu**:
    * Quick creation for **New Concept Node (`N`)**, **New Text Note (`T`)**, and **New Container Group (`G`)**.
    * Navigation shortcuts: **Select All (`Cmd+A`)**, **Reset Zoom 100% (`Cmd+0`)**, and **Zoom to Fit (`Shift+Cmd+0`)**.

### 3.3 Tufts VUE 8-Handle Resizing Engine & Node Dimensions
LiteVUE faithfully reproduces the classic **Tufts VUE 8-Handle Resizing System** (`VUE2/src/tufts/vue/ResizeControl.java`) with modern Apple Silicon responsiveness:
* **Vector 1: Interactive Canvas 8-Handle Resizing**:
  * Selecting any node immediately reveals 8 distinct white-filled selection handles:
    * **4 Corners**: Top-Left, Top-Right, Bottom-Right, Bottom-Left.
    * **4 Edge Midpoints**: Top, Right, Bottom, Left.
  * **Where to grab**: each handle answers on a small square around it (9 pt each way at every zoom), both inside and outside the node's edge. The resize cursor appears over exactly that square, so when the cursor changes you can drag. Handles are drawn above every other node and link, so nothing can cover them. On a small node seen zoomed out, where two squares overlap, the corner wins.
  * **Directional Cursors**: `↕` for Top/Bottom, `↔` for Left/Right; corners show diagonal arrows on macOS 15 and later (a crosshair on macOS 14).
  * **Smart Anchor Pinning**: Dragging any handle resizes the node while the opposite edge or corner stays exactly where it was. This holds for plain nodes, text notes and boxes at every nesting level; a box around the node grows if the node needs more room.
  * **Boxes stop at their contents**: dragging a box's handle inward stops where its children (plus margin and header) begin; the opposite edges do not move.
  * **Minimum Boundary Clamping**: Sizing is clamped to safe minimums (50×30 for concepts and notes, 120×80 for boxes) to prevent card inversion.
* **Vector 2: Dimensions & Sizing Inspector Panel**:
  * Select any node and open the Inspector (`Cmd + I`).
  * **Direct Numerical Inputs**: Type exact points for **Width** and **Height**.
  * **One-Click Presets**: Quickly toggle between **Compact (100×40)**, **Standard (150×60)**, and **Wide (220×60)**.
  * **Auto-Fit to Text Button**: Instantly calculates optimal dimensions based on label character length and font size, eliminating wasted empty space.
* **Vector 3: Size Submenu in Context Menu**:
  * Right-click any concept node or container on the canvas.
  * Choose **Size** -> select from **Auto-Fit to Text**, **Compact**, **Standard**, **Wide**, **Large Card**, or **Container Size**.

### 3.3b Features from the original Tufts VUE
* **Link or file on a node**: type a web address or choose a file in the Inspector (*Link or File*). A blue link badge appears on the node; click it to open. Right-click > *Open Link* / *Remove Link*. Links in imported `.vue` maps are kept.
* **Arrange menu**: Align left / right / top / bottom (`Option + Cmd + arrows`), align centers, distribute horizontally / vertically (3 or more nodes), Make Row (`Option + Cmd + 1`), Make Column (`Option + Cmd + 2`), Bring to Front (`Shift + Cmd + ]`), Send to Back (`Shift + Cmd + [`). Containers move with their contents; nested nodes stay inside their container.
* **Copy Style / Paste Style** (`Option + Cmd + C` / `Option + Cmd + V`): shape, colors, line width and font from one node onto the selection.
* **Find** (`Cmd + F`): searches labels, notes and links (ignores case and accents), selects every match and frames them. `Esc` closes the find bar.
* **Collapse / Expand All Containers** (`Cmd + K`), **Select All Nodes**, **Select All Links** (Edit menu).
* **Export Outline (Markdown)** (File menu): the map as an indented outline with notes, links and connections, readable by people and AI.
* **Sharp at every zoom**: the canvas and presentation draw text and lines at the zoomed size, so nothing blurs when zooming in or while zooming.

### 3.4 Universal Node Nesting & Tufts VUE Plain Palette
* **Authentic Tufts VUE Plain Palette & Automatic Contrast**:
  * Default new nodes embrace Tufts VUE's iconic clean, academic light styling: **Tufts Sky Blue (`#D5E3F8`)**, **Soft Green (`#A9CE97`)**, **Sage Leaf (`#D7F1CA`)**, **Tufts Sand Gold (`#F2AE45`)**, and **Yellow Note (`#FEF08A`)**.
  * **Perceived Luminance Math**: The engine computes ITU-R BT.709 perceived luminance ($Y = 0.2126R + 0.7152G + 0.0722B$) dynamically. Light pastel colors automatically use high-contrast dark text (`#1E293B`) and crisp slate strokes (`#475569`), while dark cards switch to pure white text (`#FFFFFF`) with 100% legibility.
* **Universal Nesting (Drop Any Node or Textbox into Any Other Node)**:
  * In classic Tufts VUE, `LWNode extends LWContainer`—meaning **every node has the innate capability to be a container**.
  * In LiteVUE, you don't need to manually create an empty container first. Simply drag any concept node, oval, diamond, or text note over *any other node*.
  * The hovered target node glows with a bright **green halo** to confirm drop readiness.
  * Releasing the mouse instantly docks the child, sets `isContainer = true`, and dynamically refits the container's bounding envelope with padding to encapsulate the child.
* **Nested Text Gets Smaller When You Drop It In**:
  * Dropping a node into a container puts its text at least one font level below the container's: M into M becomes S, one deeper XS, then 8 pt and 6 pt. Its own size is remembered, so dragging it back out restores it. Text notes follow the same rule.
  * After that, every font is independent: changing a container's font never changes the nodes inside it, and you can set any inner node to any level.
  * If you let a node go where it would overlap a box inside the same container, it moves just clear of that box on the side where you dropped it, and the container grows if it needs more room.
  * When you drag a node into a container, its box shrinks in proportion to its font (like Tufts VUE's 75% child scale); dragging it out restores the box. You can still resize any box freely afterwards.
  * A default M box holds 4 levels (14, 12, 10, 8, 6 pt). A container's own font never changes when you drop things into it; under a small box the levels simply stop at 6 pt.
  * A container is always wide enough for its title to sit on one line beside the item count and collapse button.
  * Up to **4 levels** can sit inside a top-level box. A drop that would go deeper turns the target **red**, is refused, and the node returns to where you picked it up. Grouping (`Cmd + G`) obeys the same limit.
* **Creating Explicit Containers (`Cmd + G` or Nest Tool)**:
  * Select multiple concepts and press `Cmd + G`. LiteVUE creates a container group enclosing all selected nodes.
* **Moving Containers & Hierarchies**:
  * A container's **header** (its title bar, or the note text of a text-note container) keeps the node's own color; the area below, where children sit, is a lighter tint. Drag the colored header to move the whole box with everything inside it.
  * Drag a child anywhere inside its box to rearrange it: it stays in that box, keeping its font and size. It changes box only when you release the mouse **outside** its box (into the box around it, onto another box, or onto empty canvas) or **over another node** (which nests it there).
  * **Fonts changed inside a box:** a size you set on a nested node becomes that node's own size. It changes nothing else and stays when you drag the node out. A node you never changed inside gets its original size back when dragged out.
* **Sub-Graph Collapsing & Expanding**:
  * Click the `[ - ]` button on any container header to collapse the sub-graph into a compact summary card (e.g., `[ 4 items ]`). External links dynamically re-route to the container boundary. Click `[ + ]` to expand it back to full size.

### 3.5 Presentation Pathways Mode
A pathway is the order in which you want to walk an audience through your map, like slides made from the map itself.

**Build the pathway**
* Select a concept or container and press **P** (or click **Add to Pathway (P)** at the bottom of the Inspector). A purple badge with its step number appears on it. Press **P** again on a selected step to take it out.
* Click empty canvas so nothing is selected: the Inspector shows the whole **Pathway** list. Use **˄ / ˅** to move a step up or down, **×** to remove it, **Clear** to remove all.
* Select a step's concept to write its **caption** ("Pathway Step N of M" box in the Inspector); the caption is shown under that step when presenting.

**Present**
* Click the blue **▶ Present** button on the toolbar (or press `Cmd + P`). With no pathway, LiteVUE walks the map in reading order.
* LiteVUE walks through your live map fullscreen, framing each concept with the concepts linked to it:
  * Press **Space**, **Right Arrow** or **Down Arrow** for the next step.
  * Press **Left Arrow** or **Up Arrow** to move backward.
  * Press **O** to see the whole map.
  * Press **Esc** to return to the interactive canvas.

### 3.6 Importing Legacy Tufts VUE Maps
* Click **Import** in the toolbar, choose **File -> Import Tufts VUE (.vue)...**, or double-click a `.vue` file and open it with LiteVUE.
* Select any existing Tufts VUE map file (such as `startup.vue`).
* LiteVUE reads the XML and recreates the nodes, positions, shapes, colors, links and attached web links. Save it with `Cmd + S` to keep it as a `.lvue` map (the original `.vue` file is never changed).

### 3.7 Export (PNG, Vector PDF, Markdown Outline)
* **PNG image (`Cmd + E`)**: the whole map at 2× resolution on a clean white background.
* **Vector PDF (`Shift + Cmd + E`)**: sharp at any size, with selectable text; good for papers, posters and slides.
* **Markdown outline (File ▸ Export Outline (Markdown)…)**: every concept, container, note and link as indented text, readable anywhere.
* Exports are copies to look at or share; to keep editing a map later, keep its `.lvue` file.

### 3.8 Autosave & Crash Recovery
* About 1.5 seconds after each change, LiteVUE copies your map to `~/Library/Application Support/LiteVUE/Autosave.lvue`. Your own `.lvue` file only changes when you save (`Cmd + S`).
* If the Mac loses power or LiteVUE quits before you saved, reopening LiteVUE brings the unsaved work back (still marked unsaved, so you decide whether to keep it).
* If you start LiteVUE by double-clicking a different map while unsaved work is waiting, that work is first kept as a separate file in `~/Library/Application Support/LiteVUE/Recovered/`, and LiteVUE tells you where it is. Open it with `Cmd + O` whenever you like.

### 3.9 Energy Use
* LiteVUE redraws only when something changes (a click, a key, a drag), so an open map that you are not touching uses almost no processor time.

---

## ⌨️ 4. Keyboard Shortcuts & Menu Reference

| Shortcut | Action | Menu Location |
| :--- | :--- | :--- |
| **`Cmd + N`** | Insert New Concept Node (with auto-focus) | Insert -> New Concept Node / Toolbar |
| **`Double-Click Node`** | In-Place Text Edit Node Label | Direct Canvas Interaction |
| **`Return` / `Enter`** | Edit Label of Selected Node | Direct Keyboard Interaction |
| **`Shift + Cmd + N`** | New Concept Map Document | File -> New Concept Map |
| **`Cmd + O`** | Open Concept Map (`.lvue`, `.vue`) | File -> Open Concept Map... |
| **`Cmd + S`** | Save Concept Map (`.lvue`) | File -> Save Concept Map |
| **`Shift + Cmd + S`** | Save Concept Map As... | File -> Save Concept Map As... |
| **`Cmd + E`** | Export as High-Res Retina PNG | File -> Export as PNG Image... |
| **`Shift + Cmd + E`** | Export as Vector PDF | File -> Export as Vector PDF... |
| **`Cmd + I`** | Toggle Inspector Sidebar | View -> Toggle Inspector Sidebar |
| **`Double-Click Canvas`** | Create Concept Node at Mouse Position | Canvas Direct Interaction |
| **`2-Finger Drag`** | Pan Infinite Canvas | Trackpad Gestures |
| **`Cmd + Scroll`** | Fluid Zoom In / Out | Trackpad / Mouse Scroll |
| **`Cmd + W`** | Close Window | File -> Close Window |
| **`Cmd + Q`** | Quit LiteVUE | LiteVUE -> Quit LiteVUE |
| **`Cmd + Z`** | Undo Canvas Operation | Edit -> Undo |
| **`Shift + Cmd + Z`** | Redo Canvas Operation | Edit -> Redo |
| **`Cmd + A`** | Select All Nodes & Links | Edit -> Select All |
| **`Cmd + D`** | Duplicate Selected Concepts | Edit -> Duplicate Selection |
| **`Cmd + G`** | Group Selected into Container | Edit -> Group into Container |
| **`Shift + Cmd + G`** | Ungroup / Undock Container | Edit -> Ungroup Container |
| **`Backspace` / `Del`** | Delete Selection (Guarded during text edit) | Edit -> Delete Selection |
| **`Arrow Keys (↑↓←→)`** | Nudge Selected Concepts by 2pt (10pt with `Shift`) | Canvas Interaction |
| **`Cmd + P`** | Fullscreen Presentation Pathways | View -> Present Fullscreen Pathways |
| **`Cmd + =`** / **`Cmd + +`** | Zoom In (+15%) | View -> Zoom In |
| **`Cmd + -`** | Zoom Out (-15%) | View -> Zoom Out |
| **`Cmd + 0`** | Reset Zoom to 100% | View -> Actual Size (100%) |
| **`Cmd + 1`** | Fit the Whole Map in the Window | View -> Fit to Screen |
| **`Cmd + M`** | Minimize the Window | Window -> Minimize |
| **`V`** | Select Tool | Tools -> Select Tool (Toolbar) |
| **`N`** | Node Tool | Tools -> Node Tool (Toolbar) |
| **`L`** | Curved Link Tool | Tools -> Curved Link Tool (Toolbar) |
| **`T`** | Text Annotation Tool (Click to place & type) | Tools -> Text Annotation Tool (Toolbar) |
| **`G`** | Nesting Tool | Tools -> Nest / Container Tool (Toolbar) |
| **`H`** | Hand Pan Tool | Tools -> Pan Hand Tool (Toolbar) |
| **`P`** | Add or Remove Selection from Pathway | Canvas |
| **`Cmd + ]`** / **`Cmd + [`** | Bigger / Smaller Font Level | Edit -> Bigger / Smaller Font Level |
| **`Space` / `→` / `↓`** | Next Step (Presentation Mode) | Fullscreen |
| **`←` / `↑`** | Previous Step (Presentation Mode) | Fullscreen |
| **`O`** | Whole-Map Overview (Presentation Mode) | Fullscreen |
| **`Esc`** | Finish/Cancel Edit / Deselect / Exit Presentation | Fullscreen / Modal / Canvas |
| **`Cmd + ?`** / **`F1`** | Open In-App Quick Manual | Help -> LiteVUE Quick Manual |


---

## ⚡ 5. Performance & Efficiency Profile

| Fact (measured 2026-11-29, version 1.0.0) | LiteVUE |
| :--- | :--- |
| **Runs on** | macOS 14 Sonoma or later; Apple Silicon and Intel (one universal app) |
| **Download** | ≈2.3 MB zip; ≈9 MB installed |
| **Needs** | Nothing else: no Java, no internet connection, no account |
| **File format** | `.lvue` = plain JSON text; opens Tufts VUE `.vue` maps |
| **Export** | PNG (2×), vector PDF, Markdown outline |
| **Autosave** | Crash-recovery copy about 1.5 s after each change |
| **Help** | In-app Quick Manual (`Cmd + ?`) and this guide (Help menu) |
| **Privacy** | No network access, no data collection |

Tufts VUE comparison figures from earlier drafts were removed because they had not been measured.
