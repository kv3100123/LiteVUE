import SwiftUI

public struct CanvasView: View {
    @ObservedObject public var viewModel: CanvasViewModel

    @State private var panDragStartOffset: CGPoint?
    @State private var marqueeStart: CGPoint?
    @State private var marqueeCurrent: CGPoint?
    @State private var dragInitialPositions: [UUID: CGPoint] = [:]
    @State private var pinchInitialScale: CGFloat? = nil
    @State private var isDuplicatingDrag: Bool = false
    @State private var isDragIgnoredForMarquee: Bool = false
    @State private var isMarqueeAdditive: Bool = false
    @State private var lastDragEndTime: TimeInterval = 0
    /// Plain reference: written on hover moves without re-rendering the canvas.
    @State private var gestureClock = CanvasGestureClock()

    public init(viewModel: CanvasViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                // 1. Subtle Dot Grid Background
                CanvasGridPattern(scale: viewModel.zoomScale, offset: viewModel.panOffset)
                    .background(Color(NSColor.windowBackgroundColor))
                    .frame(width: geo.size.width, height: geo.size.height)
                    .allowsHitTesting(false)

                // 2. Scaled & Panned Canvas Content (Top-Leading Anchored)
                ZStack(alignment: .topLeading) {
                    // Layer 1: Expanded Container Backgrounds & Headers (Rendered behind links)
                    ForEach(viewModel.cachedExpandedContainers) { node in
                        renderNodeView(for: node)
                    }

                    // Under the links, so arrow tips at a selected unit stay visible
                    ForEach((viewModel.cachedExpandedContainers + viewModel.cachedLeafAndCollapsedNodes).filter { viewModel.selectedNodeIDs.contains($0.id) }) { node in
                        SelectionGlowView(node: node, crowding: viewModel.selectionCrowding[node.id] ?? 0, zoom: viewModel.zoomScale)
                    }

                    ReviewMarksView(viewModel: viewModel, links: true)

                    // Layer 2: Links Layer (Rendered on top of container backgrounds so lines & labels are 100% visible and accessible)
                    ForEach(viewModel.cachedVisibleLinks) { item in
                        linkView(item, part: hasControls(item) ? .line : .all)
                        .opacity((viewModel.isDraggingNodes && (viewModel.activeDraggedNodeIDs.contains(item.sourceID) || viewModel.activeDraggedNodeIDs.contains(item.targetID))) ? 0.65 : 1.0)
                        .animation(.easeInOut(duration: 0.15), value: viewModel.isDraggingNodes)
                    }

                    // Active Connection Line (when user drags out a link from a node)
                    if let sourceID = viewModel.connectingSourceID,
                       let sourceNode = viewModel.document.nodes[sourceID],
                       let currentPt = viewModel.connectingCurrentPoint {
                        let startPt = GeometryMath.linkAnchor(for: sourceNode, toward: currentPt)
                        let isOverTarget = viewModel.hoveredTargetNodeID != nil
                        let targetEndPt: CGPoint = {
                            if let targetID = viewModel.hoveredTargetNodeID,
                               let targetNode = viewModel.document.nodes[targetID] {
                                return GeometryMath.linkAnchor(for: targetNode, toward: startPt)
                            } else {
                                return currentPt
                            }
                        }()

                        // Live preview line with glow
                        Path { path in
                            path.move(to: startPt * viewModel.zoomScale)
                            path.addLine(to: targetEndPt * viewModel.zoomScale)
                        }
                        .stroke(isOverTarget ? Color.cyan : Color.blue, style: StrokeStyle(lineWidth: isOverTarget ? 3.0 : 2.5, dash: [6, 4]))
                        .shadow(color: (isOverTarget ? Color.cyan : Color.blue).opacity(0.6), radius: 6)

                        // Arrowhead preview
                        ArrowHeadView(tip: targetEndPt * viewModel.zoomScale, tangent: (targetEndPt - startPt).normalized, color: isOverTarget ? Color.cyan : Color.blue)
                    }

                    // Layer 3: Leaf Nodes & Collapsed Containers (Rendered on top of links)
                    ForEach(viewModel.cachedLeafAndCollapsedNodes) { node in
                        renderNodeView(for: node)
                    }

                    // Where a unit lies over a line, the line shows through
                    ForEach(viewModel.cachedVisibleLinks.filter { !$0.hidden.isEmpty }) { item in
                        if let source = viewModel.document.nodes[item.sourceID], let target = viewModel.document.nodes[item.targetID] {
                            HiddenLineView(line: item, source: source, target: target, isSelected: viewModel.selectedLinkIDs.contains(item.id), zoom: viewModel.zoomScale)
                        }
                    }

                    // What somebody else changed (only while it is being reviewed), and what the person marked
                    ReviewMarksView(viewModel: viewModel, links: false)

                    // Words and handles of selected links: a unit over the middle of a line must not take their clicks
                    ForEach(viewModel.cachedVisibleLinks.filter(hasControls)) { item in
                        linkView(item, part: .controls)
                    }

                    // Layer 4: Resize handles of the selected nodes, above every node and link. No node's
                    // drag area can clip them and no other node can cover them, so each handle answers on
                    // its whole square, exactly where CanvasViewModel.resizeHandle(at:) says it is.
                    ForEach(resizeHandleNodes) { node in
                        NodeResizeHandlesView(
                            node: node,
                            zoomScale: viewModel.zoomScale,
                            onResizeStart: {
                                NSApp.keyWindow?.makeFirstResponder(nil)
                                viewModel.beginInteraction()
                            },
                            onResizeChanged: { newRect in
                                viewModel.notePointerDrag()
                                viewModel.updateNodeRect(id: node.id, rect: newRect)
                            },
                            onResizeEnded: {
                                viewModel.commitInteraction()
                            }
                        )
                        .offset(x: node.x * viewModel.zoomScale, y: node.y * viewModel.zoomScale)
                    }
                }
                // No scaleEffect: every node and link draws itself at the zoomed size, so text and lines
                // are rendered at screen resolution instead of a 100% picture being stretched (blur).
                .offset(x: viewModel.panOffset.x, y: viewModel.panOffset.y)

                // 3. Selection Marquee or Creation Drag-to-Size Box
                if let start = marqueeStart, let current = marqueeCurrent {
                    let rect = CGRect(
                        x: min(start.x, current.x),
                        y: min(start.y, current.y),
                        width: abs(current.x - start.x),
                        height: abs(current.y - start.y)
                    )

                    if viewModel.activeTool == .node || viewModel.activeTool == .text {
                        let isText = viewModel.activeTool == .text
                        let canvasW = Int(round(rect.width / viewModel.zoomScale))
                        let canvasH = Int(round(rect.height / viewModel.zoomScale))

                        RoundedRectangle(cornerRadius: isText ? 6 : 14)
                            .fill(Color(hex: isText ? LookTable.current.noteFill : LookTable.current.unitFill).opacity(0.35))
                            .overlay(
                                RoundedRectangle(cornerRadius: isText ? 6 : 14)
                                    .stroke(Color.blue, style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                            )
                            .overlay(
                                VStack {
                                    Spacer()
                                    HStack {
                                        Spacer()
                                        Text("\(canvasW) × \(canvasH) pt")
                                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                            .foregroundColor(.white)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Capsule().fill(Color.black.opacity(0.65)))
                                            .padding(4)
                                    }
                                }
                            )
                            .frame(width: max(rect.width, 4), height: max(rect.height, 4))
                            .offset(x: rect.minX, y: rect.minY)
                            .allowsHitTesting(false)
                    } else {
                        Rectangle()
                            .fill(Color.blue.opacity(0.12))
                            .overlay(
                                Rectangle()
                                    .stroke(Color.blue, style: StrokeStyle(lineWidth: 1.5, dash: [5, 3]))
                            )
                            .frame(width: rect.width, height: rect.height)
                            .offset(x: rect.minX, y: rect.minY)
                            .allowsHitTesting(false)
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .clipped()
            .contentShape(Rectangle())
            .simultaneousGesture(
                DragGesture(minimumDistance: 3, coordinateSpace: .local)
                    .onChanged { val in
                        handleCanvasDragChanged(val: val)
                    }
                    .onEnded { val in
                        handleCanvasDragEnded(val: val)
                    }
            )
            .simultaneousGesture(
                SpatialTapGesture(count: 2)
                    .onEnded { event in
                        handleCanvasDoubleTap(location: event.location)
                    }
            )
            .simultaneousGesture(
                SpatialTapGesture(count: 1)
                    .onEnded { event in
                        handleCanvasSingleTap(location: event.location)
                    }
            )
            .simultaneousGesture(
                MagnificationGesture()
                    .onChanged { val in
                        let base = pinchInitialScale ?? viewModel.zoomScale
                        if pinchInitialScale == nil {
                            pinchInitialScale = base
                        }
                        viewModel.setZoomScale(base * val)
                    }
                    .onEnded { _ in
                        pinchInitialScale = nil
                    }
            )
            .onContinuousHover { phase in
                switch phase {
                case .active(let loc):
                    let canvasPt = viewModel.screenToCanvas(point: loc)
                    updateResizeCursor(at: canvasPt)
                    if viewModel.connectingSourceID != nil {
                        viewModel.updateConnecting(to: canvasPt)
                    } else {
                        viewModel.updateLinkHover(at: canvasPt)
                    }
                case .ended:
                    gestureClock.isOverResizeHandle = false
                    viewModel.updateLinkHover(at: nil)
                }
            }
            .contextMenu {
                canvasContextMenu(viewportSize: geo.size)
            }
            .onAppear {
                if geo.size.width > 50 && geo.size.height > 50 && viewModel.viewportSize != geo.size {
                    viewModel.viewportSize = geo.size
                }
            }
            .onChange(of: geo.size) { _, newSize in
                if newSize.width > 50 && newSize.height > 50 && viewModel.viewportSize != newSize {
                    viewModel.viewportSize = newSize
                }
            }
        }
    }

    // MARK: - Link Rendering

    /// Selected links and the one being edited show words and handles above the units
    private func hasControls(_ item: RenderableLink) -> Bool {
        viewModel.selectedLinkIDs.contains(item.id) || viewModel.editingLinkID == item.id
    }

    private func linkView(_ item: RenderableLink, part: LinkView.Part) -> some View {
        LinkView(
            link: item.link,
            ends: item.ends,
            part: part,
            sourceNode: viewModel.document.nodes[item.sourceID],
            targetNode: viewModel.document.nodes[item.targetID],
            isSelected: viewModel.selectedLinkIDs.contains(item.id),
            isEditing: viewModel.editingLinkID == item.id,
            isHovered: viewModel.hoveredLinkID == item.id,
            zoomScale: viewModel.zoomScale,
            onStartEdit: {
                viewModel.selectLink(item.id, exclusive: true)
                viewModel.editingLinkID = item.id
            },
            onCancelEdit: {
                viewModel.cancelEditing()
            },
            onLabelChange: { newLabel in
                viewModel.updateLinkLabel(id: item.id, newLabel: newLabel)
            },
            onCurvatureChanged: { newOffset in
                viewModel.updateLinkCurvature(id: item.id, offset: newOffset)
            },
            onLoopMoved: { viewModel.moveLinkLoop(id: item.id, turningAt: $0) },
            onCurvatureDragStart: {
                viewModel.beginInteraction()
            },
            onCurvatureDragEnd: {
                viewModel.commitInteraction()
            },
            onStraighten: {
                viewModel.straightenLink(id: item.id)
            },
            onCycleArrow: {
                viewModel.cycleArrowState(for: item.id)
            },
            onChangeArrowState: { state in
                viewModel.updateLinkArrowState(id: item.id, arrowState: state)
            },
            onChangeColor: { hex in
                viewModel.updateLinkColor(id: item.id, strokeColorHex: hex)
            },
            onChangeWidth: { width in
                viewModel.updateLinkWidth(id: item.id, strokeWidth: width)
            },
            onToggleMark: {
                viewModel.selectLink(item.id, exclusive: true)
                viewModel.toggleMark()
            },
            onDelete: {
                viewModel.selectLink(item.id, exclusive: true)
                viewModel.deleteSelected()
            }
        )
    }

    // MARK: - Node Rendering

    @ViewBuilder
    private func renderNodeView(for node: NodeModel) -> some View {
        NodeView(
            node: node,
            isSelected: viewModel.selectedNodeIDs.contains(node.id),
            isBeingDragged: viewModel.isDraggingNodes && viewModel.activeDraggedNodeIDs.contains(node.id),
            isEditing: viewModel.editingNodeID == node.id,
            isCancelling: viewModel.isCancellingEdit,
            isHoveredDropTarget: viewModel.hoveredContainerID == node.id,
            isBlockedDropTarget: viewModel.blockedDropContainerID == node.id,
            isLinkToolActive: viewModel.activeTool == .curvedLink,
            isPanToolActive: viewModel.activeTool == .pan,
            isConnectionCandidate: viewModel.hoveredTargetNodeID == node.id,
            isLinkEnd: viewModel.selectedLinkEnds.contains(node.id),
            pathwayStep: viewModel.cachedPathwaySteps[node.id],
            zoomScale: viewModel.zoomScale,
            onSelect: { isShift in
                NSApp.keyWindow?.makeFirstResponder(nil)
                if viewModel.activeTool == .curvedLink {
                    handleLinkToolNodeClick(nodeID: node.id)
                } else {
                    let isToggle = isShift || NSEvent.modifierFlags.contains(.shift) || NSEvent.modifierFlags.contains(.command)
                    viewModel.selectNode(node.id, exclusive: !isToggle)
                }
            },
            onStartEdit: {
                viewModel.selectNode(node.id, exclusive: true)
                viewModel.editingNodeID = node.id
            },
            onDoubleClickEdit: {
                guard viewModel.acceptsDoubleClick(clickCount: Self.currentClickCount) else { return }
                viewModel.selectNode(node.id, exclusive: true)
                viewModel.editingNodeID = node.id
            },
            onCancelEdit: {
                viewModel.cancelEditing()
            },
            onMoveStart: {
                NSApp.keyWindow?.makeFirstResponder(nil)
                viewModel.isDraggingNodes = true
                viewModel.primaryDraggedNodeID = node.id
                viewModel.beginInteraction()

                let isOption = NSEvent.modifierFlags.contains(.option)
                if isOption {
                    isDuplicatingDrag = true
                    if !viewModel.selectedNodeIDs.contains(node.id) {
                        viewModel.selectNode(node.id, exclusive: true)
                    }
                    let clonedIDs = viewModel.duplicateSelected(offset: 0, addCopySuffix: false, recordUndo: false)
                    if let firstCloned = clonedIDs.first {
                        viewModel.primaryDraggedNodeID = firstCloned
                    }
                } else {
                    isDuplicatingDrag = false
                }

                dragInitialPositions = viewModel.getSelectedNodePositions()
            },
            onMove: { delta, screenPt in
                viewModel.notePointerDrag()
                if isDuplicatingDrag {
                    NSCursor.dragCopy.set()
                } else {
                    NSCursor.closedHand.set()
                }
                let mouseCanvasPt = viewModel.screenToCanvas(point: screenPt)
                viewModel.setNodePositions(initialPositions: dragInitialPositions, delta: delta, mouseCanvasPoint: mouseCanvasPt)
            },
            onMoveEnd: {
                isDuplicatingDrag = false
                dragInitialPositions = [:]
                viewModel.isDraggingNodes = false
                viewModel.endNodeMove()
                viewModel.commitInteraction()
                NSCursor.arrow.set()
            },
            onResize: { newSize in
                viewModel.updateNodeDimensions(id: node.id, width: newSize.width, height: newSize.height)
            },
            onAutoFit: {
                viewModel.autoFitNodeToLabel(id: node.id)
            },
            onAutoLayout: {
                viewModel.autoLayoutContainer(id: node.id)
            },
            onSetSize: { size in
                viewModel.updateNodeDimensions(id: node.id, width: size.width, height: size.height)
            },
            onStartConnecting: { startPt in
                viewModel.startConnecting(from: node.id, startPoint: startPt)
            },
            onUpdateConnecting: { screenPt in
                let canvasPt = viewModel.screenToCanvas(point: screenPt)
                viewModel.updateConnecting(to: canvasPt)
            },
            onFinishConnecting: { screenPt in
                handleLinkFinish(screenPt: screenPt, sourceID: node.id)
            },
            onToggleCollapse: {
                viewModel.toggleContainerCollapse(id: node.id)
            },
            onLabelChange: { newLabel in
                viewModel.updateNodeLabel(id: node.id, newLabel: newLabel)
            },
            onLiveChange: { newLabel in
                viewModel.updateNodeLabelLive(id: node.id, newLabel: newLabel)
            },
            onChangeShape: { shape in
                viewModel.updateNodeShape(id: node.id, shape: shape)
            },
            onChangeColor: { hex in
                viewModel.updateNodeColor(id: node.id, fillColorHex: hex)
            },
            onChangeFontSize: { size in
                viewModel.updateNodeFontSize(id: node.id, fontSize: size)
            },
            onGroupIntoContainer: {
                if !viewModel.selectedNodeIDs.contains(node.id) {
                    viewModel.selectNode(node.id, exclusive: false)
                }
                viewModel.groupSelectedIntoContainer()
            },
            onUngroup: {
                if !viewModel.selectedNodeIDs.contains(node.id) {
                    viewModel.selectNode(node.id, exclusive: true)
                }
                viewModel.ungroupSelected()
            },
            onDuplicate: {
                if !viewModel.selectedNodeIDs.contains(node.id) {
                    viewModel.selectNode(node.id, exclusive: true)
                }
                viewModel.duplicateSelected()
            },
            onTogglePathway: {
                if !viewModel.selectedNodeIDs.contains(node.id) {
                    viewModel.selectNode(node.id, exclusive: true)
                }
                viewModel.togglePathwayForSelection()
            },
            onToggleMark: {
                if !viewModel.selectedNodeIDs.contains(node.id) {
                    viewModel.selectNode(node.id, exclusive: true)
                }
                viewModel.toggleMark()
            },
            onDelete: {
                if !viewModel.selectedNodeIDs.contains(node.id) {
                    viewModel.selectNode(node.id, exclusive: true)
                }
                viewModel.deleteSelected()
            },
            onOpenResource: {
                viewModel.openResource(id: node.id)
            },
            onRemoveResource: {
                viewModel.setNodeResource(id: node.id, resource: nil)
            }
        )
        .offset(x: node.x * viewModel.zoomScale, y: node.y * viewModel.zoomScale)
    }

    /// The system click count of the mouse event being handled, when the current event is a mouse press or release.
    static var currentClickCount: Int? {
        guard let event = NSApp.currentEvent, event.type == .leftMouseDown || event.type == .leftMouseUp else { return nil }
        return event.clickCount
    }

    // MARK: - Resize Handles

    /// Selected, visible, expanded nodes: the ones that show resize handles.
    private var resizeHandleNodes: [NodeModel] {
        viewModel.resizeHandleNodeIDs.compactMap { viewModel.document.nodes[$0] }
    }

    /// The resize cursor shows exactly over a handle's press square. Re-applied on every move while over
    /// a handle, so a node's own hover cursor can never win; on leaving, the cursor of what lies beneath.
    private func updateResizeCursor(at canvasPt: CGPoint) {
        if let hit = viewModel.resizeHandle(at: canvasPt) {
            hit.handle.cursor.set()
            gestureClock.isOverResizeHandle = true
        } else if gestureClock.isOverResizeHandle {
            gestureClock.isOverResizeHandle = false
            (viewModel.isDraggableNode(at: canvasPt) ? NSCursor.pointingHand : NSCursor.arrow).set()
        }
    }

    // MARK: - Gesture Handlers

    private func handleCanvasSingleTap(location: CGPoint) {
        let now = Date().timeIntervalSinceReferenceDate
        // The release that ends a drag (move, resize, marquee) is not a click
        guard now - lastDragEndTime > 0.20, now - viewModel.lastPointerDragTime > 0.20 else { return }

        NSApp.keyWindow?.makeFirstResponder(nil)
        let canvasPt = viewModel.screenToCanvas(point: location)

        // If currently drawing a link, single tap completes the link or creates a connected node
        if viewModel.connectingSourceID != nil {
            if let targetID = viewModel.connectionTarget(at: canvasPt) {
                viewModel.finishConnecting(to: targetID)
            } else if viewModel.activeTool == .curvedLink {
                viewModel.finishConnectingToNewNode(at: canvasPt)
            } else {
                viewModel.cancelConnecting()
            }
            return
        }

        // Handles own their clicks; the link they belong to is already selected
        if viewModel.isControlHandle(at: canvasPt) {
            return
        }

        let isToggle = NSEvent.modifierFlags.contains(.shift) || NSEvent.modifierFlags.contains(.command)

        // The Link tool picks nodes: a click on a node starts a connection even beside a link
        if viewModel.activeTool == .curvedLink, let hitNodeID = viewModel.topmostNode(at: canvasPt) {
            handleLinkToolNodeClick(nodeID: hitNodeID)
            return
        }

        switch viewModel.hitTarget(at: canvasPt) {
        case .link(let hitLinkID):
            viewModel.selectLink(hitLinkID, exclusive: !isToggle)
            return
        case .node(let hitNodeID):
            viewModel.selectNode(hitNodeID, exclusive: !isToggle)
            return
        case .none:
            break
        }

        switch viewModel.activeTool {
        case .node:
            let newID = viewModel.addNode(at: canvasPt, label: "Concept")
            viewModel.activeTool = .select
            viewModel.editingNodeID = newID
        case .text:
            let newID = viewModel.addTextbox(at: canvasPt, text: "Note")
            viewModel.activeTool = .select
            viewModel.editingNodeID = newID
        case .curvedLink:
            viewModel.cancelConnecting()
            viewModel.clearSelection()
        case .select, .pan:
            if !isToggle {
                viewModel.clearSelection()
            }
        }
    }

    private func handleCanvasDoubleTap(location: CGPoint) {
        // Two quick drags, or two clicks far apart, are not a double-click (CanvasViewModel.acceptsDoubleClick)
        guard viewModel.acceptsDoubleClick(clickCount: Self.currentClickCount) else { return }
        NSApp.keyWindow?.makeFirstResponder(nil)
        let canvasPt = viewModel.screenToCanvas(point: location)

        // Double-clicking the curvature handle straightens the curve; it is not a label edit
        if viewModel.isControlHandle(at: canvasPt) {
            return
        }

        let hit = viewModel.hitTarget(at: canvasPt)
        let isEditingSomething = viewModel.editingLinkID != nil || viewModel.editingNodeID != nil

        switch hit {
        case .link(let hitLinkID):
            // Double-clicking a link edits it, moving straight across from any open editor
            if viewModel.editingLinkID != hitLinkID {
                viewModel.selectLink(hitLinkID, exclusive: true)
                viewModel.editingLinkID = hitLinkID
            }
            return
        case .node(let hitNodeID):
            if viewModel.editingNodeID != hitNodeID {
                viewModel.selectNode(hitNodeID, exclusive: true)
                viewModel.editingLinkID = nil
                viewModel.editingNodeID = hitNodeID
            }
            return
        case .none:
            // Double-clicking away from an open editor commits it and never creates a new node
            if isEditingSomething {
                viewModel.editingLinkID = nil
                viewModel.editingNodeID = nil
                return
            }
        }

        let isOption = NSEvent.modifierFlags.contains(.option)
        let newID: UUID
        if isOption {
            newID = viewModel.addSquare(at: canvasPt, label: "Concept", side: 80)
        } else {
            newID = viewModel.addNode(at: canvasPt, label: "Concept")
        }
        viewModel.editingNodeID = newID
    }

    private func handleCanvasDragChanged(val: DragGesture.Value) {
        viewModel.notePointerDrag()
        if panDragStartOffset == nil && marqueeStart == nil {
            NSApp.keyWindow?.makeFirstResponder(nil)
        }
        if viewModel.activeTool == .pan {
            NSCursor.closedHand.set()
            if panDragStartOffset == nil {
                panDragStartOffset = viewModel.panOffset
            }
            if let start = panDragStartOffset {
                viewModel.panOffset = CGPoint(
                    x: start.x + val.translation.width,
                    y: start.y + val.translation.height
                )
            }
        } else if viewModel.activeTool == .select || viewModel.activeTool == .node || viewModel.activeTool == .text {
            if isDragIgnoredForMarquee {
                return
            }
            let isForceMarquee = NSEvent.modifierFlags.contains(.shift)
            if !isForceMarquee {
                let canvasStartPt = viewModel.screenToCanvas(point: val.startLocation)
                if viewModel.primaryDraggedNodeID != nil || viewModel.isDraggableNode(at: canvasStartPt) || viewModel.isControlHandle(at: canvasStartPt) {
                    // Dragging started on a node, container header or handle: that view owns this drag, so no marquee
                    isDragIgnoredForMarquee = true
                    return
                }
            }
            if marqueeStart == nil {
                marqueeStart = val.startLocation
                isMarqueeAdditive = isForceMarquee
            }
            marqueeCurrent = val.location
        }
    }

    private func handleCanvasDragEnded(val: DragGesture.Value) {
        lastDragEndTime = Date().timeIntervalSinceReferenceDate
        isDragIgnoredForMarquee = false

        if viewModel.activeTool == .pan {
            panDragStartOffset = nil
            NSCursor.openHand.set()
        } else if viewModel.activeTool == .select || viewModel.activeTool == .node || viewModel.activeTool == .text {
            if let start = marqueeStart {
                let current = val.location
                let screenRect = CGRect(
                    x: min(start.x, current.x),
                    y: min(start.y, current.y),
                    width: abs(current.x - start.x),
                    height: abs(current.y - start.y)
                )
                if screenRect.width >= 10 || screenRect.height >= 10 {
                    let p1 = viewModel.screenToCanvas(point: CGPoint(x: screenRect.minX, y: screenRect.minY))
                    let p2 = viewModel.screenToCanvas(point: CGPoint(x: screenRect.maxX, y: screenRect.maxY))
                    let canvasRect = CGRect(
                        x: min(p1.x, p2.x),
                        y: min(p1.y, p2.y),
                        width: abs(p2.x - p1.x),
                        height: abs(p2.y - p1.y)
                    )

                    let isShift = NSEvent.modifierFlags.contains(.shift)
                    if viewModel.activeTool == .node {
                        let finalW = isShift ? max(canvasRect.width, canvasRect.height) : canvasRect.width
                        let finalH = isShift ? finalW : canvasRect.height
                        let newID = viewModel.addNode(
                            at: CGPoint(x: canvasRect.minX + finalW / 2.0, y: canvasRect.minY + finalH / 2.0),
                            label: "Concept",
                            shape: .roundedRect,
                            fillColor: LookTable.current.unitFill,
                            width: max(finalW, 40),
                            height: max(finalH, 24)
                        )
                        viewModel.activeTool = .select
                        viewModel.editingNodeID = newID
                    } else if viewModel.activeTool == .text {
                        let finalW = isShift ? max(canvasRect.width, canvasRect.height) : canvasRect.width
                        let finalH = isShift ? finalW : canvasRect.height
                        let newID = viewModel.addTextbox(
                            at: CGPoint(x: canvasRect.minX + finalW / 2.0, y: canvasRect.minY + finalH / 2.0),
                            text: "Note",
                            width: max(finalW, 40),
                            height: max(finalH, 24)
                        )
                        viewModel.activeTool = .select
                        viewModel.editingNodeID = newID
                    } else {
                        let isOption = NSEvent.modifierFlags.contains(.option)
                        if isOption {
                            let side = max(canvasRect.width, canvasRect.height)
                            let newID = viewModel.addSquare(
                                at: CGPoint(x: canvasRect.minX + side / 2.0, y: canvasRect.minY + side / 2.0),
                                side: max(side, 40)
                            )
                            viewModel.editingNodeID = newID
                        } else {
                            let isAdditive = isMarqueeAdditive || isShift || NSEvent.modifierFlags.contains(.command)
                            viewModel.selectNodesInRect(canvasRect, exclusive: !isAdditive)
                        }
                    }
                }
            }
            marqueeStart = nil
            marqueeCurrent = nil
            isMarqueeAdditive = false
        }
    }

    private func handleLinkFinish(screenPt: CGPoint, sourceID: UUID) {
        let canvasPt = viewModel.screenToCanvas(point: screenPt)
        let targetID = viewModel.connectionTarget(at: canvasPt)
        if let targetID = targetID {
            viewModel.finishConnecting(to: targetID)
        } else {
            if let source = viewModel.document.nodes[sourceID],
               canvasPt.distance(to: source.center) > 35.0 && viewModel.activeTool == .curvedLink {
                viewModel.finishConnectingToNewNode(at: canvasPt)
            } else {
                viewModel.cancelConnecting()
            }
        }
    }

    private func handleLinkToolNodeClick(nodeID: UUID) {
        if let sourceID = viewModel.connectingSourceID {
            if sourceID != nodeID {
                viewModel.finishConnecting(to: nodeID)
                viewModel.activeTool = .select
            }
        } else {
            if let node = viewModel.document.nodes[nodeID] {
                viewModel.startConnecting(from: nodeID, startPoint: node.center)
            }
        }
    }

    @ViewBuilder
    private func canvasContextMenu(viewportSize: CGSize) -> some View {
        Button {
            viewModel.cutSelected()
        } label: {
            Label("Cut", systemImage: "scissors")
        }
        .keyboardShortcut("x", modifiers: .command)
        .disabled(viewModel.selectedNodeIDs.isEmpty)

        Button {
            viewModel.copySelected()
        } label: {
            Label("Copy", systemImage: "doc.on.doc")
        }
        .keyboardShortcut("c", modifiers: .command)
        .disabled(viewModel.selectedNodeIDs.isEmpty)

        Button {
            viewModel.paste(targetPosition: viewModel.viewportCenter(in: viewportSize))
        } label: {
            Label("Paste", systemImage: "doc.on.clipboard")
        }
        .keyboardShortcut("v", modifiers: .command)
        .disabled(!viewModel.hasClipboardContent)

        Divider()

        if let selectedLinkID = viewModel.selectedLinkIDs.first,
           let link = viewModel.document.links[selectedLinkID] {
            Text("Link: \(link.label.isEmpty ? "Relationship" : link.label)")
                .font(.system(size: 11, weight: .bold))

            Button {
                viewModel.editingLinkID = link.id
            } label: {
                Label("Edit Link Label", systemImage: "character.cursor.ibeam")
            }

            Menu {
                Button { viewModel.updateLinkColor(id: link.id, strokeColorHex: "#64748B") } label: { Label("Slate Gray", systemImage: "circle.fill") }
                Button { viewModel.updateLinkColor(id: link.id, strokeColorHex: "#2563EB") } label: { Label("VUE Blue", systemImage: "circle.fill") }
                Button { viewModel.updateLinkColor(id: link.id, strokeColorHex: "#059669") } label: { Label("Emerald Green", systemImage: "circle.fill") }
                Button { viewModel.updateLinkColor(id: link.id, strokeColorHex: "#D97706") } label: { Label("Amber Orange", systemImage: "circle.fill") }
                Button { viewModel.updateLinkColor(id: link.id, strokeColorHex: "#DC2626") } label: { Label("Crimson Red", systemImage: "circle.fill") }
                Button { viewModel.updateLinkColor(id: link.id, strokeColorHex: "#7C3AED") } label: { Label("Purple", systemImage: "circle.fill") }
            } label: {
                Label("Stroke Color", systemImage: "paintpalette")
            }

            Menu {
                Button { viewModel.updateLinkWidth(id: link.id, strokeWidth: 1.0) } label: { Label("Thin (1pt)", systemImage: "lineweight") }
                Button { viewModel.updateLinkWidth(id: link.id, strokeWidth: 2.0) } label: { Label("Standard (2pt)", systemImage: "lineweight") }
                Button { viewModel.updateLinkWidth(id: link.id, strokeWidth: 3.0) } label: { Label("Medium (3pt)", systemImage: "lineweight") }
                Button { viewModel.updateLinkWidth(id: link.id, strokeWidth: 4.0) } label: { Label("Thick (4pt)", systemImage: "lineweight") }
            } label: {
                Label("Thickness", systemImage: "lineweight")
            }

            Button {
                viewModel.cycleArrowState(for: link.id)
            } label: {
                Label("Cycle Arrow Direction", systemImage: "arrow.triangle.swap")
            }

            Button {
                viewModel.straightenLink(id: link.id)
            } label: {
                Label("Straighten Link", systemImage: "line.diagonal")
            }

            Divider()

            Button(role: .destructive) {
                viewModel.deleteSelected()
            } label: {
                Label("Delete Link", systemImage: "trash")
            }
            .keyboardShortcut(.delete, modifiers: [])

            Divider()
        }

        Button {
            _ = viewModel.addNodeAtCenter(in: viewportSize)
        } label: {
            Label("New Concept Node", systemImage: "plus.circle")
        }
        .keyboardShortcut("n", modifiers: .command)

        Button {
            _ = viewModel.addSquareAtCenter(in: viewportSize, side: 80)
        } label: {
            Label("New Concept Square (80×80)", systemImage: "square")
        }

        Button {
            let center = viewModel.viewportCenter(in: viewportSize)
            let newID = viewModel.addTextbox(at: center, text: "Note")
            viewModel.selectNode(newID, exclusive: true)
            viewModel.editingNodeID = newID
        } label: {
            Label("New Text Note", systemImage: "note.text")
        }

        if !viewModel.selectedNodeIDs.isEmpty {
            Button {
                viewModel.groupSelectedIntoContainer()
            } label: {
                Label("Group Selected into Container", systemImage: "square.stack.3d.down.right")
            }
            .keyboardShortcut("g", modifiers: .command)
        }

        Button {
            _ = viewModel.addNodeAtCenter(in: viewportSize, isContainer: true)
        } label: {
            Label("New Container Group", systemImage: "square.stack.3d.down.right")
        }

        Divider()

        Button {
            viewModel.selectAll()
        } label: {
            Label("Select All", systemImage: "selection.pin.in.out")
        }
        .keyboardShortcut("a", modifiers: .command)

        Divider()

        Button {
            withAnimation(.easeOut(duration: 0.15)) { viewModel.zoomReset() }
        } label: {
            Label("Reset Zoom 100%", systemImage: "arrow.up.left.and.down.right.and.arrow.up.right.and.down.left")
        }
        .keyboardShortcut("0", modifiers: .command)

        Button {
            withAnimation(.easeOut(duration: 0.15)) { viewModel.zoomToFit(viewportSize: viewportSize) }
        } label: {
            Label("Fit All in Window", systemImage: "viewfinder")
        }
        .keyboardShortcut("1", modifiers: .command)
    }
}

// MARK: - Canvas Grid Pattern View

struct CanvasGridPattern: View {
    let scale: CGFloat
    let offset: CGPoint

    var body: some View {
        Canvas(rendersAsynchronously: true) { context, size in
            let spacing: CGFloat = 30.0 * scale
            guard spacing > 8 else { return }

            let startX = offset.x.truncatingRemainder(dividingBy: spacing)
            let startY = offset.y.truncatingRemainder(dividingBy: spacing)

            var gridPath = Path()
            var x = startX > 0 ? startX - spacing : startX
            while x < size.width + spacing {
                var y = startY > 0 ? startY - spacing : startY
                while y < size.height + spacing {
                    // 2x2 pt rects avoid Bézier ellipse tessellation across ~1,400 dots at 120Hz pan
                    gridPath.addRect(CGRect(x: x, y: y, width: 2, height: 2))
                    y += spacing
                }
                x += spacing
            }
            context.fill(gridPath, with: .color(Color.primary.opacity(0.12)))
        }
    }
}



/// Gesture bookkeeping the canvas reads but never draws: a class, so updates do not re-render.
final class CanvasGestureClock {
    var isOverResizeHandle = false
}
