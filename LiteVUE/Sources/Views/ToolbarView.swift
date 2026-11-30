import SwiftUI

public struct ToolbarView: View {
    @ObservedObject public var viewModel: CanvasViewModel
    public let onSave: () -> Void
    public let onExport: () -> Void
    public let onImportVUE: () -> Void
    public let onLaunchPresentation: () -> Void
    public let onOpenHelp: () -> Void

    public init(
        viewModel: CanvasViewModel,
        onSave: @escaping () -> Void,
        onExport: @escaping () -> Void,
        onImportVUE: @escaping () -> Void,
        onLaunchPresentation: @escaping () -> Void,
        onOpenHelp: @escaping () -> Void
    ) {
        self.viewModel = viewModel
        self.onSave = onSave
        self.onExport = onExport
        self.onImportVUE = onImportVUE
        self.onLaunchPresentation = onLaunchPresentation
        self.onOpenHelp = onOpenHelp
    }

    public var body: some View {
        HStack(spacing: 8) {
            creationButtons
            Divider().frame(height: 22)
            toolButtons
            Divider().frame(height: 22)
            operationButtons
            Divider().frame(height: 22)
            undoRedoButtons
            Divider().frame(height: 22)
            zoomControls
            Divider().frame(height: 22)
            actionButtons
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(
            Capsule()
                .fill(Material.ultraThinMaterial)
                .shadow(color: Color.black.opacity(0.14), radius: 10, x: 0, y: 3)
        )
        .overlay(
            Capsule()
                .stroke(Color.white.opacity(0.20), lineWidth: 0.5)
        )
        .overlay(
            Capsule()
                .stroke(Color.black.opacity(0.10), lineWidth: 0.5)
        )
    }

    @ViewBuilder
    private var creationButtons: some View {
        Button(action: {
            let newID = viewModel.addNodeAtCenter()
            viewModel.editingNodeID = newID
        }) {
            // Icon + word when the toolbar has room; icon alone when the window is narrow (never a squeezed "C…")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 5) {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 12, weight: .bold))
                    Text("Concept")
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)
                        .fixedSize()
                }
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 14, weight: .bold))
            }
            .foregroundColor(.white)
            .padding(.horizontal, 11)
            .frame(height: 32)
            .background(
                Capsule()
                    .fill(Color.blue)
                    .shadow(color: Color.blue.opacity(0.35), radius: 3, x: 0, y: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add Concept")
        .onHover { h in
            if h {
                viewModel.setHoverHint(title: "Add Concept", shortcut: "⌘N", detail: "Spawn a new concept node at canvas center. Double-click canvas to create anywhere.", owner: "toolbar.addConcept")
            } else {
                viewModel.clearHoverHint(owner: "toolbar.addConcept")
            }
        }
    }

    @ViewBuilder
    private var toolButtons: some View {
        HStack(spacing: 5) {
            ForEach(ToolType.allCases) { tool in
                Button(action: {
                    viewModel.activeTool = tool
                }) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 7)
                            .fill(viewModel.activeTool == tool ? Color.blue.opacity(0.18) : Color.clear)
                        RoundedRectangle(cornerRadius: 7)
                            .stroke(viewModel.activeTool == tool ? Color.blue : Color.clear, lineWidth: 1.5)

                        Image(systemName: iconForTool(tool))
                            .font(.system(size: 14, weight: viewModel.activeTool == tool ? .semibold : .regular))
                            .foregroundColor(viewModel.activeTool == tool ? Color.blue : Color.primary.opacity(0.85))
                    }
                    .frame(width: 34, height: 32)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(hoverHintForTool(tool).title)
                .onHover { h in
                    let owner = "toolbar.tool.\(tool.rawValue)"
                    if h {
                        let hint = hoverHintForTool(tool)
                        viewModel.setHoverHint(title: hint.title, shortcut: hint.shortcut, detail: hint.detail, owner: owner)
                    } else {
                        viewModel.clearHoverHint(owner: owner)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var operationButtons: some View {
        HStack(spacing: 5) {
            Button(action: {
                viewModel.groupSelectedIntoContainer()
            }) {
                Image(systemName: "square.stack.3d.down.right")
                    .font(.system(size: 13))
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)
            .disabled(viewModel.selectedNodeIDs.isEmpty)
            .accessibilityLabel("Group into Container")
            .onHover { h in
                if h {
                    viewModel.setHoverHint(title: "Group into Container", shortcut: "⌘G", detail: "Bundle selected concepts into a container envelope.", owner: "toolbar.group")
                } else {
                    viewModel.clearHoverHint(owner: "toolbar.group")
                }
            }

            Button(action: {
                viewModel.ungroupSelected()
            }) {
                Image(systemName: "square.dashed")
                    .font(.system(size: 13))
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)
            .disabled(!viewModel.selectedNodeIDs.contains { viewModel.document.nodes[$0]?.isContainer == true })
            .accessibilityLabel("Ungroup Container")
            .onHover { h in
                if h {
                    viewModel.setHoverHint(title: "Ungroup Container", shortcut: "⇧⌘G", detail: "Dissolve container envelope and unpack nested children to root canvas.", owner: "toolbar.ungroup")
                } else {
                    viewModel.clearHoverHint(owner: "toolbar.ungroup")
                }
            }

            Button(action: {
                viewModel.duplicateSelected()
            }) {
                Image(systemName: "plus.square.on.square")
                    .font(.system(size: 13))
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)
            .disabled(viewModel.selectedNodeIDs.isEmpty)
            .accessibilityLabel("Duplicate")
            .onHover { h in
                if h {
                    viewModel.setHoverHint(title: "Duplicate", shortcut: "⌘D", detail: "Clone selected concepts, containers, and internal links.", owner: "toolbar.duplicate")
                } else {
                    viewModel.clearHoverHint(owner: "toolbar.duplicate")
                }
            }

            Button(action: {
                viewModel.deleteSelected()
            }) {
                Image(systemName: "trash")
                    .font(.system(size: 13))
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)
            .disabled(viewModel.selectedNodeIDs.isEmpty && viewModel.selectedLinkIDs.isEmpty)
            .accessibilityLabel("Delete Selection")
            .onHover { h in
                if h {
                    viewModel.setHoverHint(title: "Delete Selection", shortcut: "⌫", detail: "Remove selected nodes, containers, or links. Children are preserved when container is deleted.", owner: "toolbar.delete")
                } else {
                    viewModel.clearHoverHint(owner: "toolbar.delete")
                }
            }
        }
    }

    @ViewBuilder
    private var undoRedoButtons: some View {
        HStack(spacing: 5) {
            Button(action: { viewModel.undo() }) {
                Image(systemName: "arrow.uturn.backward")
                    .font(.system(size: 13))
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Undo")
            .onHover { h in
                if h {
                    viewModel.setHoverHint(title: "Undo", shortcut: "⌘Z", detail: "Revert the last canvas interaction or property modification.", owner: "toolbar.undo")
                } else {
                    viewModel.clearHoverHint(owner: "toolbar.undo")
                }
            }

            Button(action: { viewModel.redo() }) {
                Image(systemName: "arrow.uturn.forward")
                    .font(.system(size: 13))
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Redo")
            .onHover { h in
                if h {
                    viewModel.setHoverHint(title: "Redo", shortcut: "⇧⌘Z", detail: "Reapply previously undone canvas interaction.", owner: "toolbar.redo")
                } else {
                    viewModel.clearHoverHint(owner: "toolbar.redo")
                }
            }
        }
    }

    @ViewBuilder
    private var zoomControls: some View {
        HStack(spacing: 4) {
            Button(action: {
                withAnimation(.easeOut(duration: 0.15)) {
                    viewModel.zoomOut()
                }
            }) {
                Image(systemName: "minus")
                    .font(.system(size: 11, weight: .bold))
                    .frame(width: 26, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!viewModel.canZoomOut)
            .opacity(viewModel.canZoomOut ? 1.0 : 0.35)
            .accessibilityLabel("Zoom Out")
            .onHover { h in
                if h {
                    if viewModel.canZoomOut {
                        viewModel.setHoverHint(title: "Zoom Out", shortcut: "⌘-", detail: "Zoom out canvas viewport.", owner: "toolbar.zoomOut")
                    } else {
                        viewModel.setHoverHint(title: "Zoom Out (Disabled)", detail: "Zoom out is disabled because the concept map occupies less than 25% of the canvas at 100% zoom.", owner: "toolbar.zoomOut")
                    }
                } else {
                    viewModel.clearHoverHint(owner: "toolbar.zoomOut")
                }
            }

            Button(action: {
                withAnimation(.easeOut(duration: 0.15)) {
                    viewModel.zoomReset()
                }
            }) {
                Text("\(Int(round(viewModel.zoomScale * 100)))%")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .frame(width: 44, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Reset Zoom")
            .onHover { h in
                if h {
                    viewModel.setHoverHint(title: "Reset Zoom", shortcut: "⌘0", detail: "Reset canvas magnification to 100% and re-center origin.", owner: "toolbar.zoomReset")
                } else {
                    viewModel.clearHoverHint(owner: "toolbar.zoomReset")
                }
            }

            Button(action: {
                withAnimation(.easeOut(duration: 0.15)) {
                    viewModel.zoomIn()
                }
            }) {
                Image(systemName: "plus")
                    .font(.system(size: 11, weight: .bold))
                    .frame(width: 26, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Zoom In")
            .onHover { h in
                if h {
                    viewModel.setHoverHint(title: "Zoom In", shortcut: "⌘+", detail: "Zoom in canvas viewport.", owner: "toolbar.zoomIn")
                } else {
                    viewModel.clearHoverHint(owner: "toolbar.zoomIn")
                }
            }

            // Fit Screen
            Button(action: {
                withAnimation(.easeOut(duration: 0.15)) {
                    viewModel.zoomToFit()
                }
            }) {
                Image(systemName: "arrow.up.left.and.down.right.magnifyingglass")
                    .font(.system(size: 11, weight: .bold))
                    .frame(width: 30, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Fit All in Window")
            .onHover { h in
                if h {
                    viewModel.setHoverHint(title: "Fit All in Window", shortcut: "⌘1 / F", detail: "Scale and center canvas viewport so all concepts fit neatly inside the window (press ^⌘F for macOS Fullscreen).", owner: "toolbar.zoomFit")
                } else {
                    viewModel.clearHoverHint(owner: "toolbar.zoomFit")
                }
            }
        }
    }

    @ViewBuilder
    private var actionButtons: some View {
        HStack(spacing: 5) {
            // Save
            Button(action: onSave) {
                Image(systemName: "square.and.arrow.down")
                    .font(.system(size: 13))
                    .frame(width: 32, height: 32)
                    .background(RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(0.06)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Save Document")
            .onHover { h in
                if h {
                    viewModel.setHoverHint(title: "Save Document", shortcut: "⌘S", detail: "Save concept map to native JSON document (.lvue).", owner: "toolbar.save")
                } else {
                    viewModel.clearHoverHint(owner: "toolbar.save")
                }
            }

            // Export
            Button(action: onExport) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 13))
                    .frame(width: 32, height: 32)
                    .background(RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(0.06)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Export")
            .onHover { h in
                if h {
                    viewModel.setHoverHint(title: "Export", shortcut: "⌘E", detail: "Export 2x Retina PNG or Infinite-Resolution Vector PDF.", owner: "toolbar.export")
                } else {
                    viewModel.clearHoverHint(owner: "toolbar.export")
                }
            }

            // Import Tufts VUE
            Button(action: onImportVUE) {
                Image(systemName: "doc.badge.arrow.up")
                    .font(.system(size: 13))
                    .frame(width: 32, height: 32)
                    .background(RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(0.06)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Import Tufts VUE")
            .onHover { h in
                if h {
                    viewModel.setHoverHint(title: "Import Tufts VUE", shortcut: "⇧⌘I", detail: "Import legacy Tufts VUE XML concept map (.vue).", owner: "toolbar.importVUE")
                } else {
                    viewModel.clearHoverHint(owner: "toolbar.importVUE")
                }
            }

            // Fullscreen Present
            Button(action: onLaunchPresentation) {
                HStack(spacing: 5) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 10))
                    Text("Present")
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundColor(Color.white)
                .padding(.horizontal, 10)
                .frame(height: 32)
                .background(RoundedRectangle(cornerRadius: 7).fill(Color.blue))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Present Pathways")
            .onHover { h in
                if h {
                    viewModel.setHoverHint(title: "Present Pathways", shortcut: "⌘P", detail: "Walk through the map fullscreen, step by step along your pathway. Press P on a concept to add it. Navigate with Space or Arrows.", owner: "toolbar.present")
                } else {
                    viewModel.clearHoverHint(owner: "toolbar.present")
                }
            }

            // Toggle Inspector Sidebar
            Button(action: {
                withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                    viewModel.isInspectorVisible.toggle()
                }
            }) {
                Image(systemName: "sidebar.right")
                    .font(.system(size: 13))
                    .foregroundColor(viewModel.isInspectorVisible ? Color.blue : Color.secondary)
                    .frame(width: 32, height: 32)
                    .background(
                        RoundedRectangle(cornerRadius: 7)
                            .fill(viewModel.isInspectorVisible ? Color.blue.opacity(0.12) : Color.primary.opacity(0.06))
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Formatting Inspector")
            .onHover { h in
                if h {
                    viewModel.setHoverHint(title: "Formatting Inspector", shortcut: "⌘I", detail: "Show/hide formatting panel for shapes, colors, fonts, and container auto-layout.", owner: "toolbar.inspector")
                } else {
                    viewModel.clearHoverHint(owner: "toolbar.inspector")
                }
            }

            // Interactive Help & Quick Manual
            Button(action: onOpenHelp) {
                Image(systemName: "questionmark.circle.fill")
                    .font(.system(size: 17))
                    .foregroundColor(Color.blue)
                    .frame(width: 30, height: 32)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Quick Manual")
            .onHover { h in
                if h {
                    viewModel.setHoverHint(title: "Quick Manual", shortcut: "⌘?", detail: "Open LiteVUE Interactive Quick Operating Manual & Shortcuts.", owner: "toolbar.help")
                } else {
                    viewModel.clearHoverHint(owner: "toolbar.help")
                }
            }
        }
    }

    private func hoverHintForTool(_ tool: ToolType) -> HoverHint {
        switch tool {
        case .select:
            return HoverHint(title: "Select Tool", shortcut: "V", detail: "Select, transform, and marquee elements. Double-click canvas to create a square node.")
        case .node:
            return HoverHint(title: "Node Tool", shortcut: "N", detail: "Click canvas for standard node, or drag to draw custom size. Press Return for multiline text.")
        case .curvedLink:
            return HoverHint(title: "Curved Link Tool", shortcut: "L", detail: "Drag between nodes to connect with Bézier splines. Drop on empty canvas to quick-branch.")
        case .text:
            return HoverHint(title: "Text Tool", shortcut: "T", detail: "Click or drag to place a freeform multiline text note on the canvas.")
        case .pan:
            return HoverHint(title: "Pan Tool", shortcut: "H", detail: "Drag to navigate infinite canvas. Tip: hold Spacebar anytime for quick-pan.")
        }
    }

    private func iconForTool(_ tool: ToolType) -> String {
        switch tool {
        case .select: return "arrow.up.left"
        case .node: return "plus.square"
        case .curvedLink: return "point.topleft.down.to.point.bottomright.curvepath"
        case .text: return "textformat"
        case .pan: return "hand.raised.fill"
        }
    }
}
