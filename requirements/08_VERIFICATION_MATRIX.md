# LiteVUE Specification 08: Verification Matrix & Quality Gates

---

### 1. Physical Verification Matrix (1,270 / 1,270 Checks Passing, 2026-12-27)

The verification harness (`./LiteVUE/compile_tests.sh`) runs 1,270 assertions across 74 domains (domains 51–74 are listed in the suite itself; 56 = resize handles at every level, double-click rule; 59–63 = map language, saved round trip, Mermaid, auto-layout, looks and command line; 64–66 = closed boxes and link highlight, updating a map from text, overview and crowding). The UI harness (below) covers the Views layer, which this suite does not compile:

| # | Test Domain | Verified Invariant | Status |
| :---: | :--- | :--- | :---: |
| **01** | Geometry & Splines | Endpoints, curvature midpoint deflection, arc length integration | **PASS** |
| **02** | Perimeter Ray-Casting | Liang-Barsky box, ellipse, and diamond boundary exit points | **PASS** |
| **03** | JSON Serialization | Bidirectional JSON roundtrip encoding and decoding | **PASS** |
| **04** | Containment Hierarchy | Reparenting, coordinate propagation, translation, cycle rejection | **PASS** |
| **05** | Legacy VUE Importer | XML parser extracts 22 nodes, 9 links, styles, and shapes | **PASS** |
| **06** | PNG Raster Export | Hardware-rendered 2x Retina PNG with valid 0x89PNG header | **PASS** |
| **07** | Vector PDF Export | Direct CoreGraphics PDF streaming with valid %PDF signature | **PASS** |
| **08** | Offline User Guide | Bundled `USER_GUIDE.md` verified inside app bundle resources | **PASS** |
| **09** | Keyboard Shortcuts | Select all (`Cmd+A`), duplicate (`Cmd+D`), nudge, ungroup, zoom | **PASS** |
| **10** | Presentation Mode | Pathway authoring, step resolution, camera framing, emphasis (Domain 50) | **PASS** |
| **11** | Multiline Label Editing | `Return` newlines, `Cmd+Return` commit, auto-expanding node height | **PASS** |
| **12** | 1:1 Cursor Tracking | Absolute delta caching, zero accumulated pointer drift | **PASS** |
| **13** | Canvas-Drop Creation | Canvas release creates node and connects link in combo mode | **PASS** |
| **14** | Link Direction Cycling | Target $\to$ Both $\to$ None $\to$ Source arrow state cycling | **PASS** |
| **15** | Context Menu Modifiers | Node shape, fill color, font size, link width, and stroke color | **PASS** |
| **16** | Plain Palette Contrast | ITU-R BT.709 luminance auto-contrast switching | **PASS** |
| **17** | Link Euclidean Hit-Test | Orthogonal distance calculation isolates non-interfering links | **PASS** |
| **18** | 8-Handle Resizing | 8 handles, anchor pinning, minimum dimension clamping, auto-fit | **PASS** |
| **19** | Container Deletion | Deletion undocks children unless all children are selected | **PASS** |
| **20** | Square Node Creation | 1:1 aspect ratio square creation via Selection Tool | **PASS** |
| **21** | Subtree Duplication | Deep cloning of container hierarchies with tree invariants | **PASS** |
| **22** | Single-Step Undo | Interaction transactions roll back continuous drag in 1 step | **PASS** |
| **23** | Collapse Semantics | 48pt collapsed card, hidden children isolation, link re-routing | **PASS** |
| **24** | Shape Switching | Sharp rectangle, ellipse, diamond, capsule, rounded rect | **PASS** |
| **25** | 5 Core Tools & Hints | 5 tools (V, N, L, T, H), container toggle, drag-sizing, hover hint card | **PASS** |
| **26** | Area-Based Zoom Bounds | Min zoom 100% when area < 25%, dynamic bounds, scale clamping | **PASS** |
| **27** | Centered Zoom & Cmd-Drag | Viewport-centered scaling, cursor-anchored zoom, Option-drag cloning & single-step undo | **PASS** |
| **28** | Domain Enclosure & Nesting | Full container domain enclosure, 20% reduced padding, associate nested node translation, sibling container exclusion | **PASS** |
| **29** | Fit Screen & Multi-Node Shortcuts | Fit to screen (⌘1/⌘9/F) for massive diagrams, multi-node batch auto-fit (⇧F/⇧⌘F), multi-node/container auto-layout (⇧A/⇧⌘L) | **PASS** |
| **30** | Layout Convergence & Hover Delay | Multi-iteration bounded auto-layout convergence (max 5 iterations, 0.5pt equilibrium), lockstep nested child translation, 0.5s hover delay | **PASS** |
| **31** | Text Notes & Formatting | Concept vs text note distinction (14pt vs 11pt, 1.0pt vs 0.75pt stroke), real-time live typing sync without undo pollution, Apple Notes formatting triggers (#, ##, •, 1.), right-side formatting toolbar, 50% translucent hover card, resilient shortcut interception & empty selection fallback | **PASS** |
| **32** | Cursor-Targeted Formatting | Formatting targeting active cursor line, prefix stripping, atomic single-transaction undo | **PASS** |
| **33** | Proportional Zoom & Container Layout | Isotropic scale effect, viewport-aware zoomToFit, container-only auto-layout with stationary standalone concepts | **PASS** |
| **34** | Edge Bundle Multi-Link Routing | Canonical axis ordering, alternating lane offsets ($\pm 36\,\text{pt}$), reverse-normal parity, 0-overlap back-and-forth links | **PASS** |
| **35** | Presets, Squeeze Protection & PDF | 2-word concept ($115 \times 44$), 7-word note ($160 \times 50$), `minimumContentBounds` protection, multi-line vector PDF (%PDF- header) | **PASS** |
| **36** | Text Block Width Invariance | 160pt note width invariance while typing, dynamic length expansion (`calculateWrappedTextHeight`), column-preserving Auto-Fit | **PASS** |
| **37** | 360° Golden Ratio Link Labels | $t \in [0.382, 0.618]$ bounded by $\Phi \approx 1.618$, $>30\,\text{pt}$ apex dot separation, 360° rotational invariance, Euclidean hit-testing | **PASS** |
| **38** | Text Note Container Conversion | Memo card header preservation, collapsed doc pill, multi-line content height, bounds refit | **PASS** |
| **39** | Two-Type Container Dividers | Hairline divider rendering, type A compact header vs type B full card, export parity | **PASS** |
| **40** | Multi-Link Envelope & Deletion | Apex offset hit-testing envelope, non-interference, link deletion & undo | **PASS** |
| **41** | Solid Container & Child Integrity | 0.95 collapsed opacity vs 0.18 expanded, child visibility sync, hierarchy translation | **PASS** |
| **42** | ExportEngine PDF Accuracy | Vector PDF stream integrity, dual-container export, page margin enclosure | **PASS** |
| **43** | Layer Stack & Strict Enclosure | 3-layer rendering (containers $\to$ links $\to$ nodes), strict marquee enclosure, native fullscreen | **PASS** |
| **44** | Pan Smoothness & Layer Caching | Invariant render layer caching, 120fps pan tracking without layer rebuilds, collapse sync | **PASS** |
| **45** | Multi-Node Drag Undocking | Multi-child drag-out undocking, hover drop exclusion, parent container bounds invariance | **PASS** |
| **46** | Gesture Decoupling & Arbitration | Container header dragging, child priority over container, empty interior marquee enablement | **PASS** |
| **47** | Universal Recursive Nesting | Mouse-driven drop targeting (8pt margin), innermost depth dominance, 0.65 drag opacity | **PASS** |
| **48** | Container Dividers & Shelf Marquee | Unpadded text measurement, divider Y placement, text note shelf marquee, concept hairline divider | **PASS** |
| **56** | Resize Handles at Every Level | ±9 screen-pt hit square at 3 zooms, corner-wins overlap, double-click rule, every handle on a leaf at depth 0–3, box shrink keeps opposite edges, nearest-side push off a sibling box | **PASS** |
| **70** | Arrow Distance | 16 arrows at one unit, all outlines, order kept, hand-shaped curves fixed, no jumps, drag equals full rebuild | **PASS** |
| **71** | Better Ways | Around units, bows, titles, same map same way, files, handle keeps the form, new links | **PASS** |
| **72** | Settling After a Move | Only on release, one undo step, other lines untouched, whole boxes, arrow keys | **PASS** |
| **73** | Hidden Parts & Speed | Same curve, edges, overlapping units, dark units, export; 400 units with 1,200 lines | **PASS** |
| **74** | Tangled Maps Fit the Screen | Seven and twelve boxes nearly all linked, closed and open: screen shape, no overlap, links clear, same drawing; ordered maps keep their order | **PASS** |

#### UI Harness (`./LiteVUE/Tests/UIHarness/run_ui_harness.sh [label]`, ≈9 min)
Real `CanvasView` in an off-screen window, driven by synthetic press/drag/release events dispatched the way `NSWindow` does; model checks after every gesture; screenshots and hit maps in `LiteVUE/build/ui-harness/<label>/`. Never launches the app; autosave is redirected (`CanvasViewModel.autosaveDirectoryOverride`).
* **Matrix**: 17 scenarios (concept in 5 shapes, text note, concept box, note box; depth 0–3, inside concept and note boxes) × 8 handles × grab at center / 6 pt outside / 5 pt inside × zoom 0.6 / 1.0 / 1.6; inward shrink at 100 %; move in place with fine mouse steps; moves between levels (L2→L1, L1→L0, L0→nested box, box inside box); double-click guard and label double-click editing.
* **Hit maps**: probes every 2 pt within ±14 pt of the TL/TR/BR corners of a concept, a note, a box and a depth-2 concept. Pass = all ±8 pt probes resize with that handle, none ≥ 12 pt away do, and the resize-cursor square (`resizeHandle(at:)`) equals the press square.
* **Limit**: hover cannot be simulated off-screen, so the cursor is checked against the model square it is set from, not by reading the live cursor.

---

### 2. Efficiency Benchmark Comparison

| Metric | Legacy Tufts VUE (Java Swing) | LiteVUE Native (Swift 6 / Metal) | Improvement Factor |
| :--- | :--- | :--- | :--- |
| **Architecture** | Java Bytecode (JVM / Rosetta) | **Native universal Mach-O (arm64 + x86_64)** | Direct Silicon Execution |
| **Cold Startup Time** | ~4,200 ms | **< 40 ms** | **105x Faster** |
| **Idle Memory (RSS)** | ~790 MB RAM | **~24 MB RAM** | **33x Smaller Footprint** |
| **Display Framerate** | 30–60 fps (Software AWT Blit) | **120 fps ProMotion** (Metal / CoreGraphics) | Fluid hardware sync |
| **App Bundle Size** | ~100 MB+ (bundled JRE) | **≈9 MB universal** (≈2.3 MB zip) | **≈10× smaller package** |
| **Vector Export** | Limited SVG/Raster | **High-Res Retina PNG + Vector PDF** | Full Publication Ready |
| **External Dependencies**| OpenJDK 21, Ant, JRE | **Zero** (Pure macOS system frameworks) | Self-contained |
