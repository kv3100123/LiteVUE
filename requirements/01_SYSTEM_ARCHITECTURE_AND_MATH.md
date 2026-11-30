# LiteVUE Specification 01: System Architecture & Mathematical Foundations

---

## 1. System Architecture Diagram

```
+---------------------------------------------------------------------------------------------------------+
|                                        LITEVUE NATIVE ARCHITECTURE                                      |
+---------------------------------------------------------------------------------------------------------+
|                                                                                                         |
|   +------------------------------------+             +----------------------------------------------+   |
|   |         Floating Toolbar           |             |           Formatting Inspector               |   |
|   |   [Select] [Node] [Link] [Text]    |             | [Shape] [FillColor] [Stroke] [Typography]    |   |
|   +------------------+-----------------+             +----------------------+-----------------------+   |
|                      |                                                      |                           |
|                      v                                                      v                           |
|   +-------------------------------------------------------------------------------------------------+   |
|   |                              CanvasViewModel (State & Undo/Redo Engine)                        |   |
|   |  - Selection Set          - Active Tool Dispatch        - Capped History Stack (<= 30 entries)  |   |
|   |  - Hovered Drop Target    - Viewport Transform (Zoom/Pan)                                       |   |
|   +------------------------------------+------------------------------------+-----------------------+   |
|                                        |                                    |                           |
|                                        v                                    v                           |
|   +------------------------------------+-------+    +-----------------------+-----------------------+   |
|   |          GeometryMath Engine               |    |              Containment Engine               |   |
|   |  - Cubic Bézier Spline Math                |    |  - Local <-> World Coordinate Frame Mapping   |   |
|   |  - Tangent & Normal Arc Evaluation         |    |  - Drop-Docking & Circular Nesting Prevention |   |
|   |  - Analytical Perimeter Ray-Casting        |    |  - Auto-Bounding Envelope Expansion           |   |
|   |  - Pinned Label Offset & Masking Rects     |    |  - Sub-graph Collapse & Link Re-routing       |   |
|   +------------------------------------+-------+    +-----------------------+-----------------------+   |
|                                        |                                    |                           |
|                                        +-----------------+------------------+                           |
|                                                          |                                              |
|                                                          v                                              |
|   +-------------------------------------------------------------------------------------------------+   |
|   |                              DocumentModel (Canonical State Graph)                              |   |
|   |  - nodes: [UUID: NodeModel]   - links: [UUID: LinkModel]   - pathways: [PathwayModel]           |   |
|   |  - Serializers: UTF-8 JSON (.lvue) <===> Legacy Tufts VUE XML Importer (.vue)                 |   |
|   +-------------------------------------------------------------------------------------------------+   |
|                                                          |                                              |
|                                                          v                                              |
|   +-------------------------------------------------------------------------------------------------+   |
|   |                   Hardware-Accelerated Vector Canvas View (CoreGraphics / Metal)               |   |
|   |  - 120fps ProMotion Refresh Synchronization     - Sub-pixel Trackpad Pinch-to-Zoom & Pan        |   |
|   +-------------------------------------------------------------------------------------------------+   |
|                                                                                                         |
+---------------------------------------------------------------------------------------------------------+
```

---

## 2. Mathematical Formulations

### 2.1 Cubic Bézier Spline Formulation
Let a directed link connection between source node $\mathcal{N}_S$ and target node $\mathcal{N}_T$ be defined as a parametric cubic Bézier curve $\mathbf{B}: [0, 1] \to \mathbb{R}^2$:

$$\mathbf{B}(t) = (1-t)^3 \mathbf{P}_0 + 3(1-t)^2 t \mathbf{P}_1 + 3(1-t) t^2 \mathbf{P}_2 + t^3 \mathbf{P}_3, \quad t \in [0, 1]$$

where:
* $\mathbf{P}_0 \in \partial \mathcal{N}_S$: Exit anchor point on the source node perimeter.
* $\mathbf{P}_3 \in \partial \mathcal{N}_T$: Entry anchor point on the target node perimeter.
* $\mathbf{P}_1, \mathbf{P}_2$: First and second curvature control points.

#### Derivative Tangent & Normal Vectors:
$$\mathbf{B}'(t) = 3(1-t)^2 (\mathbf{P}_1 - \mathbf{P}_0) + 6(1-t)t (\mathbf{P}_2 - \mathbf{P}_1) + 3t^2 (\mathbf{P}_3 - \mathbf{P}_2)$$
$$\hat{\mathbf{T}}(t) = \frac{\mathbf{B}'(t)}{\|\mathbf{B}'(t)\|}, \quad \hat{\mathbf{N}}(t) = \begin{bmatrix} -\hat{T}_y(t) \\ \hat{T}_x(t) \end{bmatrix}$$

#### Curvature Offsets:
$$\Delta \mathbf{P} = \mathbf{P}_3 - \mathbf{P}_0, \quad d = \|\Delta \mathbf{P}\|, \quad \hat{\mathbf{n}} = \frac{1}{d} \begin{bmatrix} -\Delta P_y \\ \Delta P_x \end{bmatrix}$$
$$\mathbf{P}_1 = \mathbf{P}_0 + \frac{1}{3} \Delta \mathbf{P} + \hat{\mathbf{n}} \cdot (0.2 d + \delta_{\text{offset}})$$
$$\mathbf{P}_2 = \mathbf{P}_0 + \frac{2}{3} \Delta \mathbf{P} + \hat{\mathbf{n}} \cdot (0.2 d + \delta_{\text{offset}})$$

---

### 2.2 Analytical Perimeter Ray-Casting Intersections

To prevent connection lines from penetrating into the interior of nodes, connection endpoints are dynamically computed by projecting a ray from node center $\mathbf{C} = (x + w/2, y + h/2)$ toward the opposite node or control point along unit direction vector $\hat{\mathbf{u}} = (\mathbf{T} - \mathbf{C}) / \|\mathbf{T} - \mathbf{C}\|$:

#### 1. Rectangular & Rounded Rectangular Boundary (Liang-Barsky Slab Test)
$$\lambda_x = \frac{w / 2}{|u_x|}, \quad \lambda_y = \frac{h / 2}{|u_y|}, \quad \lambda^* = \min(\lambda_x, \lambda_y)$$
$$\mathbf{P}_{\text{intersect}} = \mathbf{C} + \lambda^* \hat{\mathbf{u}}$$

#### 2. Elliptical Boundary
$$\frac{(\lambda u_x)^2}{a^2} + \frac{(\lambda u_y)^2}{b^2} = 1 \implies \lambda^* = \frac{a \cdot b}{\sqrt{b^2 u_x^2 + a^2 u_y^2}}$$
$$\mathbf{P}_{\text{intersect}} = \mathbf{C} + \lambda^* \hat{\mathbf{u}}$$

#### 3. Diamond Boundary
$$\lambda = \frac{(p_x - C_x)(q_y - p_y) - (p_y - C_y)(q_x - p_x)}{D}, \quad D = (u_x)(q_y - p_y) - (u_y)(q_x - p_x)$$

---

### 2.3 Hierarchical Containment & Nesting Math

1. **Frame Transformation**:
   $$\mathbf{p}_{\text{world}} = \mathbf{p}_{\mathcal{C}} + \mathbf{p}_{\text{local}}$$
   $$\forall \mathcal{N}_i \in \text{Descendants}(\mathcal{C}): \quad \mathbf{x}_i \leftarrow \mathbf{x}_i + \Delta \mathbf{x}$$

2. **Circular Nesting Prevention**:
   $$\text{isAncestor}(\mathcal{N}, \mathcal{C}) = \begin{cases} \text{true} & \text{if } \exists k \ge 1: \text{Parent}^k(\mathcal{C}) = \mathcal{N} \\ \text{false} & \text{otherwise} \end{cases}$$

---

### 2.4 Dynamic Area-Based Zoom Bounds & Centered Scaling Math

1. **Viewport-Centered Scaling Invariant**:
   When transitioning from scale $s_{\text{old}}$ to $s_{\text{new}}$ with anchor point $\mathbf{A} \in \mathbb{R}^2$ (defaulting to viewport midpoint $(W_{\text{vp}}/2, H_{\text{vp}}/2)$):
   $$\mathbf{C}_{\text{canvas}} = \frac{\mathbf{A} - \mathbf{P}_{\text{pan}}}{s_{\text{old}}}$$
   $$\mathbf{P}'_{\text{pan}} = \mathbf{A} - \mathbf{C}_{\text{canvas}} \times s_{\text{new}}$$
   Ensures the canvas point directly under the anchor remains pinned on screen without spatial drift.

2. **Area-Based Minimum Zoom Bound**:
   Let the concept map bounding envelope have dimensions $W_{\text{map}} \times H_{\text{map}}$ with $\text{Area}_{\text{map}} = W_{\text{map}} \times H_{\text{map}}$, and let the viewport area be $\text{Area}_{\text{vp}} = W_{\text{vp}} \times H_{\text{vp}}$.
   $$\text{AreaRatio}_{100} = \frac{\text{Area}_{\text{map}}}{\text{Area}_{\text{vp}}}$$
   - **Small Concept Maps ($\text{AreaRatio}_{100} < 0.25$ or empty canvas)**:
     $$s_{\min} = 1.0 \quad (\text{Zoom out disabled at } 100\%)$$
   - **Large Concept Maps ($\text{AreaRatio}_{100} \ge 0.25$)**:
     $$s_{\text{area}} = \sqrt{\frac{0.25}{\text{AreaRatio}_{100}}}, \quad s_{\text{fit}} = \min\left(\frac{W_{\text{vp}}}{W_{\text{map}} + 80}, \ \frac{H_{\text{vp}}}{H_{\text{map}} + 80}\right)$$
     $$s_{\min} = \max\left(0.15, \ \min\left(1.0, \ \min(s_{\text{area}}, s_{\text{fit}})\right)\right)$$
   Guarantees that zoomed-out concept maps occupy at least $25\%$ of the viewport screen area.

---

### 2.5 360-Degree Rotationally-Invariant Golden Ratio Link Label Math & Edge Bundle Routing

1. **360° Rotationally-Invariant Golden Ratio Label Parameter Formulation**:
   For any directed spline between endpoints $\mathbf{P}_0$ and $\mathbf{P}_3$ with curvature deflection $C \in \mathbb{R}$:
   $$k = \tanh\left(\frac{C}{50.0}\right) \in (-1.0, 1.0)$$
   $$t_{\text{label}} = 0.500 + 0.118 \cdot k = 0.500 + 0.118 \cdot \tanh\left(\frac{C}{50.0}\right) \in [0.382, 0.618]$$
   - **Straight Line ($C = 0$)**: $t_{\text{label}} = 0.500$ (exact midpoint).
   - **Bending Left ($C > 0$)**: $t_{\text{label}} \to 0.618$ (Golden Section $\psi = \frac{1}{\Phi}$), placing the apex handle dot to the left of the label box.
   - **Bending Right ($C < 0$)**: $t_{\text{label}} \to 0.382$ (Conjugate Golden Section $1 - \psi = \psi^2$), placing the apex handle dot to the right of the label box.
   - **Golden Ratio Limit**: As $|C| \to \infty$, the segment division strictly converges to the Golden Ratio:
     $$\lim_{C \to +\infty} \frac{t_{\text{label}}}{1 - t_{\text{label}}} = \frac{0.618034}{0.381966} = 1.618034 = \Phi$$
   - **Collision Immunity**: Physical distance between apex dot at $t = 0.500$ and label pill at $t_{\text{label}}$ exceeds $30\,\text{pt}$, completely preventing handle and text collision.
   - **Coordinate Frame Invariance**: Operates strictly along the intrinsic spline parameter $t$, achieving 100% rotational invariance across all $360^\circ$ orientations.

2. **Edge Bundle Canonical Lane Routing**:
   Between any pair of nodes $(A, B)$ connected by $N$ links, the canonical ordering is established via lexicographical UUID comparison:
   $$\text{canonicalNode}_1 = \min_{\text{lex}}(A, B), \quad \text{canonicalNode}_2 = \max_{\text{lex}}(A, B)$$
   Links with auto-curvature are indexed $i \in \{0, \dots, N-1\}$. Symmetrical lane offsets are assigned:
   $$\text{laneOffset}_i = \left(i - \frac{N - 1}{2}\right) \times 36.0\,\text{pt}$$
   $$\text{curvatureOffset}_i = \begin{cases} +\text{laneOffset}_i & \text{if } \text{link}_i.\text{source} = \text{canonicalNode}_1 \\ -\text{laneOffset}_i & \text{if } \text{link}_i.\text{source} = \text{canonicalNode}_2 \end{cases}$$
   Reverse-normal parity ensures that back-and-forth links between the same node pair occupy distinct, parallel, non-overlapping spatial lanes with zero collisions.

3. **Text Note Height & Container Divider Separation Geometry**:
   For text notes and text-originated containers, unpadded text height is analytically computed without the artificial $50.0\,\text{pt}$ standalone minimum card clamp:
   $$\text{textH} = \text{textNoteMeasuredTextHeight}(\text{label}, \text{fontSize}, \text{width}) = \sum_{i=1}^{M} \left( \lceil \text{lineHeight}_i \rceil + 3.0 \right)$$
   The exact vertical position of the subtle $0.75\,\text{pt}$ hairline divider separating header memo text from the child content shelf is:
   $$Y_{\text{divider}} = 6.0\,\text{pt (topPad)} + \text{textH} + 5.0\,\text{pt (dividerTopPad)}$$
   For direct manipulation and hit-testing (`isDraggableNode`), the header drag zone is strictly bounded:
   $$H_{\text{drag}} = \min(Y_{\text{divider}}, \max(28.0\,\text{pt}, H_{\text{container}} - 24.0\,\text{pt}))$$
   This ensures that any point with $y > Y_{\text{divider}}$ in the content shelf reliably yields `isDraggableNode == false`, allowing drag marquee selection frames to be created inside text note containers.

---

## 3. Data Structures & Schemas

```swift
public struct NodeModel: Identifiable, Codable, Sendable, Equatable {
    public var id: UUID
    public var label: String
    public var notes: String
    public var x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat
    public var shape: NodeShapeType
    public var fillColorHex: String
    public var strokeColorHex: String
    public var textColorHex: String
    public var strokeWidth: CGFloat
    public var fontSize: CGFloat
    public var parentID: UUID?
    public var childIDs: [UUID]
    public var isContainer: Bool
    public var isCollapsed: Bool
    public var isTextNote: Bool
}

public struct LinkModel: Identifiable, Codable, Sendable, Equatable {
    public var id: UUID
    public var label: String
    public var sourceNodeID: UUID
    public var targetNodeID: UUID
    public var controlPoint1: CGPoint?
    public var controlPoint2: CGPoint?
    public var curvatureOffset: CGFloat
    public var arrowState: LinkArrowState
    public var labelPosition: CGFloat // t in [0.1, 0.9]
    public var strokeColorHex: String
    public var strokeWidth: CGFloat
}

public struct DocumentModel: Identifiable, Codable, Sendable, Equatable {
    public var id: UUID
    public var title: String
    public var version: String
    public var nodes: [UUID: NodeModel]
    public var links: [UUID: LinkModel]
    public var nodeOrder: [UUID]
    public var linkOrder: [UUID]
    public var pathways: [PathwayModel]
    public var activePathwayID: UUID?
}
```
