# Special Design Exploration: AI-Generated Interaction & Dual-Layer .lvue Protocol

- **Status**: Draft & Discussion Only (Special User Request — Do NOT Implement In Code Yet)
- **Target Version**: LiteVUE Future / v2.0
- **Scope**: Dual-Layer `.lvue` Document Format, AI-Agent Generation Workflow, Intelligent Import Confirmation Sheet, Automated Layout Synthesis, and Round-Trip Fidelity.

---

## 1. Vision & Problem Statement

### 1.1 The Goal
LiteVUE is designed to be the premier native macOS visual understanding environment for humans and AI agents alike. Concept maps and context visualizations are the most information-dense medium for communicating complex software architectures, cognitive workflows, and domain models.

### 1.2 The Failure of Existing Paradigms
Current diagramming and concept mapping solutions suffer from a fundamental dichotomy:
1. **The Mermaid Limitation**:
   - *Strengths*: Highly adopted, pure text DSL (`A --> B`), high zero-shot generation success from LLMs.
   - *Fatal Flaws*:
     - **Zero Spatial Stability**: Every single edit triggers a re-run of Dagre/Elk layout engines, randomly jumping nodes across the screen and destroying human spatial memory.
     - **Lack of Rich Hierarchy**: `subgraph` syntax cannot express true interactive nesting, collapsed badges (`*N`), or drag-and-drop docking.
     - **Aesthetic Poverty**: Lacks macOS native typography, Apple Notes hierarchy, ITU-R auto-contrast palettes, and smooth Bézier curve manipulation.
2. **The Raw JSON / Binary Limitation**:
   - *Strengths*: Preserves exact $(x, y, w, h)$ coordinates, colors, and curve offsets.
   - *Fatal Flaws*:
     - Unreadable by humans without dedicated software.
     - LLMs struggle to generate valid 2D coordinates, bounding boxes, non-overlapping layouts, and UUID cross-references.
     - Git diffs are noisy and uninformative.

### 1.3 The LiteVUE Solution: The Dual-Layer Protocol
LiteVUE decouples **Semantic Topology** from **Spatial Geometry**:
- **Layer 1 (Top)**: Human & AI Semantic DSL (pure Markdown/text, readable by anyone in VS Code, GitHub, or terminal; zero coordinates required).
- **Layer 2 (Bottom)**: Visual Layout Metadata (`<!-- @litevue:visual-metadata ... -->`), preserving pixel-accurate coordinates, handle dimensions, colors, and curvature offsets when saved from LiteVUE.

---

## 2. The Dual-Layer Document Format Specification

A `.lvue` document is a valid UTF-8 Markdown file adhering to the following structure:

```markdown
---
format: litevue/v2
title: "Agentic Reasoning Architecture"
author: "Antigravity Agent"
date: 2026-10-17
---

# Concepts
[user: User Request] (shape: capsule, fill: #D5E3F8)
[agent: AI Orchestrator] (shape: roundedRect, fill: #FEF08A)
[memory: Vector Memory] (shape: diamond, fill: #DCFCE7)

# Notes
note [n1: Architectural Invariant] {
  # Invariant Rules
  • Shift+Enter for newlines
  • 2 words per concept node
  • At least 7 words in text notes
}

# Containers
container [engine: Cognitive Engine] {
  [planner: Task Planner]
  [verifier: Truth Gate]
  planner -> verifier : "propose & verify"
}

# Connections
user -> agent : "prompts"
agent -> engine : "dispatch"
verifier -> memory : "query"

<!-- @litevue:visual-metadata
{
  "version": "2.0",
  "zoom": 1.0,
  "pan": { "x": 0, "y": 0 },
  "nodes": {
    "user": { "x": 100, "y": 140, "w": 115, "h": 44 },
    "agent": { "x": 280, "y": 140, "w": 130, "h": 44 },
    "engine": { "x": 480, "y": 80, "w": 280, "h": 160 },
    "planner": { "x": 500, "y": 130, "w": 115, "h": 44 },
    "verifier": { "x": 630, "y": 130, "w": 115, "h": 44 },
    "memory": { "x": 820, "y": 135, "w": 120, "h": 50 },
    "n1": { "x": 480, "y": 280, "w": 220, "h": 85 }
  },
  "links": {
    "user->agent": { "curvature": 0 },
    "agent->engine": { "curvature": 0 },
    "verifier->memory": { "curvature": 25 }
  }
}
-->
```

### 2.1 Grammar & Syntax Rules
1. **Node Declarations**:
   - `[id: Label]` declares a concept node with semantic identifier `id` and display label `Label`.
   - Modifiers in parentheses: `(shape: <shape>, fill: <hex>, text: <hex>)`.
2. **Containers**:
   - `container [id: Label] { ... }` encloses child concepts.
   - Children declared inside the curly braces `{}` are automatically docked into the container hierarchy.
3. **Notes (Text Blocks)**:
   - `note [id: Title] { ... }` declares a multiline markdown note block supporting Apple Notes formatting (`# `, `## `, `• `, `1. `).
4. **Connections (Links)**:
   - `sourceID -> targetID : "Label"` creates a directed link.
   - `sourceID <-> targetID : "Label"` creates a bidirectional link.
   - `sourceID -- targetID : "Label"` creates an undirected link.

---

## 3. The AI-Agent Generation Workflow

When an AI agent (Gemini, Claude, GPT) is tasked with explaining a codebase, architecture, or plan, it emits a `.lvue` codeblock:

### 3.1 Prompting Directive for AI Agents
AI agents are instructed to follow this minimal prompt:
> *"When creating a concept map, output valid LiteVUE v2 Markdown syntax. Group related components into `container [...] { ... }`. Connect nodes with `->`. Do NOT generate pixel coordinates or `@litevue:visual-metadata`; LiteVUE will synthesize layout automatically."*

### 3.2 Zero-Shot Generation Resilience
Because the grammar requires zero coordinates, LLM generation success rate is $> 99\%$, eliminating coordinate arithmetic hallucination.

---

## 4. Intelligent Import & Layout Confirmation Modal

When a user opens a `.lvue` file in LiteVUE, the parser checks whether `@litevue:visual-metadata` exists:
1. **If Metadata Exists**: LiteVUE renders the exact visual coordinates immediately.
2. **If Metadata Is Missing (AI-Generated File)**: LiteVUE displays a native macOS confirmation sheet:

```
┌──────────────────────────────────────────────────────────────────┐
│  ✨ AI-Generated Concept Map Detected                            │
│                                                                  │
│  "System Architecture" contains 7 concepts, 2 containers,        │
│  and 5 connections without saved visual layout coordinates.      │
│                                                                  │
│  Choose an automatic layout strategy:                            │
│                                                                  │
│  ◉ Hierarchical Flow (Recommended)                               │
│    Arranges concepts in balanced left-to-right processing tiers. │
│                                                                  │
│  ○ Balanced Grid                                                 │
│    Packs concepts into neat rows and columns inside containers.  │
│                                                                  │
│  ○ Radial Mindmap                                                │
│    Radiates concept branches outward from central core concepts. │
│                                                                  │
│  [x] Remember choice for future AI imports                       │
│                                                                  │
│            [ Cancel ]           [ Auto-Generate Layout ] (Enter) │
└──────────────────────────────────────────────────────────────────┘
```

### 4.1 Layout Synthesis Pipeline
1. **Hierarchical Topological Sort**:
   Sorts nodes into depth ranks using Kahn's algorithm / Sugiyama layered layout.
2. **Container Auto-Fit & Enclosure**:
   For every `container`, LiteVUE organizes child concepts inside the container domain below the header (`y >= parent.y + headerHeight + padding`) and invokes `tightFitContainerBounds`.
3. **Edge Bundle Non-Overlapping Routing**:
   Invokes `GeometryMath.rebalanceLinkBundle` for all connected pairs, distributing back-and-forth links into symmetric lanes.
4. **Isotropic Fit-to-Screen**:
   Calls `zoomToFit()` so the generated map is framed within the MacBook viewport.

---

## 5. Round-Trip Persistence & Git Invariants

1. **Non-Destructive Saving**:
   When the user edits node text, moves cards, or curves links in LiteVUE and presses `⌘S`:
   - LiteVUE updates the semantic DSL labels in Layer 1.
   - LiteVUE serializes the updated coordinates into the `visual-metadata` block in Layer 2.
   - User comments and structural whitespace in Layer 1 are preserved.
2. **Clean Git Diffs**:
   Renaming a concept changes only 1 line in Layer 1 (`[api: New API Title]`). Moving a concept changes only 1 line in Layer 2 (`"api": { "x": 140, ... }`).
3. **Full Backward Compatibility**:
   LiteVUE transparently detects and loads legacy JSON `.lvue` documents, with a one-click "Export as Modern LiteVUE Markdown" option.
