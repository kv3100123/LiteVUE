# LiteVUE: Unified Requirements & Architectural Specifications
## Master Index & Feature Directory

---

### 1. Executive Summary
* **Product**: LiteVUE — Native macOS Concept Mapping & Knowledge Visualization.
* **Mission**: High-speed, modern replacement for legacy Java Tufts VUE (`VUE2`).
* **Runtime**: Pure Swift 6 + SwiftUI / AppKit. Zero JVM, zero external dependencies.
* **Binary**: Universal Mach-O (arm64 + x86_64), macOS 14+, ≈2.3 MB zip. Ad-hoc signed until Developer ID notarization (see `publication/`).
* **State**: 940 / 940 verification checks passing across 56 domains, plus the UI harness (`LiteVUE/Tests/UIHarness/`, real canvas + mouse events + screenshots) (2026-11-30).

---

### 2. Specification Directory

| Spec Document | Core Domain | Key Capabilities in Short Words |
| :--- | :--- | :--- |
| **[01_SYSTEM_ARCHITECTURE_AND_MATH.md](../requirements/01_SYSTEM_ARCHITECTURE_AND_MATH.md)** | Macro System & Geometry Math | System diagram, cubic Bézier splines, 360° Golden Ratio label math ($t \in [0.382, 0.618]$, $\Phi = 1.618$), perimeter ray-casting, coordinate frames, cycle detection, dynamic area-based zoom bounds math, Codable schemas (including text notes). |
| **[02_CANVAS_AND_SELECTION.md](../requirements/02_CANVAS_AND_SELECTION.md)** | Canvas & Universal Selection | Universal Tool `V`, select/edit all elements, marquee box on canvas & container shelves, `⇧ + Drag` force marquee, Option-drag cloning (`⌥ + Drag`), centered zoom, hover hint card, status pill (`⌥-drag Clone • ⇧-drag Marquee`). |
| **[03_NODES_AND_8_HANDLE_SIZING.md](../requirements/03_NODES_AND_8_HANDLE_SIZING.md)** | Sizing & 8-Handle Engine | 8 handles, directional cursors, anchor pinning, click & drag creation, shifted presets (Compact 85x34, Standard default 115x44, Wide 160x56), 7-word note default (160x50), fixed typing width invariance & auto-wrap length addition. |
| **[04_LINKS_AND_CURVED_SPLINES.md](../requirements/04_LINKS_AND_CURVED_SPLINES.md)** | Links & Relationship Engine | Cubic Bézier splines, canonical bundle lane routing, 360° Golden Ratio label positioning, 50% translucent apex handle, multi-line auto-expanding Link Inspector, Euclidean hit-testing. |
| **[05_CONTAINERS_AND_NESTING.md](../requirements/05_CONTAINERS_AND_NESTING.md)** | Hierarchical Nesting | Universal drop-to-dock, mouse-driven drop targeting with depth precedence & 8pt margin, 0.65 semi-transparent drag feedback, hairline divider affordance parity (0.75pt line), decoupled shelf drag vs header drag, domain enclosure & jump, associate nested translation, 12pt margins, content squeeze protection (`minimumContentBounds`), `[-]`/`[+]` sub-graph collapse (`*N` badge), grouping (`Cmd+G`). |
| **[06_STYLING_AND_AUTO_CONTRAST.md](../requirements/06_STYLING_AND_AUTO_CONTRAST.md)** | Aesthetics & Auto-Contrast | Tufts VUE plain pastel palette, ITU-R BT.709 auto-contrast, 5 node shapes, liquid glassmorphism. |
| **[07_PRESENTATION_AND_IO.md](../requirements/07_PRESENTATION_AND_IO.md)** | Pathways, Import & Export | Fullscreen presentation mode, legacy `.vue` XML map importer, 2x Retina PNG, Vector PDF (paper white `#FAFAFC`, right-side up font glyphs, multi-line wrapped text, curve bounds, hairline container dividers), debounced autosave. |
| **[08_VERIFICATION_MATRIX.md](../requirements/08_VERIFICATION_MATRIX.md)** | Quality Assurance & Benchmarks | 940-check verification suite across 56 domains, UI harness (resize/move at every level and zoom, hit maps), performance comparisons, and non-negotiable architectural invariants. |

### Special Design Explorations (Pre-Implementation / Under Discussion)
* **[SPECIAL_ARCHIVE_COPIES_ON_SAVE_DESIGN.md](SPECIAL_ARCHIVE_COPIES_ON_SAVE_DESIGN.md)**: Owner idea (2026-11-29) to write SVG/PNG/PDF beside each save; analysis, autosave options and the recommended format-versioning approach. *Awaiting owner decision (D6).*
* **[SPECIAL_VUE_FEATURE_PARITY.md](SPECIAL_VUE_FEATURE_PARITY.md)**: Which Tufts VUE features LiteVUE inherits (Phase 36).
* **[SPECIAL_NESTED_SCALE_AND_SIZE_LEVELS_DESIGN.md](SPECIAL_NESTED_SCALE_AND_SIZE_LEVELS_DESIGN.md)**: Depth-scaled nesting and font levels (Phase 33).
* Release, signing and sharing material lives outside this folder in **[../publication/](../publication/README.md)**.
* **[SPECIAL_AI_INTERACTION_AND_LVUE_DESIGN.md](../requirements/SPECIAL_AI_INTERACTION_AND_LVUE_DESIGN.md)**: AI-Generated Interaction & Dual-Layer `.lvue` Protocol (Markdown/DSL semantic topology, visual metadata layout layer, LLM prompting grammar, AI import confirmation sheet, and automatic layout synthesis). *Special Request — Design Only, No Implementation.*

---

### 3. Core Architectural Invariants
* **PARITY-01**: 100% functional parity with Tufts VUE core concept mapping workflows.
* **PERF-01**: 120fps ProMotion display synchronization; 0.0% CPU when canvas is idle.
* **SAFETY-01**: Zero crash guarantee (guarded divisions, bounded memory, cycle-free trees).
* **ISOLATION-01**: Full gesture isolation (resize handles never preempted by parent body drag).
* **SINGLE-DIR-01**: All technical, mathematical, and user specifications are consolidated within this single `requirements/` directory.
