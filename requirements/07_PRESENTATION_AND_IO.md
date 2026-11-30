# LiteVUE Specification 07: Presentation, Import & Export Engine

---

### 1. Feature Purpose
Provides presentation pathway slide walkthroughs, 100% lossless Tufts VUE legacy map importing, high-resolution raster/vector exporting, and crash-resilient autosave.

---

### 2. Presentation Pathways Mode (`Cmd + P`)
* **Trigger**: Click **Present** on toolbar or press `Cmd + P`.
* **Authoring**:
  * Press `P`, use the node context menu, or use the Inspector to add or remove the selection. A multi-selection joins in reading order.
  * A node holds one place in a pathway, so its step number is unambiguous. Purple badges on the canvas show step numbers.
  * Selecting a step's node shows its caption field and reorder controls; with nothing selected the Inspector lists the whole pathway.
  * Without an authored pathway, Present walks all visible nodes in reading order.
* **Experience**:
  * Fullscreen walkthrough of the live map, with links, not separate slides.
  * The camera animates to frame each step with its linked neighbors, leaving neighbors out if including them would drop the scale below 0.5.
  * The current node is haloed, neighbors stay readable, and the rest of the map dims.
  * A caption shows the step title and its notes (step caption, else node notes, else the rest of a text note).
  * A step whose node is inside a collapsed container shows that container.
  * The presentation has its own camera and never edits: exiting restores the document and viewport untouched.
* **Navigation Controls**:
  * `Space` / `Right Arrow` / `Down Arrow`: Next step.
  * `Left Arrow` / `Up Arrow`: Previous step.
  * `O`: Toggle the whole-map overview.
  * `Esc`: Exit presentation mode back to interactive canvas.
* **Legacy pathways**: `.vue` pathways import in both file formats, with notes. Stops on links or images are left out, because LiteVUE pathways stop on nodes and images are not imported.

---

### 3. Tufts VUE Legacy Importer (`.vue`)
* **Supported Formats**: Classic XML-based Tufts VUE `.vue` files (e.g. `startup.vue`).
* **Parser Robustness**:
  * Automatically strips XML preamble comments and malformed headers.
  * Extracts nodes, IDs, coordinates, dimensions, label text, and shape mappings.
  * Reconstructs Bézier splines, arrow directions, and container hierarchies natively.
* **Parity**: Enables users to open 15+ years of legacy academic maps without JVM dependencies.

---

### 4. Hardware-Accelerated Export Engine
* **2x Retina PNG Export (`Cmd + E`)**:
  * Renders full canvas bounds to 2x pixel density.
  * Antialiased splines, typography, and optical sheens.
  * Ideal for web embeds, Keynote, and messaging.
* **Infinite-Resolution Vector PDF Export (`Shift + Cmd + E`)**:
  * Pure CoreGraphics vector rendering (`CGContext.beginPDFPage`).
  * Infinite scaling without pixelation, ideal for academic papers, print publication, and conference posters.
  * **Paper White Palette**: Renders crisp paper-white background (`#FAFAFC`) with subtle light dot grid (`#BFC7D6`) and optimal dark text contrast.
  * **Right-Side Up Glyphs & Transformed CTM**: Sets `NSGraphicsContext(cgContext: context, flipped: true)` to ensure AppKit font glyphs render right-side up.
  * **Multi-Line Wrapped Text Layout**: Uses `.usesLineFragmentOrigin` and `.usesFontLeading` with paragraph line breaking; renders Apple Notes formatting hierarchy and container headers without text truncation or clipping.
  * **Comprehensive Bounds Calculation**: Encompasses node boundaries, multiline wrapped heights, and curved Bézier control points so no graphical element is clipped at page margins.
  * **360° Golden Ratio Synchronized Labels**: Renders connector labels at identical Golden Ratio positions as the live canvas.
  * **Container Hairline Dividers**: Renders subtle 0.75pt hairline dividers for both Concept Containers and Text Note Containers, maintaining 100% visual parity with the live UI.

---

### 5. Continuous Autosave & Crash Recovery
* **Autosave Destination**: `~/Library/Application Support/LiteVUE/Autosave.lvue`
* **Debounce Engine**: Autosaves 1.5 seconds after user actions pause to prevent disk churn.
* **Instant Recovery**: Reopening LiteVUE restores the exact working map automatically.
