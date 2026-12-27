import SwiftUI
import AppKit

public struct InspectorView: View {
    @ObservedObject public var viewModel: CanvasViewModel

    private let colorSwatches = [
        "#D5E3F8", "#A9CE97", "#D7F1CA", "#F2AE45", "#FEF08A", "#FFFFFF", "#3B82F6", "#475569"
    ]

    public init(viewModel: CanvasViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                if viewModel.selectedNodeIDs.count > 1 {
                    multiNodeInspector(count: viewModel.selectedNodeIDs.count)
                } else if let selectedNodeID = viewModel.selectedNodeIDs.first,
                   let node = viewModel.document.nodes[selectedNodeID] {
                    // Node Inspector
                    nodeInspector(node: node)
                } else if let selectedLinkID = viewModel.selectedLinkIDs.first,
                          let link = viewModel.document.links[selectedLinkID] {
                    // Link Inspector
                    linkInspector(link: link)
                } else {
                    // Map Overview
                    mapOverview()
                }
                Spacer(minLength: 20)
            }
            .padding(16)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            NSApp.keyWindow?.makeFirstResponder(nil)
        }
        .frame(width: 280)
        .background(Color(nsColor: .windowBackgroundColor))
        .overlay(
            Rectangle()
                .frame(width: 1)
                .foregroundColor(Color.black.opacity(0.12)),
            alignment: .leading
        )
    }

    // MARK: - Node Inspector View

    @ViewBuilder
    private func nodeInspector(node: NodeModel) -> some View {
        Text(node.isContainer ? (node.isTextNote && node.shape == .rectangle ? "Text Note Container Inspector" : "Container Inspector") : (node.shape == .rectangle ? "Note Inspector" : "Concept Inspector"))
            .font(.system(size: 13, weight: .bold))
            .foregroundColor(Color.primary)

        Divider()

        // Content with Cursor-Aware Line Formatting and Visual ⏎ Line Break Indicators
        InspectorNodeContentSection(node: node, viewModel: viewModel)
            .id(node.id)

        // Meaning: what the unit is. Its shape and colour follow from LookTable.
        VStack(alignment: .leading, spacing: 6) {
            Text("Meaning")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(Color.secondary)
            HStack(spacing: 8) {
                if !node.isContainer && !node.isTextNote { meaningPicker("Kind", group: "kind", node: node) }
                meaningPicker("Status", group: "status", node: node)
            }
        }

        // Visual Geometric Shape Picker (Supports all 5 shapes including Rectangle)
        if !node.isContainer && !node.isTextNote {
            VStack(alignment: .leading, spacing: 6) {
                Text("Shape")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(Color.secondary)

                HStack(spacing: 8) {
                    ForEach(NodeShapeType.allCases, id: \.self) { shape in
                        Button(action: {
                            viewModel.updateNodeShape(id: node.id, shape: shape)
                        }) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(node.shape == shape ? Color.blue.opacity(0.18) : Color.primary.opacity(0.04))
                                    .frame(width: 40, height: 32)
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(node.shape == shape ? Color.blue : Color.primary.opacity(0.15), lineWidth: node.shape == shape ? 1.5 : 0.8)
                                    .frame(width: 40, height: 32)

                                shapeGlyph(for: shape, isSelected: node.shape == shape)
                            }
                        }
                        .buttonStyle(.plain)
                        .help(shapeTitle(for: shape))
                    }
                }
            }
        }

        // Fill Color Swatches
        VStack(alignment: .leading, spacing: 6) {
            Text("Fill Color")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(Color.secondary)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                ForEach(colorSwatches, id: \.self) { hex in
                    Circle()
                        .fill(Color(hex: hex))
                        .frame(width: 24, height: 24)
                        .overlay(Circle().stroke(node.fillColorHex.uppercased() == hex.uppercased() ? Color.primary : Color.clear, lineWidth: 2))
                        .shadow(radius: 1)
                        .onTapGesture {
                            viewModel.updateNodeColor(id: node.id, fillColorHex: hex)
                        }
                }
            }
        }

        markSection(id: node.id, mark: node.mark)

        // Link / File attached to the node (VUE resources)
        VStack(alignment: .leading, spacing: 4) {
            Text("Link or File")
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(Color.secondary)
            HStack(spacing: 6) {
                TextField("https://… or a file", text: Binding(
                    get: { node.resource ?? "" },
                    set: { viewModel.setNodeResource(id: node.id, resource: $0, coalesce: true) }
                ))
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 11))
                Button {
                    viewModel.openResource(id: node.id)
                } label: {
                    Image(systemName: "arrow.up.right.square")
                }
                .help("Open the link or file")
                .disabled(node.resourceURL == nil)
                Button {
                    let panel = NSOpenPanel()
                    panel.canChooseFiles = true
                    panel.canChooseDirectories = true
                    panel.allowsMultipleSelection = false
                    if panel.runModal() == .OK, let url = panel.url {
                        viewModel.setNodeResource(id: node.id, resource: url.path)
                    }
                } label: {
                    Image(systemName: "folder")
                }
                .help("Choose a file to attach")
            }
            .controlSize(.small)
        }

        // Font Level: 5 levels; dropping into a container steps the dropped text down once
        let chosenFont = node.fontSize // what is shown is what you edit; edits never touch other nodes
        let chosenLevel = FontLevel.level(for: chosenFont)
        let shownLevel = FontLevel.level(for: node.fontSize)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Font Level")
                Spacer()
                Text("\(FontLevel.name(for: chosenLevel)) · \(Int(chosenFont)) pt")
                    .monospacedDigit()
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundColor(Color.secondary)

            HStack(spacing: 4) {
                ForEach(Array(FontLevel.pickable), id: \.self) { level in
                    Button {
                        viewModel.setFontLevel(level, for: [node.id])
                    } label: {
                        Text(FontLevel.name(for: level))
                            .font(.system(size: 7 + CGFloat(level), weight: level == chosenLevel ? .bold : .regular))
                            .frame(maxWidth: .infinity, minHeight: 24)
                            .background(
                                RoundedRectangle(cornerRadius: 5)
                                    .fill(level == chosenLevel ? Color.accentColor.opacity(0.22) : Color.primary.opacity(0.05))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 5)
                                    .stroke(level == shownLevel && shownLevel != chosenLevel ? Color.orange : Color.clear, lineWidth: 1.5)
                            )
                    }
                    .buttonStyle(.plain)
                    .help("\(FontLevel.name(for: level)): \(Int(FontLevel.defaultSize(for: level))) pt")
                }
            }

            // Fine-tune stays inside the chosen level's band so the level order never breaks
            let band = FontLevel.band(for: chosenLevel)
            HStack(spacing: 6) {
                Text("Fine-tune")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
                Spacer()
                Button {
                    viewModel.updateNodeFontSize(id: node.id, fontSize: max(band.lowerBound, chosenFont - 1))
                } label: { Image(systemName: "minus") }
                .disabled(chosenFont <= band.lowerBound)
                Text("\(Int(band.lowerBound))–\(Int(band.upperBound)) pt")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
                    .monospacedDigit()
                Button {
                    viewModel.updateNodeFontSize(id: node.id, fontSize: min(band.upperBound, max(band.lowerBound, chosenFont) + 1))
                } label: { Image(systemName: "plus") }
                .disabled(chosenFont >= band.upperBound)
            }
            .controlSize(.small)

            if let explanation = viewModel.fontLevelExplanation(for: node.id) {
                Text(explanation)
                    .font(.system(size: 10))
                    .foregroundColor(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }

        // Dimensions & Sizing
        VStack(alignment: .leading, spacing: 6) {
            Text("Dimensions & Size")
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(Color.secondary)

            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    Text("W").font(.system(size: 10, weight: .bold)).foregroundColor(.secondary)
                    TextField("Width", text: Binding(
                        get: { "\(Int(node.width))" },
                        set: {
                            if let val = Double($0), val > 0 {
                                viewModel.updateNodeDimensions(id: node.id, width: CGFloat(val), height: node.height)
                            }
                        }
                    ))
                    .textFieldStyle(.roundedBorder)
                }

                HStack(spacing: 4) {
                    Text("H").font(.system(size: 10, weight: .bold)).foregroundColor(.secondary)
                    TextField("Height", text: Binding(
                        get: { "\(Int(node.height))" },
                        set: {
                            if let val = Double($0), val > 0 {
                                viewModel.updateNodeDimensions(id: node.id, width: node.width, height: CGFloat(val))
                            }
                        }
                    ))
                    .textFieldStyle(.roundedBorder)
                }
            }

            // Quick box presets. A container with children sizes itself to its contents, so it uses Auto-Fit instead.
            if !(node.isContainer && !node.childIDs.isEmpty) {
                HStack(spacing: 6) {
                    ForEach([("Compact", CGFloat(85), CGFloat(34)), ("Standard", 115, 44), ("Wide", 160, 56)], id: \.0) { preset in
                        Button(preset.0) {
                            viewModel.updateNodeDimensions(id: node.id, width: preset.1, height: preset.2)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .frame(maxWidth: .infinity)
                    }
                }
            }

            // Container Header Toggle (Allows any node to become an explicit container)
            Toggle("Container Header", isOn: Binding(
                get: { node.isContainer },
                set: { newVal in viewModel.setNodeIsContainer(id: node.id, isContainer: newVal) }
            ))
            .font(.system(size: 11, weight: .medium))
            .padding(.top, 4)
            .onHover { h in
                if h {
                    viewModel.setHoverHint(title: "Container Header", detail: "Toggle container header bar, title, and collapse controls on this concept.", owner: "inspector.containerHeader")
                } else {
                    viewModel.clearHoverHint(owner: "inspector.containerHeader")
                }
            }

            if node.isContainer {
                VStack(spacing: 10) {
                    Button {
                        viewModel.autoFitSelectedNodes(nodeIDs: [node.id])
                    } label: {
                        HStack {
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                            Text("Auto-Fit Container (⇧F)")
                        }
                        .font(.system(size: 12, weight: .medium))
                        .padding(.vertical, 3)
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.regular)
                    .onHover { h in
                        if h {
                            viewModel.setHoverHint(title: "Auto-Fit Container", shortcut: "⇧F", detail: "Tight-fit container bounding box to enclose all child nodes without clipping.", owner: "inspector.autoFitContainer")
                        } else {
                            viewModel.clearHoverHint(owner: "inspector.autoFitContainer")
                        }
                    }

                    Button {
                        viewModel.autoLayoutSelected(nodeIDs: [node.id])
                    } label: {
                        HStack {
                            Image(systemName: "square.grid.2x2")
                            Text("Auto-Layout Children (⇧A)")
                        }
                        .font(.system(size: 12, weight: .medium))
                        .padding(.vertical, 3)
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.regular)
                    .onHover { h in
                        if h {
                            viewModel.setHoverHint(title: "Auto-Layout Children", shortcut: "⇧A", detail: "Automatically organize nested children in a clean multi-column grid.", owner: "inspector.autoLayoutChildren")
                        } else {
                            viewModel.clearHoverHint(owner: "inspector.autoLayoutChildren")
                        }
                    }
                }
                .padding(.top, 2)
            } else {
                VStack(spacing: 10) {
                    Button {
                        viewModel.autoFitSelectedNodes(nodeIDs: [node.id])
                    } label: {
                        HStack {
                            Image(systemName: "arrow.up.left.and.down.right.and.arrow.up.right.and.down.left")
                            Text("Auto-Fit to Text (⇧F)")
                        }
                        .font(.system(size: 12, weight: .medium))
                        .padding(.vertical, 3)
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.regular)
                    .onHover { h in
                        if h {
                            viewModel.setHoverHint(title: "Auto-Fit to Text", shortcut: "⇧F", detail: "Resize node dimensions to fit multiline label text.", owner: "inspector.autoFitText")
                        } else {
                            viewModel.clearHoverHint(owner: "inspector.autoFitText")
                        }
                    }

                    if node.parentID != nil {
                        Button {
                            viewModel.autoLayoutSelected(nodeIDs: [node.id])
                        } label: {
                            HStack {
                                Image(systemName: "square.grid.2x2")
                                Text("Auto-Layout Container (⇧A)")
                            }
                            .font(.system(size: 12, weight: .medium))
                            .padding(.vertical, 3)
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.regular)
                        .onHover { h in
                            if h {
                                viewModel.setHoverHint(title: "Auto-Layout Container", shortcut: "⇧A", detail: "Organize parent container's children in a neat multi-column grid.", owner: "inspector.autoLayoutParent")
                            } else {
                                viewModel.clearHoverHint(owner: "inspector.autoLayoutParent")
                            }
                        }
                    }
                }
                .padding(.top, 2)
            }
        }

        pathwayStepSection(node: node)
    }

    /// "Look at this": an orange frame on the canvas with the person's words, also told to an AI that reads the map.
    @ViewBuilder
    private func markSection(id: UUID, mark: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle("Mark as worth a look (M)", isOn: Binding(get: { mark != nil }, set: { viewModel.setMark(id: id, to: $0 ? "" : nil) }))
                .toggleStyle(.checkbox)
                .font(.system(size: 11, weight: .medium))
            if let mark {
                TextField("Why? For example: is this still true?", text: Binding(get: { mark }, set: { viewModel.setMark(id: id, to: $0) }))
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 11))
            }
        }
        .controlSize(.small)
    }

    private func meaningPicker(_ title: String, group: String, node: NodeModel) -> some View {
        // A text note is made with the text tool, not by retagging a unit
        let tags = LookTable.current.tags(in: group).filter { $0 != "note" }
        return Picker(title, selection: Binding(
            get: { node.tags.first { LookTable.current.group(of: $0) == group } ?? "" },
            set: { viewModel.setTag(id: node.id, group: group, to: $0.isEmpty ? nil : $0) }
        )) {
            Text("No \(title.lowercased())").tag("")
            ForEach(tags, id: \.self) { Text($0.capitalized).tag($0) }
        }
        .labelsHidden()
        .controlSize(.small)
        .accessibilityLabel(title)
    }

    // MARK: - Pathway Authoring

    private func pathwayTitle(of entry: PathwayEntry) -> String {
        guard let node = viewModel.document.nodes[entry.nodeID] else { return "Missing concept" }
        let firstLine = node.label.components(separatedBy: "\n").first { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        return (firstLine ?? node.label).strippedFormattingPrefix
    }

    private func pathwayIconButton(_ systemImage: String, help: String, disabled: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 10, weight: .semibold))
                .frame(width: 18, height: 18)
        }
        .buttonStyle(.borderless)
        .disabled(disabled)
        .help(help)
    }

    /// This concept's place on the pathway, shown with the concept it belongs to.
    @ViewBuilder
    private func pathwayStepSection(node: NodeModel) -> some View {
        let entries = viewModel.activePathway?.entries ?? []

        Divider()

        if let index = entries.firstIndex(where: { $0.nodeID == node.id }) {
            let entry = entries[index]
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 2) {
                    Text("Pathway Step \(index + 1) of \(entries.count)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(Color.secondary)
                    Spacer()
                    pathwayIconButton("chevron.up", help: "Move earlier", disabled: index == 0) {
                        viewModel.movePathwayEntry(id: entry.id, by: -1)
                    }
                    pathwayIconButton("chevron.down", help: "Move later", disabled: index == entries.count - 1) {
                        viewModel.movePathwayEntry(id: entry.id, by: 1)
                    }
                    pathwayIconButton("xmark", help: "Remove from pathway") {
                        viewModel.removeFromPathway(nodeID: node.id)
                    }
                }

                TextField("Caption shown at this step", text: Binding(
                    get: { entry.notes },
                    set: { viewModel.updatePathwayNotes(entryID: entry.id, notes: $0) }
                ), axis: .vertical)
                .lineLimit(2...6)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.04)))
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(Color.primary.opacity(0.12), lineWidth: 0.8)
                )
            }
        } else {
            Button {
                viewModel.addToPathway(nodeIDs: [node.id])
            } label: {
                Label("Add to Pathway (P)", systemImage: "point.topleft.down.to.point.bottomright.curvepath")
                    .font(.system(size: 12, weight: .medium))
                    .frame(maxWidth: .infinity)
            }
            .controlSize(.regular)
        }
    }

    /// The whole pathway, shown when nothing is selected.
    @ViewBuilder
    private func pathwayOverviewSection() -> some View {
        let entries = viewModel.activePathway?.entries ?? []

        Divider()

        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Pathway")
                    .font(.system(size: 12, weight: .bold))
                Spacer()
                if !entries.isEmpty {
                    Button("Clear") {
                        viewModel.clearActivePathway()
                    }
                    .buttonStyle(.borderless)
                    .font(.system(size: 11))
                }
            }

            if viewModel.document.pathways.count > 1, let activeID = viewModel.activePathway?.id {
                Picker("", selection: Binding(
                    get: { activeID },
                    set: { viewModel.setActivePathway(id: $0) }
                )) {
                    ForEach(viewModel.document.pathways) { pathway in
                        Text(pathway.title).tag(pathway.id)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
            }

            if entries.isEmpty {
                Text("Select a concept and press P to add it. Until then, Present walks the map in reading order.")
                    .font(.system(size: 11))
                    .foregroundColor(Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                HStack(spacing: 2) {
                    Button {
                        viewModel.selectNode(entry.nodeID, exclusive: true)
                    } label: {
                        HStack(spacing: 6) {
                            Text("\(index + 1)")
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundColor(Color.white)
                                .frame(minWidth: 18, minHeight: 18)
                                .background(Circle().fill(Color.purple))
                            Text(pathwayTitle(of: entry))
                                .font(.system(size: 12))
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    pathwayIconButton("chevron.up", help: "Move earlier", disabled: index == 0) {
                        viewModel.movePathwayEntry(id: entry.id, by: -1)
                    }
                    pathwayIconButton("chevron.down", help: "Move later", disabled: index == entries.count - 1) {
                        viewModel.movePathwayEntry(id: entry.id, by: 1)
                    }
                    pathwayIconButton("xmark", help: "Remove from pathway") {
                        viewModel.removeFromPathway(nodeID: entry.nodeID)
                    }
                }
            }
        }
    }

    // MARK: - Multi-Node Inspector View

    @ViewBuilder
    private func multiNodeInspector(count: Int) -> some View {
        Text("\(count) Concepts Selected")
            .font(.system(size: 13, weight: .bold))
            .foregroundColor(Color.primary)

        Divider()

        Button {
            viewModel.togglePathwayForSelection()
        } label: {
            Label("Add or Remove from Pathway (P)", systemImage: "point.topleft.down.to.point.bottomright.curvepath")
                .font(.system(size: 12, weight: .medium))
                .frame(maxWidth: .infinity)
        }
        Button {
            viewModel.toggleMark()
        } label: {
            Label("Mark or Unmark (M)", systemImage: "bookmark")
                .font(.system(size: 12, weight: .medium))
                .frame(maxWidth: .infinity)
        }

        VStack(spacing: 11) {
            Button {
                viewModel.autoFitSelectedNodes()
            } label: {
                HStack {
                    Image(systemName: "arrow.up.left.and.down.right.and.arrow.up.right.and.down.left")
                    Text("Auto-Fit All to Content (⇧F)")
                }
                .font(.system(size: 12, weight: .medium))
                .padding(.vertical, 3)
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.regular)
            .onHover { h in
                if h {
                    viewModel.setHoverHint(title: "Auto-Fit Selected", shortcut: "⇧F", detail: "Automatically resize all selected concepts and containers to fit their contents.", owner: "inspector.multiAutoFit")
                } else {
                    viewModel.clearHoverHint(owner: "inspector.multiAutoFit")
                }
            }

            Button {
                viewModel.autoLayoutSelected()
            } label: {
                HStack {
                    Image(systemName: "square.grid.2x2")
                    Text("Auto-Layout Selected (⇧A)")
                }
                .font(.system(size: 12, weight: .medium))
                .padding(.vertical, 3)
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.regular)
            .onHover { h in
                if h {
                    viewModel.setHoverHint(title: "Auto-Layout Selected", shortcut: "⇧A", detail: "Organize children within selected containers neatly without moving uncontained concepts.", owner: "inspector.multiAutoLayout")
                } else {
                    viewModel.clearHoverHint(owner: "inspector.multiAutoLayout")
                }
            }

            Button {
                viewModel.groupSelectedIntoContainer()
            } label: {
                HStack {
                    Image(systemName: "rectangle.3.group")
                    Text("Group into Container (⌘G)")
                }
                .font(.system(size: 12, weight: .medium))
                .padding(.vertical, 3)
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.regular)
            .onHover { h in
                if h {
                    viewModel.setHoverHint(title: "Group Selected", shortcut: "⌘G", detail: "Enclose all selected concepts into a new container group.", owner: "inspector.multiGroup")
                } else {
                    viewModel.clearHoverHint(owner: "inspector.multiGroup")
                }
            }
        }

        Divider()

        // Batch Color swatch picker
        VStack(alignment: .leading, spacing: 6) {
            Text("Set Fill Color for All")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(Color.secondary)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                ForEach(colorSwatches, id: \.self) { hex in
                    Button(action: {
                        for nodeID in viewModel.selectedNodeIDs {
                            viewModel.updateNodeColor(id: nodeID, fillColorHex: hex)
                        }
                    }) {
                        Circle()
                            .fill(Color(hex: hex))
                            .frame(width: 26, height: 26)
                            .overlay(Circle().stroke(Color.primary.opacity(0.18), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    /// One slider drag is one undo step, however many values it passes through.
    private func sliderUndoScope(isEditing: Bool) {
        if isEditing {
            viewModel.beginInteraction()
        } else {
            viewModel.commitInteraction()
        }
    }

    // MARK: - Link Inspector View

    @ViewBuilder
    private func linkInspector(link: LinkModel) -> some View {
        Text("Link Inspector")
            .font(.system(size: 13, weight: .bold))
            .foregroundColor(Color.primary)

        Divider()

        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Link Annotation / Textbox")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(Color.secondary)
                Spacer()
                if !link.label.isEmpty {
                    Text("\(link.label.count) chars")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(Color.secondary.opacity(0.7))
                }
            }

            TextField("Label (e.g. leads to)", text: Binding(
                get: { link.label },
                set: { viewModel.updateLinkLabelFromInspector(id: link.id, newLabel: $0) }
            ), axis: .vertical)
            .lineLimit(3...8)
            .textFieldStyle(.plain)
            .font(.system(size: 12))
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.04)))
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(Color.primary.opacity(0.12), lineWidth: 0.8)
            )
        }

        markSection(id: link.id, mark: link.mark)

        // Arrowhead State
        VStack(alignment: .leading, spacing: 4) {
            Text("Direction")
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(Color.secondary)
            Picker("", selection: Binding(
                get: { link.arrowState },
                set: { viewModel.updateLinkArrowState(id: link.id, arrowState: $0) }
            )) {
                Text("None").tag(LinkArrowState.none)
                Text("Target").tag(LinkArrowState.target)
                Text("Source").tag(LinkArrowState.source)
                Text("Both").tag(LinkArrowState.both)
            }
            .pickerStyle(.segmented)
        }

        // Stroke Color
        VStack(alignment: .leading, spacing: 4) {
            Text("Stroke Color")
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(Color.secondary)

            HStack(spacing: 8) {
                ForEach(["#64748B", "#2563EB", "#059669", "#D97706", "#DC2626", "#7C3AED"], id: \.self) { hex in
                    Button {
                        viewModel.updateLinkColor(id: link.id, strokeColorHex: hex)
                    } label: {
                        Circle()
                            .fill(Color(hex: hex))
                            .frame(width: 22, height: 22)
                            .overlay(
                                Circle()
                                    .stroke(link.strokeColorHex.uppercased() == hex.uppercased() ? Color.primary : Color.clear, lineWidth: 2)
                            )
                            .shadow(color: Color.black.opacity(0.15), radius: 1)
                    }
                    .buttonStyle(.plain)
                }
            }
        }

        // Stroke Width Slider
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Thickness")
                Spacer()
                Text("\(Int(link.strokeWidth)) pt")
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundColor(Color.secondary)

            Slider(value: Binding(
                get: { link.strokeWidth },
                set: { viewModel.updateLinkWidth(id: link.id, strokeWidth: $0) }
            ), in: 1...6, step: 1, onEditingChanged: sliderUndoScope)
        }

        if let geometry = viewModel.displayedGeometry(of: link), geometry.isLoop {
            VStack(alignment: .leading, spacing: 4) {
                Text("Loop")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(Color.secondary)
                Picker("", selection: Binding(
                    get: { link.loop?.side },
                    set: { viewModel.setLinkLoopSide(id: link.id, $0) }
                )) {
                    Text("Auto").tag(LoopSide?.none)
                    Text("Left").tag(LoopSide?.some(.left))
                    Text("Below").tag(LoopSide?.some(.bottom))
                    Text("Right").tag(LoopSide?.some(.right))
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                Text("Or drag the round handle.")
                    .font(.system(size: 10))
                    .foregroundColor(Color.secondary)
            }
        } else {
        // Curvature Offset Slider
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Curvature Arc")
                Spacer()
                Text("\(Int(link.curvatureOffset)) pt")
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundColor(Color.secondary)

            Slider(value: Binding(
                get: { link.curvatureOffset },
                set: { viewModel.updateLinkCurvature(id: link.id, offset: $0) }
            ), in: -100...100, step: 5, onEditingChanged: sliderUndoScope)

            if abs(link.curvatureOffset) > 0.1 {
                Button(action: {
                    viewModel.straightenLink(id: link.id)
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.triangle.swap")
                        Text("Straighten Link")
                    }
                    .font(.system(size: 11))
                }
                .buttonStyle(.borderless)
                .foregroundColor(Color.blue)
                .padding(.top, 2)
            }
        }
        }
    }

    // MARK: - Map Overview

    @ViewBuilder
    private func mapOverview() -> some View {
        Text("Map Summary")
            .font(.system(size: 13, weight: .bold))
            .foregroundColor(Color.primary)

        Divider()

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Concepts:")
                Spacer()
                Text("\(viewModel.document.nodes.count)")
                    .bold()
            }
            HStack {
                Text("Links:")
                Spacer()
                Text("\(viewModel.document.links.count)")
                    .bold()
            }
            HStack {
                Text("Containers:")
                Spacer()
                Text("\(viewModel.document.nodes.values.filter { $0.isContainer }.count)")
                    .bold()
            }
        }
        .font(.system(size: 12))
        .foregroundColor(Color.secondary)

        pathwayOverviewSection()
    }

    // MARK: - Visual Shape Representation Helpers

    @ViewBuilder
    private func shapeGlyph(for shape: NodeShapeType, isSelected: Bool) -> some View {
        let strokeColor = isSelected ? Color.blue : Color.primary.opacity(0.7)
        switch shape {
        case .rectangle:
            Rectangle()
                .strokeBorder(strokeColor, lineWidth: 1.5)
                .frame(width: 20, height: 14)
        case .roundedRect:
            RoundedRectangle(cornerRadius: 3.5)
                .strokeBorder(strokeColor, lineWidth: 1.5)
                .frame(width: 20, height: 14)
        case .ellipse:
            Ellipse()
                .strokeBorder(strokeColor, lineWidth: 1.5)
                .frame(width: 20, height: 14)
        case .diamond:
            DiamondShape()
                .stroke(strokeColor, lineWidth: 1.5)
                .frame(width: 17, height: 17)
        case .capsule:
            Capsule()
                .strokeBorder(strokeColor, lineWidth: 1.5)
                .frame(width: 20, height: 11)
        }
    }

    private func shapeTitle(for shape: NodeShapeType) -> String {
        switch shape {
        case .rectangle: return "Rectangle (Sharp Corners)"
        case .roundedRect: return "Rounded Rectangle"
        case .ellipse: return "Ellipse"
        case .diamond: return "Diamond"
        case .capsule: return "Capsule"
        }
    }
}

// MARK: - Markdown Content Section with Active Line 底纹 (Color Base) and Click-Outside Confirmation

struct InspectorNodeContentSection: View {
    let node: NodeModel
    @ObservedObject var viewModel: CanvasViewModel
    @State private var activeCursorLineIndex: Int = 0
    @State private var isEditorFocused: Bool = false

    var body: some View {
        let lines = node.label.components(separatedBy: "\n")
        let totalLines = max(1, lines.count)
        let currentLineDisplay = min(activeCursorLineIndex + 1, totalLines)
        let isTextNote = node.isTextNote && node.shape == .rectangle

        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Content")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(Color.secondary)
                Spacer()
                // Clean line status badge
                Text("Line \(currentLineDisplay)/\(totalLines)")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundColor(isEditorFocused ? .blue : .secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(isEditorFocused ? Color.blue.opacity(0.10) : Color.primary.opacity(0.04)))
            }

            // Real-Time Text Editor with Focus Ring, Active Line Accent Shading and Vertical Scrolling
            CursorAwareTextEditor(
                nodeID: node.id,
                text: Binding(
                    get: { node.label },
                    set: { viewModel.updateNodeLabelFromInspector(id: node.id, newLabel: $0) }
                ),
                cursorLineIndex: $activeCursorLineIndex,
                isFocused: $isEditorFocused,
                isTextNote: isTextNote,
                onCommit: { committedText in
                    viewModel.updateNodeLabel(id: node.id, newLabel: committedText)
                }
            )
            .frame(height: isTextNote ? 230 : 130)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.02)))
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(isEditorFocused ? Color.accentColor.opacity(0.65) : Color.primary.opacity(0.12), lineWidth: isEditorFocused ? 1.2 : 0.8)
            )

            // Formatting Toolbar: ONLY visible for Textblock notes, strictly hidden for Concept Nodes
            if isTextNote {
                HStack(spacing: 4) {
                    Button {
                        viewModel.applyTextFormat(id: node.id, format: .title, targetLineIndex: activeCursorLineIndex)
                    } label: {
                        Text("Title")
                            .font(.system(size: 10.5, weight: .bold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("Format Line \(currentLineDisplay) as Title (14pt bold, `# `)")

                    Button {
                        viewModel.applyTextFormat(id: node.id, format: .heading, targetLineIndex: activeCursorLineIndex)
                    } label: {
                        Text("Heading")
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("Format Line \(currentLineDisplay) as Heading (12pt semibold, `## `)")

                    Button {
                        viewModel.applyTextFormat(id: node.id, format: .body, targetLineIndex: activeCursorLineIndex)
                    } label: {
                        Text("Body")
                            .font(.system(size: 10.5))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("Format Line \(currentLineDisplay) as Body text")

                    Button {
                        viewModel.applyTextFormat(id: node.id, format: .bulletList, targetLineIndex: activeCursorLineIndex)
                    } label: {
                        Image(systemName: "list.bullet")
                            .font(.system(size: 10.5))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("Toggle Bullet List on Line \(currentLineDisplay)")

                    Button {
                        viewModel.applyTextFormat(id: node.id, format: .numberList, targetLineIndex: activeCursorLineIndex)
                    } label: {
                        Image(systemName: "list.number")
                            .font(.system(size: 10.5))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("Toggle Numbered List on Line \(currentLineDisplay)")
                }
                .padding(.top, 2)
            }
        }
    }
}

// MARK: - Native Inspector NSTextView with Clean Active Line Highlight and Click-Outside Confirmation

final class MarkdownInspectorTextView: NSTextView {
    var onCursorLineChanged: ((Int) -> Void)?
    var isTextNote: Bool = false
    var onCommit: ((String) -> Void)?
    var onFocusChanged: ((Bool) -> Void)?
    private var clickOutsideMonitor: Any?

    override init(frame frameRect: NSRect, textContainer: NSTextContainer?) {
        super.init(frame: frameRect, textContainer: textContainer)
        setupDefaults()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupDefaults()
    }

    private func setupDefaults() {
        self.isRichText = false
        self.importsGraphics = false
        self.isAutomaticQuoteSubstitutionEnabled = false
        self.isAutomaticDashSubstitutionEnabled = false
        self.isAutomaticTextReplacementEnabled = false
        self.backgroundColor = .clear
        self.drawsBackground = false
        self.textContainerInset = NSSize(width: 8, height: 6)
        self.isHorizontallyResizable = false
        self.isVerticallyResizable = true
        self.autoresizingMask = [.width]
        self.minSize = NSSize(width: 0.0, height: 0.0)
        self.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        self.textContainer?.widthTracksTextView = true
        self.textContainer?.heightTracksTextView = false
        self.textContainer?.containerSize = NSSize(width: 200, height: CGFloat.greatestFiniteMagnitude)
        self.textContainer?.lineFragmentPadding = 6
        self.insertionPointColor = NSColor.controlAccentColor
    }

    override func becomeFirstResponder() -> Bool {
        let became = super.becomeFirstResponder()
        if became {
            notifyCursorLine()
            onFocusChanged?(true)
            self.needsDisplay = true
            startClickOutsideMonitor()
        }
        return became
    }

    override func resignFirstResponder() -> Bool {
        stopClickOutsideMonitor()
        let resigned = super.resignFirstResponder()
        if resigned {
            onFocusChanged?(false)
            self.needsDisplay = true
            onCommit?(self.string)
        }
        return resigned
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil {
            stopClickOutsideMonitor()
        }
        super.viewWillMove(toWindow: newWindow)
    }

    deinit {
        stopClickOutsideMonitor()
    }

    private func startClickOutsideMonitor() {
        guard clickOutsideMonitor == nil else { return }
        clickOutsideMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self = self, let window = self.window else { return event }
            guard window.firstResponder == self else {
                self.stopClickOutsideMonitor()
                return event
            }
            let pointInView = self.convert(event.locationInWindow, from: nil)
            // If click is outside this text view's bounds:
            if !self.bounds.contains(pointInView) {
                // Check if click is on the formatting toolbar directly underneath this editor
                let scrollView = self.enclosingScrollView ?? self
                let ptInScroll = scrollView.convert(event.locationInWindow, from: nil)
                let toolbarZone = NSRect(x: 0, y: scrollView.bounds.height, width: scrollView.bounds.width, height: 38)
                if toolbarZone.contains(ptInScroll) {
                    // Click is on the formatting toolbar buttons, allow formatting without dismissing
                    return event
                }

                // Click is outside context window or on another node/control -> confirm and resign!
                DispatchQueue.main.async { [weak self, weak window] in
                    guard let self = self, let window = window else { return }
                    if window.firstResponder == self {
                        window.makeFirstResponder(nil)
                    }
                }
            }
            return event
        }
    }

    private func stopClickOutsideMonitor() {
        if let monitor = clickOutsideMonitor {
            NSEvent.removeMonitor(monitor)
            clickOutsideMonitor = nil
        }
    }

    private var lastNotifiedLineIdx: Int = -1

    override func scrollToVisible(_ rect: NSRect) -> Bool {
        // Confine scrolling strictly to this text view's enclosing NSScrollView, preventing outer SwiftUI ScrollView from jumping
        if let scrollView = self.enclosingScrollView {
            let visibleRect = scrollView.contentView.documentVisibleRect
            if !visibleRect.contains(rect) {
                scrollView.contentView.scrollToVisible(rect)
                scrollView.reflectScrolledClipView(scrollView.contentView)
            }
            return true
        }
        return super.scrollToVisible(rect)
    }

    override func setSelectedRange(_ charRange: NSRange, affinity: NSSelectionAffinity, stillSelecting: Bool) {
        super.setSelectedRange(charRange, affinity: affinity, stillSelecting: stillSelecting)
        // Only trigger layout notification when user has finished mouse selection drag
        if !stillSelecting {
            notifyCursorLine()
        }
        self.needsDisplay = true
    }

    private func notifyCursorLine() {
        let text = self.string as NSString
        let loc = min(self.selectedRange().location, text.length)
        let prefix = text.substring(to: loc)
        let lineIdx = max(0, prefix.components(separatedBy: "\n").count - 1)
        if lineIdx != lastNotifiedLineIdx {
            lastNotifiedLineIdx = lineIdx
            onCursorLineChanged?(lineIdx)
        }
    }

    override func keyDown(with event: NSEvent) {
        // Let active IME composition (e.g. Chinese Pinyin / Japanese / Korean) handle Enter & Escape first
        if self.hasMarkedText() {
            super.keyDown(with: event)
            return
        }

        // Escape key: confirm and exit editing immediately
        if event.keyCode == 53 {
            self.window?.makeFirstResponder(nil)
            return
        }

        // Return / Enter key (keyCode 36 for main return, 76 for numpad enter)
        if event.keyCode == 36 || event.keyCode == 76 {
            let isShift = event.modifierFlags.contains(.shift)
            if isShift {
                // Shift + Enter: Change line (insert newline or continue list)
                if isTextNote {
                    handleMarkdownReturn(event: event)
                } else {
                    let sel = self.selectedRange()
                    self.insertText("\n", replacementRange: sel)
                }
                return
            } else {
                // Plain Enter: Confirm and exit editing immediately!
                self.window?.makeFirstResponder(nil)
                return
            }
        }

        super.keyDown(with: event)
    }

    private func handleMarkdownReturn(event: NSEvent) {
        let text = self.string as NSString
        let sel = self.selectedRange()
        let loc = min(sel.location, text.length)
        let lineRange = text.lineRange(for: NSRange(location: loc, length: 0))
        let linePrefixToCursor = text.substring(with: NSRange(location: lineRange.location, length: loc - lineRange.location))
        let trimmed = linePrefixToCursor.trimmingCharacters(in: .whitespacesAndNewlines)

        // Intelligent Markdown Auto-Continuation only for lists
        if trimmed == "•" || trimmed == "-" || trimmed == "*" || trimmed.range(of: #"^\d+\.\s*$"#, options: .regularExpression) != nil {
            // Empty list item: exit list
            let replaceRange = NSRange(location: lineRange.location, length: min(lineRange.length, linePrefixToCursor.count))
            self.replaceCharacters(in: replaceRange, with: "")
            self.setSelectedRange(NSRange(location: lineRange.location, length: 0))
            self.didChangeText()
            return
        } else if trimmed.hasPrefix("• ") || trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
            // Continue bullet list
            self.insertText("\n• ", replacementRange: sel)
            return
        } else if let match = trimmed.range(of: #"^(\d+)\.\s+"#, options: .regularExpression) {
            // Continue numbered list with next integer
            let numStr = trimmed[match].replacingOccurrences(of: #"\.\s+"#, with: "", options: .regularExpression)
            let nextNum = (Int(numStr) ?? 0) + 1
            self.insertText("\n\(nextNum). ", replacementRange: sel)
            return
        }

        // Standard text newline
        self.insertText("\n", replacementRange: sel)
    }

    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)

        // Only draw active line accent tint and bar when focused!
        guard let window = self.window, window.firstResponder == self else { return }
        guard let layoutManager = self.layoutManager,
              self.textContainer != nil else { return }

        let text = self.string as NSString
        let containerOrigin = self.textContainerOrigin
        let targetRect: NSRect

        if text.length == 0 {
            targetRect = NSRect(x: 3, y: containerOrigin.y, width: max(bounds.width - 6, 20), height: 20)
        } else {
            let loc = min(self.selectedRange().location, text.length)
            let activeLineRange = text.lineRange(for: NSRange(location: loc, length: 0))
            let firstChar = activeLineRange.location
            let lastChar = max(firstChar, firstChar + max(0, activeLineRange.length - 1))
            let firstGlyph = layoutManager.glyphIndexForCharacter(at: firstChar)
            let lastGlyph = layoutManager.glyphIndexForCharacter(at: min(lastChar, text.length - 1))

            let r1 = layoutManager.lineFragmentRect(forGlyphAt: firstGlyph, effectiveRange: nil)
            let r2 = layoutManager.lineFragmentRect(forGlyphAt: lastGlyph, effectiveRange: nil)
            let minY = min(r1.minY, r2.minY)
            let maxY = max(r1.maxY, r2.maxY)
            let calculatedHeight = max(maxY - minY, 18)

            targetRect = NSRect(
                x: 3,
                y: minY + containerOrigin.y,
                width: max(bounds.width - 6, 20),
                height: calculatedHeight
            )
        }

        // Draw active line subtle accent tint (底纹)
        NSColor.controlAccentColor.withAlphaComponent(0.08).setFill()
        NSBezierPath(roundedRect: targetRect, xRadius: 4, yRadius: 4).fill()

        // Draw neat vertical accent bar indicator on left
        let barRect = NSRect(x: 3, y: targetRect.origin.y, width: 3, height: targetRect.height)
        NSColor.controlAccentColor.setFill()
        NSBezierPath(roundedRect: barRect, xRadius: 1.5, yRadius: 1.5).fill()
    }
}

// MARK: - Native Cursor-Aware NSTextView Wrapper

struct CursorAwareTextEditor: NSViewRepresentable {
    let nodeID: UUID
    @Binding var text: String
    @Binding var cursorLineIndex: Int
    @Binding var isFocused: Bool
    var isTextNote: Bool = false
    var onCommit: ((String) -> Void)? = nil

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = false

        let contentSize = scrollView.contentSize
        let textContainer = NSTextContainer(containerSize: NSSize(width: contentSize.width, height: CGFloat.greatestFiniteMagnitude))
        textContainer.widthTracksTextView = true
        textContainer.heightTracksTextView = false
        textContainer.lineFragmentPadding = 6

        let layoutManager = NSLayoutManager()
        layoutManager.addTextContainer(textContainer)

        let textStorage = NSTextStorage()
        textStorage.addLayoutManager(layoutManager)

        let textView = MarkdownInspectorTextView(frame: NSRect(origin: .zero, size: contentSize), textContainer: textContainer)
        textView.font = NSFont.systemFont(ofSize: 12)
        textView.textColor = NSColor.labelColor
        textView.string = text
        textView.isTextNote = isTextNote
        textView.delegate = context.coordinator
        textView.onCommit = onCommit
        textView.onFocusChanged = { focused in
            DispatchQueue.main.async {
                context.coordinator.parent.isFocused = focused
            }
        }

        // Default to first line on appearance
        let initialRange = NSRange(location: 0, length: 0)
        textView.setSelectedRange(initialRange)
        textView.scrollRangeToVisible(initialRange)

        textView.onCursorLineChanged = { lineIdx in
            context.coordinator.parent.cursorLineIndex = lineIdx
        }

        scrollView.documentView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = scrollView.documentView as? MarkdownInspectorTextView else { return }
        textView.isTextNote = isTextNote
        textView.onCommit = onCommit

        if context.coordinator.lastNodeID != nodeID {
            // A new node was selected: reset cleanly to the first line
            context.coordinator.lastNodeID = nodeID
            textView.string = text
            let firstLineRange = NSRange(location: 0, length: 0)
            textView.setSelectedRange(firstLineRange)
            textView.scrollRangeToVisible(firstLineRange)
            DispatchQueue.main.async {
                context.coordinator.parent.cursorLineIndex = 0
            }
            textView.needsDisplay = true
            return
        }

        if textView.string != text {
            let previousSelectedRange = textView.selectedRange()
            textView.string = text
            // Preserve user selection range bounds without collapsing length to 0
            let textLength = (text as NSString).length
            let newLoc = min(previousSelectedRange.location, textLength)
            let newLen = min(previousSelectedRange.length, textLength - newLoc)
            let newRange = NSRange(location: newLoc, length: newLen)
            textView.setSelectedRange(newRange)

            let textNSString = textView.string as NSString
            let prefix = textNSString.substring(to: newLoc)
            let lineIdx = max(0, prefix.components(separatedBy: "\n").count - 1)
            if context.coordinator.parent.cursorLineIndex != lineIdx {
                DispatchQueue.main.async {
                    context.coordinator.parent.cursorLineIndex = lineIdx
                }
            }
            textView.needsDisplay = true
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: CursorAwareTextEditor
        var lastNodeID: UUID?

        init(_ parent: CursorAwareTextEditor) {
            self.parent = parent
            self.lastNodeID = parent.nodeID
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? MarkdownInspectorTextView else { return }
            parent.text = textView.string
            textView.needsDisplay = true
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let textView = notification.object as? MarkdownInspectorTextView else { return }
            textView.needsDisplay = true
        }

        func textDidEndEditing(_ notification: Notification) {
            guard let textView = notification.object as? MarkdownInspectorTextView else { return }
            parent.onCommit?(textView.string)
        }
    }
}

