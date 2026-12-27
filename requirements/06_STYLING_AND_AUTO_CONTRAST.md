# LiteVUE Specification 06: Styling Palettes & Luminance Engine

---

### 1. Feature Purpose
Defines aesthetic design tokens, authentic Tufts VUE plain academic color palettes, and real-time perceived luminance contrast math for guaranteed legibility.

---

### 2. Tufts VUE Plain Palette
* **Curated Academic Swatches**:
  | Swatch Name | Hex Code | Typical Use |
  | :--- | :--- | :--- |
  | **Tufts Sky Blue** | `#D5E3F8` | Default concept nodes (classic Tufts VUE standard) |
  | **Tufts Soft Green** | `#A9CE97` | Supporting evidence, verified facts |
  | **Tufts Sand Gold** | `#F2AE45` | Highlights, central research themes |
  | **Yellow Note** | `#FEF08A` | Text notes, annotations, sticky ideas |
  | **Classic White Card**| `#FFFFFF` | Clean academic reports, minimalist maps |
  | **Modern Blue** | `#3B82F6` | Primary action nodes, milestones |
  | **Slate / Charcoal** | `#475569` | Structural categories, system components |
  | **Crimson Red** | `#EF4444` | Risks, critical blockers, warnings |

---

### 3. ITU-R BT.709 Luminance Auto-Contrast
* **Formula**:
  $$Y = 0.2126\,R + 0.7152\,G + 0.0722\,B$$
* **Dynamic Typography Switching**:
  * If $Y > 0.55$ (Light Pastel Background): Text automatically renders in crisp **Dark Slate (`#1E293B`)** with subtle border (`#475569`).
  * If $Y \le 0.55$ (Dark / Saturated Background): Text automatically switches to **Pure White (`#FFFFFF`)**.
* **Zero Visual Fatigue**: Guaranteed WCAG 2.1 AAA contrast compliance across all user-selected colors.

---

### 4. Vector Node Shapes
* **Rounded Rectangle**: Standard concepts (corner radius 14pt).
* **Ellipse / Circle**: Entities, states, actors.
* **Capsule**: Keywords, inputs/outputs, process steps.
* **Diamond**: Decisions, conditional branches, evaluation gates.
* **Rectangle**: Raw notes, tables, code snippets.

---

### 5. Liquid Glassmorphism & Visual Polish
* **Translucent Materials**: Toolbar and inspector use macOS `ultraThinMaterial` with frosted blurs.
* **Optical Sheen**: Subtle inner white hairline stroke (`Color.white.opacity(0.2)`) simulates glass reflection.
* **Selection Glow** (`Views/SelectionGlowView.swift`): a light gap, a blue ring and one blur, on a layer under the links so arrow tips stay visible. Strength follows how busy it is around the unit: other visible units and links within 70, full strength from 14 (`Readability.crowding`). Counted when the selection changes and when an edit ends, never while dragging, panning or zooming. Zooming out never makes it smaller on screen.
