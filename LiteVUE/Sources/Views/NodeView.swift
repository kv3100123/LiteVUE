import SwiftUI

public struct NodeView: View {
    public let node: NodeModel
    public let isSelected: Bool
    public let isBeingDragged: Bool
    public let isEditing: Bool
    public let isCancelling: Bool
    public let isHoveredDropTarget: Bool
    /// Drag is over this container but the drop would exceed the nesting depth limit.
    public let isBlockedDropTarget: Bool
    private var isDropHighlight: Bool { isHoveredDropTarget || isBlockedDropTarget }
    private var dropHighlightColor: Color { isBlockedDropTarget ? Color.red : Color.green }
    public let isLinkToolActive: Bool
    public let isPanToolActive: Bool
    public let isConnectionCandidate: Bool
    /// At one end of a selected link: a soft highlight, clearly weaker than being selected.
    public let isLinkEnd: Bool
    private var plainBorder: Bool { !isSelected && !isLinkEnd }
    private var highlightColor: Color { isSelected ? Color.blue : Color.blue.opacity(0.6) }
    public let pathwayStep: Int?
    public let zoomScale: CGFloat
    public let onSelect: (Bool) -> Void
    public let onStartEdit: () -> Void
    /// A double-click on the node. Separate from `onStartEdit` (menu, Return) so the canvas can reject
    /// "double-clicks" that are really two quick drags. Defaults to `onStartEdit`.
    public let onDoubleClickEdit: () -> Void
    public let onCancelEdit: () -> Void
    public let onMoveStart: () -> Void
    public let onMove: (CGPoint, CGPoint) -> Void
    public let onMoveEnd: () -> Void
    public let onResize: (CGSize) -> Void
    public let onAutoFit: () -> Void
    public let onAutoLayout: () -> Void
    public let onSetSize: (CGSize) -> Void
    public let onStartConnecting: (CGPoint) -> Void
    public let onUpdateConnecting: (CGPoint) -> Void
    public let onFinishConnecting: (CGPoint) -> Void
    public let onToggleCollapse: () -> Void
    public let onLabelChange: (String) -> Void
    public let onLiveChange: ((String) -> Void)?
    public let onChangeShape: (NodeShapeType) -> Void
    public let onChangeColor: (String) -> Void
    public let onChangeFontSize: (CGFloat) -> Void
    public let onGroupIntoContainer: () -> Void
    public let onUngroup: () -> Void
    public let onDuplicate: () -> Void
    public let onTogglePathway: () -> Void
    public let onToggleMark: () -> Void
    public let onDelete: () -> Void
    /// Opens the attached link or file; `nil` resource removes it (VUE resources).
    public let onOpenResource: () -> Void
    public let onRemoveResource: () -> Void

    @State private var isHovered: Bool = false
    @State private var isDragging: Bool = false
    @State private var isConnecting: Bool = false
    @State private var lastClickTime: TimeInterval = 0

    private var isExpandedContainer: Bool {
        node.isContainer && !node.isCollapsed
    }

    private var nodeDragGesture: some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .global)
            .onChanged { val in
                guard !isEditing else { return }
                if isLinkToolActive {
                    if !isConnecting {
                        isConnecting = true
                        onStartConnecting(node.center)
                    }
                    onUpdateConnecting(val.location)
                    return
                }
                if !isDragging {
                    // The Pan tool drags the canvas, and Shift requests a marquee: neither moves the node.
                    // Checked only at the start: Shift pressed later must not strand a drag in progress.
                    if isPanToolActive || NSEvent.modifierFlags.contains(.shift) {
                        return
                    }
                    isDragging = true
                    if !isSelected {
                        onSelect(false)
                    }
                    onMoveStart()
                }
                let delta = CGPoint(
                    x: val.translation.width / zoomScale,
                    y: val.translation.height / zoomScale
                )
                onMove(delta, val.location)
            }
            .onEnded { val in
                // Decided by what this gesture started, not by current state: a drag that began
                // must always finish, or the canvas stays stuck in its interaction mode.
                if isConnecting {
                    isConnecting = false
                    onFinishConnecting(val.location)
                    return
                }
                guard isDragging else { return }
                isDragging = false
                NSCursor.arrow.set()
                onMoveEnd()
            }
    }

    public init(
        node: NodeModel,
        isSelected: Bool,
        isBeingDragged: Bool = false,
        isEditing: Bool = false,
        isCancelling: Bool = false,
        isHoveredDropTarget: Bool = false,
        isBlockedDropTarget: Bool = false,
        isLinkToolActive: Bool = false,
        isPanToolActive: Bool = false,
        isConnectionCandidate: Bool = false,
        isLinkEnd: Bool = false,
        pathwayStep: Int? = nil,
        zoomScale: CGFloat = 1.0,
        onSelect: @escaping (Bool) -> Void,
        onStartEdit: @escaping () -> Void = {},
        onDoubleClickEdit: (() -> Void)? = nil,
        onCancelEdit: @escaping () -> Void = {},
        onMoveStart: @escaping () -> Void = {},
        onMove: @escaping (CGPoint, CGPoint) -> Void,
        onMoveEnd: @escaping () -> Void = {},
        onResize: @escaping (CGSize) -> Void = { _ in },
        onAutoFit: @escaping () -> Void = {},
        onAutoLayout: @escaping () -> Void = {},
        onSetSize: @escaping (CGSize) -> Void = { _ in },
        onStartConnecting: @escaping (CGPoint) -> Void,
        onUpdateConnecting: @escaping (CGPoint) -> Void = { _ in },
        onFinishConnecting: @escaping (CGPoint) -> Void = { _ in },
        onToggleCollapse: @escaping () -> Void = {},
        onLabelChange: @escaping (String) -> Void,
        onLiveChange: ((String) -> Void)? = nil,
        onChangeShape: @escaping (NodeShapeType) -> Void = { _ in },
        onChangeColor: @escaping (String) -> Void = { _ in },
        onChangeFontSize: @escaping (CGFloat) -> Void = { _ in },
        onGroupIntoContainer: @escaping () -> Void = {},
        onUngroup: @escaping () -> Void = {},
        onDuplicate: @escaping () -> Void = {},
        onTogglePathway: @escaping () -> Void = {},
        onToggleMark: @escaping () -> Void = {},
        onDelete: @escaping () -> Void = {},
        onOpenResource: @escaping () -> Void = {},
        onRemoveResource: @escaping () -> Void = {}
    ) {
        self.node = node
        self.isSelected = isSelected
        self.isBeingDragged = isBeingDragged
        self.isEditing = isEditing
        self.isCancelling = isCancelling
        self.isHoveredDropTarget = isHoveredDropTarget
        self.isBlockedDropTarget = isBlockedDropTarget
        self.isLinkToolActive = isLinkToolActive
        self.isPanToolActive = isPanToolActive
        self.isConnectionCandidate = isConnectionCandidate
        self.isLinkEnd = isLinkEnd
        self.pathwayStep = pathwayStep
        self.zoomScale = zoomScale
        self.onSelect = onSelect
        self.onStartEdit = onStartEdit
        self.onDoubleClickEdit = onDoubleClickEdit ?? onStartEdit
        self.onCancelEdit = onCancelEdit
        self.onMoveStart = onMoveStart
        self.onMove = onMove
        self.onMoveEnd = onMoveEnd
        self.onResize = onResize
        self.onAutoFit = onAutoFit
        self.onAutoLayout = onAutoLayout
        self.onSetSize = onSetSize
        self.onStartConnecting = onStartConnecting
        self.onUpdateConnecting = onUpdateConnecting
        self.onFinishConnecting = onFinishConnecting
        self.onToggleCollapse = onToggleCollapse
        self.onLabelChange = onLabelChange
        self.onLiveChange = onLiveChange
        self.onChangeShape = onChangeShape
        self.onChangeColor = onChangeColor
        self.onChangeFontSize = onChangeFontSize
        self.onGroupIntoContainer = onGroupIntoContainer
        self.onUngroup = onUngroup
        self.onDuplicate = onDuplicate
        self.onTogglePathway = onTogglePathway
        self.onToggleMark = onToggleMark
        self.onDelete = onDelete
        self.onOpenResource = onOpenResource
        self.onRemoveResource = onRemoveResource
    }

    /// Canvas zoom. The node is drawn at its zoomed size (not drawn at 100% and stretched), so text and
    /// strokes stay sharp at every zoom: every size inside the node is multiplied by `z`.
    private var z: CGFloat { zoomScale }

    /// Keeps notes inside the outline: a diamond or an ellipse is narrower where the text is.
    private var noteInset: CGFloat {
        switch node.shape {
        case .diamond: return node.width * 0.18
        case .ellipse: return node.width * 0.08 + 4
        default: return 7
        }
    }

    public var body: some View {
        let isTextNote = (node.isTextNote && node.shape == .rectangle)
        let strokeColor = Color(hex: node.strokeColorHex)
        let textColor = Color(hex: node.textColorHex)
        let nsTextColor = NSColor(hex: node.textColorHex) ?? .textColor
        let gradient = Color.nodeGradient(from: node.fillColorHex)

        ZStack {
            // Background Shape with Optical Sheen & Specular Highlights
            nodeBackgroundShape(isTextNote: isTextNote, gradient: gradient, strokeColor: strokeColor)
                .modifier(NodeShadowModifier(
                    isTextNote: isTextNote,
                    isSelected: isSelected,
                    isLinkEnd: isLinkEnd,
                    fillColorHex: node.fillColorHex,
                    isContainer: node.isContainer,
                    zoom: z
                ))
                .animation(.spring(response: 0.25, dampingFraction: 0.7), value: isSelected)
                .animation(.spring(response: 0.25, dampingFraction: 0.7), value: isHoveredDropTarget)

            // Content Layout
            VStack(alignment: .leading, spacing: 4 * z) {
                if node.isContainer && !isTextNote {
                    // Type A: Concept Container Header Bar
                    HStack(spacing: 8 * z) {
                        Image(systemName: "square.stack.3d.down.right.fill")
                            .font(.system(size: 11 * z))
                            .foregroundColor(textColor.opacity(0.8))

                        if isEditing {
                            NodeLabelEditor(
                                initialText: node.label,
                                fontSize: node.fontSize * z,
                                textColor: nsTextColor,
                                isCentered: false,
                                isMultiline: false,
                                isCancelling: isCancelling,
                                onCommit: onLabelChange,
                                onCancel: onCancelEdit
                            )
                            .frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            Text(node.label)
                                .zoomed(node.fontSize, .bold, z, for: node.label)
                                .foregroundColor(textColor)
                                .lineLimit(node.isCollapsed ? 1 : 4)
                                .fixedSize(horizontal: false, vertical: true)
                                .layoutPriority(1) // before the spacer, which would otherwise take half the room
                            // No double-tap gesture on the text itself: a child tap gesture holds the press, so a
                            // short drag that starts on the title never moved the box. The node-wide double-click
                            // (end of body) covers the title.
                        }

                        Spacer(minLength: 0)

                        // Child Count Badge (Option C: Minimal clean capsule count pill), tinted to read on the header color
                        if !node.childIDs.isEmpty {
                            Text("\(node.childIDs.count)")
                                .font(.system(size: 9.5 * z, weight: .bold, design: .monospaced))
                                .foregroundColor(textColor.opacity(0.75))
                                .padding(.horizontal, (5) * z)
                                .padding(.vertical, (1.5) * z)
                                .background(Capsule().fill(textColor.opacity(0.12)))
                        }

                        // Collapse / Expand Toggle Button
                        Button(action: onToggleCollapse) {
                            Image(systemName: node.isCollapsed ? "plus.circle.fill" : "minus.circle.fill")
                                .font(.system(size: 14 * z))
                                .foregroundColor(Color.blue)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, (10) * z)
                    // Expanded: exactly the colored band, so everything drawn in the node's color drags the box
                    .frame(height: (node.isCollapsed ? LayoutConstants.collapsedContainerHeight : ContainmentEngine.headerBandHeight(for: node)) * z, alignment: .center)
                    .modifier(ConditionalDragModifier(isEnabled: isExpandedContainer, gesture: nodeDragGesture))
                    .onHover { hovering in
                        if isExpandedContainer {
                            if hovering {
                                NSCursor.pointingHand.set()
                            } else {
                                NSCursor.arrow.set()
                            }
                        }
                    }

                    if !node.isCollapsed {
                        // The edge of the colored header band separates header from body (no hairline needed)
                        Spacer()
                    }
                } else if node.isContainer && isTextNote {
                    // Type B: Text Note Container (Full memo card on top + hairline divider + bottom child shelf)
                    if node.isCollapsed {
                        // Collapsed state: single title line (first line of note) with count capsule & expand button
                        HStack(spacing: 6 * z) {
                            Image(systemName: "doc.text.fill")
                                .font(.system(size: 11 * z))
                                .foregroundColor(textColor.opacity(0.75))

                            let firstLine = node.label.components(separatedBy: "\n").first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) ?? node.label
                            Text(firstLine.strippedFormattingPrefix)
                                .zoomed(node.fontSize, .bold, z, for: firstLine)
                                .foregroundColor(textColor)
                                .lineLimit(1)

                            Spacer()

                            if !node.childIDs.isEmpty {
                                Text("\(node.childIDs.count)")
                                    .font(.system(size: 9.5 * z, weight: .bold, design: .monospaced))
                                    .foregroundColor(Color.secondary)
                                    .padding(.horizontal, (5) * z)
                                    .padding(.vertical, (1.5) * z)
                                    .background(Capsule().fill(Color.primary.opacity(0.08)))
                            }

                            Button(action: onToggleCollapse) {
                                Image(systemName: "plus.circle.fill")
                                    .font(.system(size: 14 * z))
                                    .foregroundColor(Color.blue)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, (8) * z)
                        .frame(height: LayoutConstants.collapsedContainerHeight * z, alignment: .center)
                    } else {
                        // Expanded Text Note Container: Full memo card + floating top-right controls + subtle divider + bottom shelf
                        ZStack(alignment: .topTrailing) {
                            // Floating top-right controls: capsule count badge & collapse button
                            HStack(spacing: 6 * z) {
                                if !node.childIDs.isEmpty {
                                    Text("\(node.childIDs.count)")
                                        .font(.system(size: 9.5 * z, weight: .bold, design: .monospaced))
                                        .foregroundColor(Color.secondary)
                                        .padding(.horizontal, (5) * z)
                                        .padding(.vertical, (1.5) * z)
                                        .background(Capsule().fill(Color.primary.opacity(0.08)))
                                }

                                Button(action: onToggleCollapse) {
                                    Image(systemName: "minus.circle.fill")
                                        .font(.system(size: 14 * z))
                                        .foregroundColor(Color.blue)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.top, (6) * z)
                            .padding(.trailing, (8) * z)
                            .zIndex(2)

                            // Vertical layout: full text note body, then hairline divider, then bottom shelf spacer
                            VStack(alignment: .leading, spacing: 0 * z) {
                                Group {
                                    if isEditing {
                                        NodeLabelEditor(
                                            initialText: node.label,
                                            fontSize: node.fontSize * z,
                                            textColor: nsTextColor,
                                            isCentered: false,
                                            isMultiline: true,
                                            isCancelling: isCancelling,
                                            isTextNote: true,
                                            onCommit: onLabelChange,
                                            onLiveChange: onLiveChange,
                                            onCancel: onCancelEdit
                                        )
                                        .frame(maxWidth: .infinity, alignment: .topLeading)
                                        .padding(.horizontal, (8) * z)
                                        .padding(.top, (6) * z)
                                    } else {
                                        TextNoteBodyView(
                                            label: node.label,
                                            textColor: textColor,
                                            isContainer: true,
                                            fontSize: node.fontSize * z,
                                            zoom: z
                                        )
                                        .padding(.horizontal, (8) * z)
                                        .padding(.top, (6) * z)
                                    }
                                }
                                // The 5 pt gap above the divider belongs to the note's colored header, so it drags too
                                .padding(.bottom, (5) * z)
                                .modifier(ConditionalDragModifier(isEnabled: isExpandedContainer, gesture: nodeDragGesture))
                                .onHover { hovering in
                                    if isExpandedContainer {
                                        if hovering {
                                            NSCursor.pointingHand.set()
                                        } else {
                                            NSCursor.arrow.set()
                                        }
                                    }
                                }

                                // Subtle 0.75pt hairline divider at the edge of the note's colored header
                                Rectangle()
                                    .fill(textColor.opacity(0.18))
                                    .frame(height: 0.75 * z)
                                    .padding(.horizontal, (8) * z)
                                    .padding(.bottom, (5) * z)

                                // Bottom shelf spacer for docked children
                                Spacer()
                            }
                        }
                    }
                } else {
                    // Distinguish Text Note (slimmer, top-left aligned, Apple Notes markdown style) vs Concept Node (bold, centered, zero markdown)
                    let isTextCentered = (!isTextNote)
                    VStack(alignment: isTextCentered ? .center : .leading, spacing: 3 * z) {
                        if isEditing {
                            NodeLabelEditor(
                                initialText: node.label,
                                fontSize: node.fontSize * z,
                                textColor: nsTextColor,
                                isCentered: isTextCentered,
                                isMultiline: true,
                                isCancelling: isCancelling,
                                isTextNote: isTextNote,
                                onCommit: onLabelChange,
                                onLiveChange: onLiveChange,
                                onCancel: onCancelEdit
                            )
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: isTextNote ? .topLeading : (isTextCentered ? .center : .leading))
                            .padding(.horizontal, (isTextNote ? 8 : 6) * z)
                            .padding(.top, (isTextNote ? 6 : 0) * z)
                        } else if isTextNote {
                            // Formatted Standalone Text Note Body
                            TextNoteBodyView(
                                label: node.label,
                                textColor: textColor,
                                fontSize: node.fontSize * z,
                                zoom: z
                            )
                            .padding(.horizontal, (8) * z)
                            .padding(.top, (6) * z)
                            .padding(.bottom, (4) * z)
                        } else {
                            // Concept Node Content (Clean, Bold, Zero Markdown)
                            let cleanConceptText = node.label.components(separatedBy: "\n")
                                .map { $0.strippedFormattingPrefix }
                                .joined(separator: "\n")

                            Text(cleanConceptText)
                                .zoomed(node.fontSize, .bold, z, for: cleanConceptText)
                                .foregroundColor(textColor)
                                .multilineTextAlignment(isTextCentered ? .center : .leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal, (6) * z)
                            // No double-tap gesture on the label (see the box title above): the node-wide one covers it.
                        }

                        if !node.notes.isEmpty && !isEditing {
                            Text(node.notes)
                                .zoomed(10, .regular, z, for: node.notes)
                                .foregroundColor(textColor.opacity(0.75))
                                .padding(.horizontal, noteInset * z) // as many lines as the unit has room for
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: isTextNote ? .topLeading : (isTextCentered ? .center : .leading))
                }
            }

            // Connection Target Candidate Halo (Tufts VUE style)
            if isConnectionCandidate {
                Group {
                    if node.isContainer {
                        RoundedRectangle(cornerRadius: 18 * z)
                            .stroke(Color.cyan, lineWidth: 3.5 * z)
                            .shadow(color: Color.cyan.opacity(0.85), radius: 10 * z)
                    } else {
                        switch node.shape {
                        case .roundedRect:
                            RoundedRectangle(cornerRadius: 14 * z)
                                .stroke(Color.cyan, lineWidth: 3.5 * z)
                                .shadow(color: Color.cyan.opacity(0.85), radius: 10 * z)
                        case .ellipse:
                            Ellipse()
                                .stroke(Color.cyan, lineWidth: 3.5 * z)
                                .shadow(color: Color.cyan.opacity(0.85), radius: 10 * z)
                        case .capsule:
                            Capsule()
                                .stroke(Color.cyan, lineWidth: 3.5 * z)
                                .shadow(color: Color.cyan.opacity(0.85), radius: 10 * z)
                        case .diamond:
                            DiamondShape()
                                .stroke(Color.cyan, lineWidth: 3.5 * z)
                                .shadow(color: Color.cyan.opacity(0.85), radius: 10 * z)
                        case .rectangle:
                            Rectangle()
                                .stroke(Color.cyan, lineWidth: 3.5 * z)
                                .shadow(color: Color.cyan.opacity(0.85), radius: 10 * z)
                        }
                    }
                }
            }
        }
        .frame(width: node.effectiveRect.width * z, height: node.effectiveRect.height * z)
        .contentShape(Rectangle())
        .opacity(isBeingDragged ? 0.65 : 1.0)
        .animation(.easeInOut(duration: 0.15), value: isBeingDragged)
        .overlay(alignment: .topTrailing) {
            if node.resource != nil && !node.isContainer {
                Button(action: onOpenResource) {
                    Image(systemName: "link")
                        .font(.system(size: 9 * z, weight: .bold))
                        .foregroundColor(Color.white)
                        .frame(width: 16 * z, height: 16 * z)
                        .background(Circle().fill(Color.blue.opacity(0.85)))
                }
                .buttonStyle(.plain)
                .help(node.resource ?? "")
                .offset(x: 5 * z, y: -5 * z)
            }
        }
        .overlay(alignment: .topLeading) {
            if let pathwayStep {
                Text("\(pathwayStep)")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundColor(Color.white)
                    .frame(minWidth: 18, minHeight: 18)
                    .background(Circle().fill(Color.purple))
                    .offset(x: -7, y: -7)
                    .allowsHitTesting(false)
            }
        }
        // Resize handles are not drawn here: CanvasView draws them in a layer above every node and link,
        // so this node's drag area cannot clip them and no other node can cover them.
        .onHover { hovering in
            isHovered = hovering
            if !isExpandedContainer {
                if hovering {
                    NSCursor.pointingHand.set()
                } else {
                    NSCursor.arrow.set()
                }
            }
        }
        .modifier(ConditionalDragModifier(isEnabled: !isExpandedContainer, gesture: nodeDragGesture))
        .simultaneousGesture(
            TapGesture(count: 2)
                .onEnded {
                    onDoubleClickEdit()
                }
        )
        .contextMenu {
            Button {
                onStartEdit()
            } label: {
                Label("Edit Label (Enter)", systemImage: "character.cursor.ibeam")
            }

            Divider()

            if !node.isTextNote {
                Menu {
                    Button { onChangeShape(.roundedRect) } label: {
                        Label("Rounded Rectangle", systemImage: "app.dashed")
                    }
                    Button { onChangeShape(.ellipse) } label: {
                        Label("Ellipse / Circle", systemImage: "circle")
                    }
                    Button { onChangeShape(.capsule) } label: {
                        Label("Capsule", systemImage: "capsule")
                    }
                    Button { onChangeShape(.diamond) } label: {
                        Label("Diamond / Decision", systemImage: "rhombus")
                    }
                    Button { onChangeShape(.rectangle) } label: {
                        Label("Rectangle", systemImage: "rectangle")
                    }
                } label: {
                    Label("Shape", systemImage: "square.on.circle")
                }
            }

            Menu {
                Button { onChangeColor("#D5E3F8") } label: { Label("Tufts Sky Blue", systemImage: "circle.fill") }
                Button { onChangeColor("#A9CE97") } label: { Label("Tufts Soft Green", systemImage: "circle.fill") }
                Button { onChangeColor("#F2AE45") } label: { Label("Tufts Sand Gold", systemImage: "circle.fill") }
                Button { onChangeColor("#FEF08A") } label: { Label("Yellow Note", systemImage: "circle.fill") }
                Button { onChangeColor("#FFFFFF") } label: { Label("Classic White Card", systemImage: "circle.fill") }
                Button { onChangeColor("#3B82F6") } label: { Label("Modern Blue", systemImage: "circle.fill") }
                Button { onChangeColor("#475569") } label: { Label("Slate / Charcoal", systemImage: "circle.fill") }
                Button { onChangeColor("#EF4444") } label: { Label("Crimson Red", systemImage: "circle.fill") }
            } label: {
                Label("Fill Color", systemImage: "paintpalette")
            }

            Menu {
                ForEach(FontLevel.pickable.reversed(), id: \.self) { level in
                    Button { onChangeFontSize(FontLevel.defaultSize(for: level)) } label: {
                        Label(
                            "\(FontLevel.name(for: level)) · \(Int(FontLevel.defaultSize(for: level))) pt",
                            systemImage: FontLevel.level(for: node.fontSize) == level ? "checkmark" : "textformat.size"
                        )
                    }
                }
            } label: {
                Label("Font Level", systemImage: "textformat")
            }

            if node.isContainer {
                Menu {
                    Button { onAutoFit() } label: {
                        Label("Auto-Fit Container (⇧F)", systemImage: "arrow.up.left.and.arrow.down.right")
                    }
                    Button { onAutoLayout() } label: {
                        Label("Auto-Layout Children (⇧A)", systemImage: "square.grid.2x2")
                    }
                } label: {
                    Label("Container Layout", systemImage: "square.stack.3d.down.right")
                }
            } else {
                Menu {
                    Button { onAutoFit() } label: {
                        Label("Auto-Fit to Content (⇧F)", systemImage: "arrow.up.left.and.arrow.down.right")
                    }
                    Divider()
                    Button { onSetSize(CGSize(width: 85, height: 34)) } label: {
                        Label("Compact (85 × 34)", systemImage: "rectangle.compress.vertical")
                    }
                    Button { onSetSize(CGSize(width: 115, height: 44)) } label: {
                        Label("Standard (115 × 44)", systemImage: "rectangle")
                    }
                    Button { onSetSize(CGSize(width: 160, height: 56)) } label: {
                        Label("Wide (160 × 56)", systemImage: "rectangle.expand.horizontal")
                    }
                    Button { onSetSize(CGSize(width: 280, height: 120)) } label: {
                        Label("Large Card (280 × 120)", systemImage: "square")
                    }
                } label: {
                    Label("Size", systemImage: "arrow.up.left.and.down.right.magnifyingglass")
                }
            }

            Divider()

            Button {
                onStartConnecting(node.center)
            } label: {
                Label("Connect Link (L)", systemImage: "arrow.right")
            }

            if node.isContainer {
                Button {
                    onToggleCollapse()
                } label: {
                    Label(node.isCollapsed ? "Expand Sub-graph" : "Collapse Sub-graph", systemImage: node.isCollapsed ? "plus.rectangle" : "minus.rectangle")
                }
                Button {
                    onUngroup()
                } label: {
                    Label("Ungroup Container (⇧⌘G)", systemImage: "square.stack.3d.up.slash")
                }
            } else {
                Button {
                    onGroupIntoContainer()
                } label: {
                    Label("Group into Container (⌘G)", systemImage: "square.stack.3d.down.right")
                }
            }

            Button {
                onDuplicate()
            } label: {
                Label("Duplicate (⌘D)", systemImage: "plus.square.on.square")
            }

            Button {
                onTogglePathway()
            } label: {
                if let pathwayStep {
                    Label("Remove from Pathway (Step \(pathwayStep))", systemImage: "point.topleft.down.to.point.bottomright.curvepath")
                } else {
                    Label("Add to Pathway (P)", systemImage: "point.topleft.down.to.point.bottomright.curvepath")
                }
            }

            Button {
                onToggleMark()
            } label: {
                Label(node.mark == nil ? "Mark (M)" : "Remove Mark (M)", systemImage: "bookmark")
            }

            if node.resource != nil {
                Divider()
                Button {
                    onOpenResource()
                } label: {
                    Label("Open Link", systemImage: "arrow.up.right.square")
                }
                Button {
                    onRemoveResource()
                } label: {
                    Label("Remove Link", systemImage: "link.badge.plus")
                }
            }

            Divider()

            Button(role: .destructive) {
                onDelete()
            } label: {
                Label("Delete Node (⌫)", systemImage: "trash")
            }
        }
    }

    @ViewBuilder
    private func nodeBackgroundShape(isTextNote: Bool, gradient: LinearGradient, strokeColor: Color) -> some View {
        if node.isContainer {
            if isTextNote {
                // Text Note Container: preserves memo card appearance (flat card, hairline stroke, 2pt rounded corners, left accent strip)
                let activeBorderColor = isDropHighlight ? dropHighlightColor : (plainBorder ? strokeColor.opacity(0.40) : highlightColor)
                let activeBorderWidth: CGFloat = isDropHighlight ? 3.0 : (plainBorder ? 0.75 : 2.5)
                // Expanded: the note text (header, drags the box) keeps the note's color; the shelf below is lighter
                RoundedRectangle(cornerRadius: 2 * z)
                    .fill(Color(hex: node.fillColorHex).opacity(node.isCollapsed ? 0.95 : 0.42))
                    .overlay(alignment: .top) {
                        if !node.isCollapsed {
                            Rectangle()
                                .fill(Color(hex: node.fillColorHex).opacity(0.88))
                                .frame(height: ContainmentEngine.headerBandHeight(for: node) * z)
                        }
                    }
                    .overlay(RoundedRectangle(cornerRadius: 2 * z).stroke(activeBorderColor, lineWidth: activeBorderWidth * z))
                    .overlay(
                        Rectangle()
                            .fill(strokeColor.opacity(0.55))
                            .frame(width: 2.5 * z),
                        alignment: .leading
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 2 * z))
            } else {
                let containerBorderColor = isDropHighlight ? dropHighlightColor : (plainBorder ? strokeColor.opacity(0.75) : highlightColor)
                let containerBorderWidth: CGFloat = isDropHighlight ? 3.0 : (plainBorder ? max(1.75, node.strokeWidth) : 2.5)

                // Expanded: header band in the node's own color (the part that drags the box), lighter body below
                RoundedRectangle(cornerRadius: 18 * z)
                    .fill(gradient.opacity(node.isCollapsed ? 0.95 : 0.18))
                    .overlay(alignment: .top) {
                        if !node.isCollapsed {
                            Rectangle()
                                .fill(gradient)
                                .frame(height: ContainmentEngine.headerBandHeight(for: node) * z)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 18 * z))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18 * z)
                            .stroke(containerBorderColor, lineWidth: containerBorderWidth * z)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 18 * z)
                            .stroke(Color.white.opacity(0.16), lineWidth: 0.5 * z)
                    )
            }
        } else {
            let activeBorderColor = isDropHighlight ? dropHighlightColor : (plainBorder ? (isTextNote ? strokeColor.opacity(0.40) : strokeColor) : highlightColor)
            let activeBorderWidth: CGFloat = isDropHighlight ? 3.0 : (plainBorder ? (isTextNote ? 0.75 : max(1.75, node.strokeWidth)) : 2.5)

            switch node.shape {
            case .roundedRect:
                RoundedRectangle(cornerRadius: 14 * z)
                    .fill(gradient)
                    .overlay(RoundedRectangle(cornerRadius: 14 * z).stroke(activeBorderColor, lineWidth: activeBorderWidth * z))
                    .overlay(RoundedRectangle(cornerRadius: 14 * z).stroke(Color.white.opacity(0.2), lineWidth: 0.5 * z))
            case .ellipse:
                Ellipse()
                    .fill(gradient)
                    .overlay(Ellipse().stroke(activeBorderColor, lineWidth: activeBorderWidth * z))
                    .overlay(Ellipse().stroke(Color.white.opacity(0.2), lineWidth: 0.5 * z))
            case .capsule:
                Capsule()
                    .fill(gradient)
                    .overlay(Capsule().stroke(activeBorderColor, lineWidth: activeBorderWidth * z))
                    .overlay(Capsule().stroke(Color.white.opacity(0.2), lineWidth: 0.5 * z))
            case .diamond:
                DiamondShape()
                    .fill(gradient)
                    .overlay(DiamondShape().stroke(activeBorderColor, lineWidth: activeBorderWidth * z))
                    .overlay(DiamondShape().stroke(Color.white.opacity(0.2), lineWidth: 0.5 * z))
            case .rectangle:
                if isTextNote {
                    RoundedRectangle(cornerRadius: 2 * z)
                        .fill(Color(hex: node.fillColorHex).opacity(0.88))
                        .overlay(RoundedRectangle(cornerRadius: 2 * z).stroke(activeBorderColor, lineWidth: activeBorderWidth * z))
                        .overlay(
                            Rectangle()
                                .fill(strokeColor.opacity(0.55))
                                .frame(width: 2.5 * z),
                            alignment: .leading
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 2 * z))
                } else {
                    Rectangle()
                        .fill(gradient)
                        .overlay(Rectangle().stroke(activeBorderColor, lineWidth: activeBorderWidth * z))
                        .overlay(Rectangle().stroke(Color.white.opacity(0.2), lineWidth: 0.5 * z))
                }
            }
        }
    }
}

// MARK: - Formatted Text Note Body View

struct TextNoteBodyView: View {
    let label: String
    let textColor: Color
    let isContainer: Bool
    /// The note's shown font (follows its font level and nesting); headings scale with it.
    let fontSize: CGFloat
    /// Canvas zoom, for spacing (fontSize already arrives zoomed).
    let zoom: CGFloat
    init(label: String, textColor: Color, isContainer: Bool = false, fontSize: CGFloat = 11, zoom: CGFloat = 1) {
        self.label = label
        self.textColor = textColor
        self.isContainer = isContainer
        self.fontSize = fontSize
        self.zoom = zoom
    }

    var body: some View {
        let lines = label.components(separatedBy: "\n")
        VStack(alignment: .leading, spacing: 3 * zoom) {
            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                Group {
                    if line.isEmpty {
                        Text(" ")
                            .font(.system(size: fontSize))
                    } else if line.hasPrefix("# ") {
                        Text(line.dropFirst(2))
                            .zoomed(GeometryMath.noteFontSize(for: .heading1, base: fontSize / zoom), .bold, zoom, for: line)
                            .foregroundColor(textColor)
                    } else if line.hasPrefix("## ") {
                        Text(line.dropFirst(3))
                            .zoomed(GeometryMath.noteFontSize(for: .heading2, base: fontSize / zoom), .semibold, zoom, for: line)
                            .foregroundColor(textColor)
                    } else if line.hasPrefix("• ") {
                        HStack(alignment: .top, spacing: 4 * zoom) {
                            Text("•")
                                .font(.system(size: fontSize, weight: .bold))
                                .foregroundColor(textColor)
                            Text(line.dropFirst(2))
                                .zoomed(fontSize / zoom, .regular, zoom, for: line)
                                .foregroundColor(textColor)
                        }
                    } else if let match = line.range(of: #"^\d+\.\s+"#, options: .regularExpression) {
                        let numPrefix = String(line[match])
                        HStack(alignment: .top, spacing: 4 * zoom) {
                            Text(numPrefix)
                                .font(.system(size: fontSize, weight: .semibold, design: .monospaced))
                                .foregroundColor(textColor)
                            Text(line.dropFirst(numPrefix.count))
                                .zoomed(fontSize / zoom, .regular, zoom, for: line)
                                .foregroundColor(textColor)
                        }
                    } else {
                        Text(line)
                            .zoomed(fontSize / zoom, .regular, zoom, for: line)
                            .foregroundColor(textColor)
                    }
                }
                .padding(.trailing, ((index == 0 && isContainer) ? 46 : 0) * zoom)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        // No double-tap gesture here: it held every press on the note text, so short drags never moved
        // the note. NodeView's node-wide double-click opens the editor.
    }
}

// MARK: - Native In-Place Node Label Editor

struct NodeLabelEditor: View {
    @State private var text: String
    @State private var isInternalCancelled: Bool = false
    let fontSize: CGFloat
    let textColor: Color
    let isCentered: Bool
    let isMultiline: Bool
    let isCancelling: Bool
    let isTextNote: Bool
    let onCommit: (String) -> Void
    let onLiveChange: ((String) -> Void)?
    let onCancel: () -> Void

    @FocusState private var isFocused: Bool

    init(
        initialText: String,
        fontSize: CGFloat,
        textColor: NSColor,
        isCentered: Bool,
        isMultiline: Bool = true,
        isCancelling: Bool = false,
        isTextNote: Bool = false,
        onCommit: @escaping (String) -> Void,
        onLiveChange: ((String) -> Void)? = nil,
        onCancel: @escaping () -> Void
    ) {
        self._text = State(initialValue: initialText)
        self.fontSize = fontSize
        self.textColor = Color(nsColor: textColor)
        self.isCentered = isCentered
        self.isMultiline = isMultiline
        self.isCancelling = isCancelling
        self.isTextNote = isTextNote
        self.onCommit = onCommit
        self.onLiveChange = onLiveChange
        self.onCancel = onCancel
    }

    var body: some View {
        Group {
            if isMultiline {
                TextField("", text: $text, axis: .vertical)
                    .lineLimit(1...35)
            } else {
                TextField("", text: $text)
                    .lineLimit(1)
            }
        }
        .font(.system(size: fontSize, weight: isTextNote ? .regular : .bold))
        .foregroundColor(textColor)
        .multilineTextAlignment(isCentered ? .center : .leading)
        .textFieldStyle(.plain)
        .focused($isFocused)
        .onAppear {
            isFocused = true
        }
        .onChange(of: text) { _, newText in
            var processed = newText

            // Replace `- ` or `* ` at start of lines with bullet `• `
            if processed.contains("\n- ") {
                processed = processed.replacingOccurrences(of: "\n- ", with: "\n• ")
            } else if processed.hasPrefix("- ") {
                processed = "• " + processed.dropFirst(2)
            }
            if processed.contains("\n* ") {
                processed = processed.replacingOccurrences(of: "\n* ", with: "\n• ")
            } else if processed.hasPrefix("* ") {
                processed = "• " + processed.dropFirst(2)
            }

            // Apple Notes return continuation for bullets
            if processed.hasSuffix("\n• \n") {
                // Return pressed on empty bullet line: exit bullet list!
                processed = String(processed.dropLast(4)) + "\n"
            } else if processed.hasSuffix("\n") && !processed.hasSuffix("\n\n") {
                let lines = processed.components(separatedBy: "\n")
                if lines.count >= 2 {
                    let prevLine = lines[lines.count - 2]
                    if prevLine.hasPrefix("• ") && prevLine.count > 2 {
                        processed += "• "
                    } else if let match = prevLine.range(of: #"^\d+\.\s+"#, options: .regularExpression) {
                        let numStr = prevLine[match].trimmingCharacters(in: .whitespaces).dropLast()
                        if let num = Int(numStr) {
                            processed += "\(num + 1). "
                        }
                    }
                }
            }

            if processed != text {
                text = processed
            }
            onLiveChange?(text)
        }
        .onSubmit {
            if !isInternalCancelled && !isCancelling {
                onCommit(text)
            }
        }
        .onExitCommand {
            isInternalCancelled = true
            onCancel()
        }
        .onDisappear {
            if !isInternalCancelled && !isCancelling {
                onCommit(text)
            }
        }
    }
}

// MARK: - Diamond Shape

struct DiamondShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
        p.closeSubpath()
        return p
    }
}

// MARK: - 8-Handle Resizing Components (Tufts VUE Standard)

public struct NodeResizeHandlesView: View {
    public let node: NodeModel
    public let zoomScale: CGFloat
    public let onResizeStart: () -> Void
    public let onResizeChanged: (CGRect) -> Void
    public let onResizeEnded: () -> Void

    @State private var dragInitialRect: CGRect = .zero

    public init(
        node: NodeModel,
        zoomScale: CGFloat,
        onResizeStart: @escaping () -> Void,
        onResizeChanged: @escaping (CGRect) -> Void,
        onResizeEnded: @escaping () -> Void
    ) {
        self.node = node
        self.zoomScale = zoomScale
        self.onResizeStart = onResizeStart
        self.onResizeChanged = onResizeChanged
        self.onResizeEnded = onResizeEnded
    }

    public var body: some View {
        let activeHeight = (node.isCollapsed ? 48.0 : node.height) * zoomScale
        let activeSize = CGSize(width: node.width * zoomScale, height: activeHeight)

        ZStack(alignment: .topLeading) {
            ForEach(ResizeHandlePosition.drawOrder) { handle in
                let pos = handle.point(in: activeSize)
                ResizeHandleDot(
                    handle: handle,
                    position: pos,
                    zoomScale: zoomScale,
                    nodeIsContainer: node.isContainer,
                    onDragStart: {
                        dragInitialRect = CGRect(x: node.x, y: node.y, width: node.width, height: node.height)
                        onResizeStart()
                    },
                    onDragDelta: { delta in
                        let minW: CGFloat = node.isContainer ? 120 : 50
                        let minH: CGFloat = node.isContainer ? 80 : 30
                        let newRect = handle.calculateNewRect(
                            initialRect: dragInitialRect,
                            delta: delta,
                            minWidth: minW,
                            minHeight: minH
                        )
                        onResizeChanged(newRect)
                    },
                    onDragEnd: {
                        dragInitialRect = .zero
                        onResizeEnded()
                    }
                )
            }
        }
        .frame(width: node.width * zoomScale, height: activeHeight, alignment: .topLeading)
    }
}

public struct ResizeHandleDot: View {
    public let handle: ResizeHandlePosition
    public let position: CGPoint
    public let zoomScale: CGFloat
    public let nodeIsContainer: Bool
    public let onDragStart: () -> Void
    public let onDragDelta: (CGPoint) -> Void
    public let onDragEnd: () -> Void

    @State private var isHovered: Bool = false
    @State private var isDragging: Bool = false

    public init(
        handle: ResizeHandlePosition,
        position: CGPoint,
        zoomScale: CGFloat,
        nodeIsContainer: Bool,
        onDragStart: @escaping () -> Void,
        onDragDelta: @escaping (CGPoint) -> Void,
        onDragEnd: @escaping () -> Void
    ) {
        self.handle = handle
        self.position = position
        self.zoomScale = zoomScale
        self.nodeIsContainer = nodeIsContainer
        self.onDragStart = onDragStart
        self.onDragDelta = onDragDelta
        self.onDragEnd = onDragEnd
    }

    public var body: some View {
        ZStack {
            Rectangle()
                .fill(Color.white)
                .frame(width: 8, height: 8)
                .overlay(
                    Rectangle()
                        .stroke(isHovered ? Color.cyan : Color.blue, lineWidth: 1.5)
                )
                .shadow(color: Color.black.opacity(0.35), radius: 1.5, x: 0, y: 1)
        }
        // The press square is centered on the drawn square; CanvasView sets the hover cursor from the
        // same square (CanvasViewModel.resizeHandle(at:)), so cursor and press always agree.
        .frame(width: 2 * LayoutConstants.resizeHandleHitRadius, height: 2 * LayoutConstants.resizeHandleHitRadius)
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovered = hovering
        }
        .highPriorityGesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { val in
                    if !isDragging {
                        isDragging = true
                        onDragStart()
                    }
                    handle.cursor.set()
                    let delta = CGPoint(
                        x: val.translation.width / zoomScale,
                        y: val.translation.height / zoomScale
                    )
                    onDragDelta(delta)
                }
                .onEnded { _ in
                    isDragging = false
                    onDragEnd()
                }
        )
        // Laid out at the handle point, not drawn there with .offset: an offset view keeps its layout frame
        // at the origin and still answers presses there, which sent presses in a node's top-left corner to
        // the last handle drawn (the left edge) — "the top-left corner only changes the width".
        .position(position)
    }
}

extension ResizeHandlePosition {
    /// The frame-resize cursor for this handle (diagonal arrows on corners from macOS 15; crosshair before).
    var cursor: NSCursor {
        if #available(macOS 15.0, *) {
            let position: NSCursor.FrameResizePosition
            switch self {
            case .topLeft: position = .topLeft
            case .top: position = .top
            case .topRight: position = .topRight
            case .right: position = .right
            case .bottomRight: position = .bottomRight
            case .bottom: position = .bottom
            case .bottomLeft: position = .bottomLeft
            case .left: position = .left
            }
            return NSCursor.frameResize(position: position, directions: .all)
        }
        switch self {
        case .top, .bottom: return .resizeUpDown
        case .left, .right: return .resizeLeftRight
        case .topLeft, .topRight, .bottomLeft, .bottomRight: return .crosshair
        }
    }
}

// MARK: - Node Shadow & Glow Modifier

private struct NodeShadowModifier: ViewModifier {
    let isTextNote: Bool
    let isSelected: Bool
    let isLinkEnd: Bool
    let fillColorHex: String
    let isContainer: Bool
    let zoom: CGFloat

    func body(content: Content) -> some View {
        let z = zoom
        if isLinkEnd && !isSelected {
            content
                .shadow(color: Color.blue.opacity(0.35), radius: 7 * z, x: 0, y: 0)
        } else if isTextNote {
            // Textblock Note (standalone or container): Quiet, flat memo elevation
            content
                .shadow(color: Color.black.opacity(0.06), radius: 2 * z, x: 0 * z, y: 1 * z)
        } else if isContainer {
            // Single GPU shadow pass per container (avoids doubling CoreAnimation offscreen blur passes)
            content
                .shadow(color: Color.black.opacity(0.09), radius: 5 * z, x: 0, y: 2 * z)
        } else {
            // Single GPU shadow pass per concept node for smooth 120fps panning and low battery draw
            content
                .shadow(color: Color.black.opacity(0.11), radius: 4 * z, x: 0, y: 2 * z)
        }
    }
}

// MARK: - Conditional Drag Gesture Modifier

private struct ConditionalDragModifier<G: Gesture>: ViewModifier {
    let isEnabled: Bool
    let gesture: G

    @ViewBuilder
    func body(content: Content) -> some View {
        if isEnabled {
            content
                .contentShape(Rectangle())
                .gesture(gesture)
        } else {
            content
        }
    }
}

// MARK: - Text at Any Zoom

extension Text {
    /// Text at `size` × `zoom` that takes exactly `zoom` times the room it takes at 100%. The system font spaces small
    /// sizes wider and large ones tighter, so without this, titles were cut off and lines broke elsewhere at other zooms.
    @MainActor func zoomed(_ size: CGFloat, _ weight: Font.Weight, _ zoom: CGFloat, for string: String) -> Text {
        let text = font(.system(size: size * zoom, weight: weight))
        // Chinese, Japanese and Korean fonts have the same spacing at every size
        guard zoom != 1, !string.unicodeScalars.contains(where: { $0.value > 0x2E80 }) else { return text }
        return text.tracking(ZoomTracking.value(size: size, weight: weight, zoom: zoom))
    }
}

@MainActor private enum ZoomTracking {
    private struct Key: Hashable { let size: CGFloat, weight: Font.Weight, zoom: CGFloat }
    private static var known: [Key: CGFloat] = [:]

    static func value(size: CGFloat, weight: Font.Weight, zoom: CGFloat) -> CGFloat {
        let key = Key(size: size, weight: weight, zoom: zoom)
        if let value = known[key] { return value }
        let sample = "The quick brown fox jumps over a lazy dog" as NSString
        let font: NSFont.Weight = weight == .bold ? .bold : weight == .semibold ? .semibold : .regular
        func width(_ size: CGFloat) -> CGFloat { sample.size(withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: font)]).width }
        let value = (width(size) * zoom - width(size * zoom)) / CGFloat(sample.length)
        if known.count > 2000 { known.removeAll() } // a long pinch passes through many zooms
        known[key] = value
        return value
    }
}
