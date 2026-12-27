import SwiftUI
import AppKit

public struct LinkView: View {
    /// The canvas draws a selected link in two parts: its line behind the units, its words and handles above them,
    /// so that a unit over the middle of the line cannot take the clicks.
    public enum Part: Sendable { case all, line, controls }

    public let link: LinkModel
    public let ends: LinkEnds
    public let part: Part
    public let sourceNode: NodeModel?
    public let targetNode: NodeModel?
    public let isSelected: Bool
    public let isEditing: Bool
    public let isHovered: Bool
    public let zoomScale: CGFloat
    public let onStartEdit: () -> Void
    public let onCancelEdit: () -> Void
    public let onLabelChange: (String) -> Void
    public let onCurvatureChanged: (CGFloat) -> Void
    /// The new place of the turn of a loop, in canvas points
    public let onLoopMoved: (CGPoint) -> Void
    public let onCurvatureDragStart: () -> Void
    public let onCurvatureDragEnd: () -> Void
    public let onStraighten: () -> Void
    public let onCycleArrow: () -> Void
    public let onChangeArrowState: (LinkArrowState) -> Void
    public let onChangeColor: (String) -> Void
    public let onChangeWidth: (CGFloat) -> Void
    public let onToggleMark: () -> Void
    public let onDelete: () -> Void

    @State private var isHandleHovered: Bool = false
    @State private var dragStartCurvature: CGFloat? = nil
    @State private var dragStartTurn: CGPoint?

    public init(
        link: LinkModel,
        ends: LinkEnds = LinkEnds(),
        part: Part = .all,
        sourceNode: NodeModel?,
        targetNode: NodeModel?,
        isSelected: Bool,
        isEditing: Bool = false,
        isHovered: Bool = false,
        zoomScale: CGFloat = 1.0,
        onStartEdit: @escaping () -> Void = {},
        onCancelEdit: @escaping () -> Void = {},
        onLabelChange: @escaping (String) -> Void = { _ in },
        onCurvatureChanged: @escaping (CGFloat) -> Void = { _ in },
        onLoopMoved: @escaping (CGPoint) -> Void = { _ in },
        onCurvatureDragStart: @escaping () -> Void = {},
        onCurvatureDragEnd: @escaping () -> Void = {},
        onStraighten: @escaping () -> Void = {},
        onCycleArrow: @escaping () -> Void = {},
        onChangeArrowState: @escaping (LinkArrowState) -> Void = { _ in },
        onChangeColor: @escaping (String) -> Void = { _ in },
        onChangeWidth: @escaping (CGFloat) -> Void = { _ in },
        onToggleMark: @escaping () -> Void = {},
        onDelete: @escaping () -> Void = {}
    ) {
        self.link = link
        self.ends = ends
        self.part = part
        self.sourceNode = sourceNode
        self.targetNode = targetNode
        self.isSelected = isSelected
        self.isEditing = isEditing
        self.isHovered = isHovered
        self.zoomScale = zoomScale
        self.onStartEdit = onStartEdit
        self.onCancelEdit = onCancelEdit
        self.onLabelChange = onLabelChange
        self.onCurvatureChanged = onCurvatureChanged
        self.onLoopMoved = onLoopMoved
        self.onCurvatureDragStart = onCurvatureDragStart
        self.onCurvatureDragEnd = onCurvatureDragEnd
        self.onStraighten = onStraighten
        self.onCycleArrow = onCycleArrow
        self.onChangeArrowState = onChangeArrowState
        self.onChangeColor = onChangeColor
        self.onChangeWidth = onChangeWidth
        self.onToggleMark = onToggleMark
        self.onDelete = onDelete
    }

    public var body: some View {
        guard let source = sourceNode, let target = targetNode else {
            return AnyView(EmptyView())
        }

        // Geometry is computed in canvas units, then drawn at the zoomed size (sharp at every zoom)
        let z = zoomScale
        let geometry = LinkGeometry(link: link, source: source, target: target, ends: ends)
        let bezier = geometry.bezier
        let p0 = bezier.p0 * z
        let p1 = bezier.p1 * z
        let p2 = bezier.p2 * z
        let p3 = bezier.p3 * z

        let strokeColor = Color(hex: link.strokeColorHex)
        let lineWidth = ((isSelected || isHovered) ? max(link.strokeWidth, 2.5) : link.strokeWidth) * z

        let labelPos = geometry.labelPoint * z
        let labelFont = geometry.labelFontSize, k = labelFont / 11 // words follow the smaller unit; their pill shrinks along
        let handlePoint = geometry.curvatureHandlePoint(displayLabel: link.label.isEmpty ? "+ Label" : link.label) * z
        let cyclerPoint = geometry.arrowCyclerPoint * z

        return AnyView(
            ZStack(alignment: .topLeading) {
                if part != .controls {
                // 1. Selection Glow Halo when selected
                if isSelected {
                    Path { path in
                        path.move(to: p0)
                        path.addCurve(to: p3, control1: p1, control2: p2)
                    }
                    .stroke(Color.blue.opacity(0.45), style: StrokeStyle(lineWidth: lineWidth + 6 * z, lineCap: .round))
                    .allowsHitTesting(false)
                }

                // 2. Visible Spline Stroke in true strokeColor
                Path { path in
                    path.move(to: p0)
                    path.addCurve(to: p3, control1: p1, control2: p2)
                }
                .stroke(strokeColor, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .shadow(color: isSelected ? Color.blue.opacity(0.35) : .clear, radius: isSelected ? 4 * z : 0, y: isSelected ? 1 * z : 0)
                .allowsHitTesting(false)

                // 3. Arrowhead at Target in true strokeColor
                if link.arrowState == .target || link.arrowState == .both {
                    ArrowHeadView(tip: p3, tangent: bezier.tangent(at: 1.0), color: strokeColor, size: 11.0 * z)
                        .allowsHitTesting(false)
                }

                // 4. Arrowhead at Source in true strokeColor
                if link.arrowState == .source || link.arrowState == .both {
                    ArrowHeadView(tip: p0, tangent: bezier.tangent(at: 0.0) * -1.0, color: strokeColor, size: 11.0 * z)
                        .allowsHitTesting(false)
                }

                }

                if part != .line {
                // 4b. Direction cycler handle if selected
                if isSelected {
                    Circle()
                        .stroke(Color.blue.opacity(0.8), style: StrokeStyle(lineWidth: 1.5, dash: [3, 2]))
                        .background(Circle().fill(Material.ultraThinMaterial))
                        .frame(width: 16, height: 16)
                        .contentShape(Circle().scale(2.0))
                        .onTapGesture {
                            onCycleArrow()
                        }
                        .offset(x: cyclerPoint.x - 8, y: cyclerPoint.y - 8)
                }

                // 5. Pinned Link Textbox / Annotation with Frosted Glass (Centered at labelPos)
                Color.clear
                    .frame(width: 0, height: 0)
                    .overlay(
                        Group {
                            if isEditing {
                                LinkLabelEditor(
                                    initialText: link.label,
                                    fontSize: labelFont,
                                    zoom: z,
                                    onCommit: onLabelChange,
                                    onCancel: onCancelEdit
                                )
                            } else if !link.label.isEmpty {
                                let size = GeometryMath.linkLabelSize(for: link.label, fontSize: labelFont)
                                let cornerRadius = min(size.height / 2.0, 14.0 * k) * z
                                Text(link.label)
                                    .zoomed(labelFont, .semibold, z, for: link.label)
                                    .foregroundColor(Color.primary)
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 12 * k * z)
                                    .padding(.vertical, 5 * k * z)
                                    .fixedSize()
                                    .background(
                                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                            .fill(Color(NSColor.windowBackgroundColor).opacity(0.92))
                                            .shadow(color: Color.black.opacity(0.14), radius: 2.5 * z, x: 0, y: 1 * z)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                            .stroke(isSelected ? Color.blue : Color.primary.opacity(0.14), lineWidth: 1 * z)
                                    )
                                    .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                                    .contextMenu {
                                        linkContextMenu()
                                    }
                            } else if isSelected || isHovered {
                                // Quick add label button when selected or hovered
                                Text("+ Label")
                                    .font(.system(size: 10 * k * z, weight: .medium, design: .rounded))
                                    .foregroundColor(Color.blue)
                                    .padding(.horizontal, 8 * k * z)
                                    .padding(.vertical, 3 * k * z)
                                    .fixedSize()
                                    .background(
                                        Capsule()
                                            .fill(Color(NSColor.windowBackgroundColor).opacity(0.92))
                                            .shadow(color: Color.black.opacity(0.10), radius: 2 * z)
                                    )
                                    .overlay(
                                        Capsule()
                                            .stroke(Color.blue.opacity(0.6), lineWidth: 0.8 * z)
                                    )
                                    .contentShape(Capsule())
                                    .onTapGesture {
                                        onStartEdit()
                                    }
                            }
                        }
                    )
                    .offset(x: labelPos.x, y: labelPos.y)

                // 6. Interactive Curvature Apex Handle (when selected) - 50% transparent to prevent blocking content
                if isSelected {
                    let isInteracting = isHandleHovered || dragStartCurvature != nil
                    let handleFill = isInteracting ? Color.white.opacity(0.85) : Color.white.opacity(0.50)
                    let handleStroke = isInteracting ? Color.blue.opacity(0.90) : Color.blue.opacity(0.55)
                    let handleShadow = isInteracting ? Color.blue.opacity(0.40) : Color.blue.opacity(0.20)
                    ZStack {
                        Circle()
                            .fill(handleFill)
                            .frame(width: 14, height: 14)
                            .overlay(Circle().stroke(handleStroke, lineWidth: 1.8))
                            .shadow(color: handleShadow, radius: 3)
                    }
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
                    .onHover { h in
                        isHandleHovered = h
                    }
                    .highPriorityGesture(
                        DragGesture(minimumDistance: 1, coordinateSpace: .global)
                            .onChanged { val in
                                if dragStartCurvature == nil {
                                    dragStartCurvature = link.curvatureOffset
                                    dragStartTurn = geometry.midPoint
                                    onCurvatureDragStart()
                                }
                                if LinkGeometry.canLoop(source, target) {
                                    // A loop follows the pointer, on every side of the box
                                    let start = dragStartTurn ?? geometry.midPoint
                                    onLoopMoved(CGPoint(x: start.x + val.translation.width / zoomScale, y: start.y + val.translation.height / zoomScale))
                                    return
                                }
                                let start = dragStartCurvature ?? 0.0
                                // The center line, not the anchors: anchors slide as the curve changes
                                let delta = target.center - source.center
                                let norm = CGPoint(x: -delta.y, y: delta.x).normalized
                                let canvasDrag = CGPoint(
                                    x: val.translation.width / zoomScale,
                                    y: val.translation.height / zoomScale
                                )
                                let projected = canvasDrag.x * norm.x + canvasDrag.y * norm.y
                                onCurvatureChanged(start + projected / 0.75)
                            }
                            .onEnded { _ in
                                dragStartCurvature = nil
                                dragStartTurn = nil
                                onCurvatureDragEnd()
                            }
                    )
                    .simultaneousGesture(
                        TapGesture(count: 2).onEnded {
                            onStraighten()
                        }
                    )
                    .offset(x: handlePoint.x - 13, y: handlePoint.y - 13)
                }
                }
            }
        )
    }

    @ViewBuilder
    private func linkContextMenu() -> some View {
                Button {
                    onStartEdit()
                } label: {
                    Label("Edit Label (Enter)", systemImage: "character.cursor.ibeam")
                }

                Divider()

                Menu {
                    Button { onChangeArrowState(.target) } label: {
                        Label("Target (→)", systemImage: "arrow.right")
                    }
                    Button { onChangeArrowState(.both) } label: {
                        Label("Both (↔)", systemImage: "arrow.left.and.right")
                    }
                    Button { onChangeArrowState(.none) } label: {
                        Label("None (—)", systemImage: "minus")
                    }
                    Button { onChangeArrowState(.source) } label: {
                        Label("Source (←)", systemImage: "arrow.left")
                    }
                } label: {
                    Label("Direction", systemImage: "arrow.triangle.swap")
                }

                Button {
                    onStraighten()
                } label: {
                    if let sourceNode, let targetNode, LinkGeometry.canLoop(sourceNode, targetNode) {
                        Label("Reset Loop", systemImage: "arrow.uturn.backward")
                    } else {
                        Label("Straighten Curve", systemImage: "line.diagonal")
                    }
                }

                Menu {
                    Button { onChangeColor("#64748B") } label: { Label("Slate / Grey", systemImage: "circle.fill") }
                    Button { onChangeColor("#2563EB") } label: { Label("Blue", systemImage: "circle.fill") }
                    Button { onChangeColor("#059669") } label: { Label("Emerald Green", systemImage: "circle.fill") }
                    Button { onChangeColor("#D97706") } label: { Label("Amber Orange", systemImage: "circle.fill") }
                    Button { onChangeColor("#DC2626") } label: { Label("Crimson Red", systemImage: "circle.fill") }
                    Button { onChangeColor("#7C3AED") } label: { Label("Purple", systemImage: "circle.fill") }
                } label: {
                    Label("Stroke Color", systemImage: "paintpalette")
                }

                Menu {
                    Button { onChangeWidth(1.0) } label: { Label("Thin (1pt)", systemImage: "lineweight") }
                    Button { onChangeWidth(2.0) } label: { Label("Standard (2pt)", systemImage: "lineweight") }
                    Button { onChangeWidth(3.0) } label: { Label("Medium (3pt)", systemImage: "lineweight") }
                    Button { onChangeWidth(4.0) } label: { Label("Thick (4pt)", systemImage: "lineweight") }
                } label: {
                    Label("Thickness", systemImage: "lineweight")
                }

                Button {
                    onToggleMark()
                } label: {
                    Label(link.mark == nil ? "Mark (M)" : "Remove Mark (M)", systemImage: "bookmark")
                }

                Divider()

                Button(role: .destructive) {
                    onDelete()
                } label: {
                    Label("Delete Link (⌫)", systemImage: "trash")
                }
    }
}

// MARK: - Native In-Place Link Label Editor

struct LinkLabelEditor: View {
    @State private var text: String
    @State private var isCancelled: Bool = false
    let fontSize: CGFloat
    let zoom: CGFloat
    let onCommit: (String) -> Void
    let onCancel: () -> Void
    @FocusState private var isFocused: Bool

    init(
        initialText: String,
        fontSize: CGFloat = 11,
        zoom: CGFloat = 1,
        onCommit: @escaping (String) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self._text = State(initialValue: initialText)
        self.fontSize = fontSize
        self.zoom = zoom
        self.onCommit = onCommit
        self.onCancel = onCancel
    }

    private var dynamicSize: CGSize {
        GeometryMath.linkLabelSize(for: text.isEmpty ? "Relation..." : text, fontSize: fontSize)
    }

    var body: some View {
        let size = dynamicSize
        let k = fontSize / 11, cornerRadius = min(size.height / 2.0, 14.0 * k) * zoom

        TextField("Relation...", text: $text, axis: .vertical)
            .font(.system(size: fontSize * zoom, weight: .semibold))
            .foregroundColor(Color.primary)
            .multilineTextAlignment(.center)
            .textFieldStyle(.plain)
            .lineLimit(1...8)
            .focused($isFocused)
            .padding(.horizontal, 12 * k * zoom)
            .padding(.vertical, 5 * k * zoom)
            .frame(width: size.width * zoom, height: size.height * zoom)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Material.ultraThinMaterial)
                    .shadow(color: Color.black.opacity(0.2), radius: 5 * zoom)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(Color.blue, lineWidth: 1.5 * zoom)
            )
            .onAppear {
                isFocused = true
            }
            .onSubmit {
                if !isCancelled {
                    onCommit(text)
                }
            }
            .onExitCommand {
                isCancelled = true
                onCancel()
            }
            .onDisappear {
                if !isCancelled {
                    onCommit(text)
                }
            }
    }
}

// MARK: - Arrow Head View

struct ArrowHeadView: View {
    let tip: CGPoint
    let tangent: CGPoint
    let color: Color
    /// Arrowhead length on screen (11 pt × zoom on the canvas).
    var size: CGFloat = 11.0

    var body: some View {
        let norm = tangent.normalized
        let perp = CGPoint(x: -norm.y, y: norm.x)
        let base = tip - norm * size
        let left = base + perp * (size * 0.45)
        let right = base - perp * (size * 0.45)

        return Path { path in
            path.move(to: tip)
            path.addLine(to: left)
            path.addLine(to: right)
            path.closeSubpath()
        }
        .fill(color)
    }
}

