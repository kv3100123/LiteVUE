import SwiftUI

public struct HelpManualView: View {
    public let onDismiss: () -> Void

    @State private var selectedTab: Int = 0

    public init(onDismiss: @escaping () -> Void) {
        self.onDismiss = onDismiss
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Header Bar
            HStack(spacing: 12) {
                Image(systemName: "questionmark.circle.fill")
                    .font(.system(size: 22))
                    .foregroundColor(Color.blue)

                VStack(alignment: .leading, spacing: 2) {
                    Text("LiteVUE Help & Quick Operating Manual")
                        .font(.system(size: 16, weight: .bold))
                    Text("Complete user guide, gesture cheat-sheet, and concept mapping manual")
                        .font(.system(size: 11))
                        .foregroundColor(Color.secondary)
                }

                Spacer()

                Button(action: onDismiss) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundColor(Color.secondary)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.escape, modifiers: [])
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .background(Color(NSColor.windowBackgroundColor).opacity(0.85))

            Divider()

            // Segmented Section Tabs
            Picker("", selection: $selectedTab) {
                Text("🚀 Quick Start").tag(0)
                Text("⌨️ Shortcuts & Gestures").tag(1)
                Text("📦 Hierarchical Nesting").tag(2)
                Text("➰ Curved Bézier Links").tag(3)
                Text("🔄 Tufts VUE Migration").tag(4)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)

            // Content Area
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    switch selectedTab {
                    case 0:
                        quickStartSection
                    case 1:
                        shortcutsSection
                    case 2:
                        nestingSection
                    case 3:
                        linksSection
                    case 4:
                        migrationSection
                    default:
                        quickStartSection
                    }
                }
                .padding(24)
            }
            .frame(maxHeight: 520)

            Divider()

            // Footer
            HStack {
                Text("LiteVUE v1.0 • Native Apple Silicon (ARM64) • 100% Offline & Private")
                    .font(.system(size: 11))
                    .foregroundColor(Color.secondary)
                Spacer()
                Button("Done") {
                    onDismiss()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(Color(NSColor.windowBackgroundColor).opacity(0.85))
        }
        .frame(width: 680, height: 600)
        .background(Material.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(Color.white.opacity(0.2), lineWidth: 0.5)
        )
        .shadow(color: Color.black.opacity(0.35), radius: 25, x: 0, y: 10)
    }

    // MARK: - Sections

    @ViewBuilder
    private var quickStartSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Welcome to LiteVUE")
                .font(.system(size: 18, weight: .bold))

            Text("LiteVUE is a brand-new, modern visual concept-mapping application designed to replace Tufts VUE with unmatched performance on Apple Silicon Macs. It runs at 120fps with sub-millisecond responsiveness and an ultra-low 24MB RAM footprint.")
                .font(.system(size: 13))
                .foregroundColor(Color.secondary)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                featureCard(
                    icon: "square.fill",
                    title: "Concept Nodes",
                    desc: "Place multi-shape concept nodes (Rounded Rect, Ellipse, Diamond, Capsule). Double-click to edit text."
                )
                featureCard(
                    icon: "point.topleft.down.to.point.bottomright.curvepath",
                    title: "Curved Bézier Links",
                    desc: "Drag from any node connection port to forge cubic Bézier splines with auto-docking anchors."
                )
                featureCard(
                    icon: "square.stack.3d.down.right.fill",
                    title: "Hierarchical Nesting",
                    desc: "Drag concepts into containers to nest them. Collapse into compact badges with a single click."
                )
                featureCard(
                    icon: "play.circle.fill",
                    title: "Pathways Presentation",
                    desc: "Press P on concepts to build a pathway, then ⌘P to walk through the live map fullscreen, with each concept shown among its links and your notes as a caption."
                )
            }
        }
    }

    @ViewBuilder
    private var shortcutsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Complete Keyboard & Gesture Reference")
                .font(.system(size: 18, weight: .bold))

            Text("All shortcuts are aligned with native macOS standards and legacy Tufts VUE conventions.")
                .font(.system(size: 12))
                .foregroundColor(Color.secondary)

            Divider().padding(.vertical, 4)

            Group {
                Text("🛠️ Tool Selection (Single Key)")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Color.blue)

                shortcutRow(key: "V", desc: "Select Tool (Move, transform, resize nodes)")
                shortcutRow(key: "N", desc: "Node Tool (Click canvas to create new concept)")
                shortcutRow(key: "L", desc: "Curved Link Tool (Draw Bézier splines)")
                shortcutRow(key: "T", desc: "Text Tool (Add standalone text annotation)")
                shortcutRow(key: "G", desc: "Nest Tool (Create container node)")
                shortcutRow(key: "H", desc: "Pan Hand Tool (Drag infinite canvas)")
            }

            Divider().padding(.vertical, 4)

            Group {
                Text("⚡ Canvas & Hierarchy Operations")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Color.blue)

                shortcutRow(key: "⌘ + A", desc: "Select All nodes and links on canvas")
                shortcutRow(key: "⌘ + X", desc: "Cut selected concepts to clipboard")
                shortcutRow(key: "⌘ + C", desc: "Copy selected concepts to clipboard")
                shortcutRow(key: "⌘ + V", desc: "Paste concepts with complete formatting & connections")
                shortcutRow(key: "⌘ + D", desc: "Duplicate selected concepts (+25pt offset)")
                shortcutRow(key: "⌥ + Drag", desc: "Option-drag selected concepts to clone in place")
                shortcutRow(key: "⇧ + Drag", desc: "Shift-drag to force multi-node selection marquee frame")
                shortcutRow(key: "⌘-Click / ⇧-Click", desc: "Toggle selection of individual concepts/links one-by-one")
                shortcutRow(key: "⌘ + G", desc: "Group selected nodes into a Container")
                shortcutRow(key: "⇧ + ⌘ + G", desc: "Ungroup / Undock container")
                shortcutRow(key: "Backspace / ⌦", desc: "Delete selected nodes or links")
                shortcutRow(key: "Arrow Keys (↑↓←→)", desc: "Nudge selected nodes by 2pt (hold ⇧ for 10pt)")
                shortcutRow(key: "Esc", desc: "Deselect / Cancel link connection / Dismiss modal")
            }

            Divider().padding(.vertical, 4)

            Group {
                Text("💾 File, Export, Navigation & Presentation")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Color.blue)

                shortcutRow(key: "⇧ + ⌘ + N", desc: "New Concept Map Document")
                shortcutRow(key: "⌘ + N", desc: "Create New Concept Node on Canvas")
                shortcutRow(key: "⌘ + O", desc: "Open Concept Map (.lvue, .vue)")
                shortcutRow(key: "⌘ + S", desc: "Save Concept Map (directly overwrites open file)")
                shortcutRow(key: "⇧ + ⌘ + S", desc: "Save Concept Map As...")
                shortcutRow(key: "⌘ + E", desc: "Export as High-Res Retina PNG Image (matches file name)")
                shortcutRow(key: "⇧ + ⌘ + E", desc: "Export as Infinite-Resolution Vector PDF (matches file name)")
                shortcutRow(key: "⌘ + I", desc: "Toggle Formatting & Content Inspector Sidebar")
                shortcutRow(key: "⇧ + ⌘ + I", desc: "Import legacy Tufts VUE XML map (.vue)")
                shortcutRow(key: "⌘ + P", desc: "Present Fullscreen Pathways walkthrough")
                shortcutRow(key: "⌘ + Z / ⇧ + ⌘ + Z", desc: "Undo / Redo operation")
                shortcutRow(key: "⌘ + = / ⌘ + -", desc: "Zoom In (+15%) / Zoom Out (-15%)")
                shortcutRow(key: "⌘ + 0", desc: "Actual Size (Reset Zoom 100%)")
                shortcutRow(key: "⌘ + 1 / F", desc: "Fit All in Window (Zoom canvas to fit all content)")
                shortcutRow(key: "⌃ + ⌘ + F", desc: "macOS Window Fullscreen Toggle")
                shortcutRow(key: "⌘ + ? / F1", desc: "Open this Interactive Quick Manual")
            }
        }
    }


    @ViewBuilder
    private var nestingSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Hierarchical Nesting (Containment)")
                .font(.system(size: 18, weight: .bold))

            Text("Hierarchical containment is one of VUE's most powerful conceptual features. In LiteVUE, any node can become a container holding child nodes.")
                .font(.system(size: 13))
                .foregroundColor(Color.secondary)

            VStack(alignment: .leading, spacing: 10) {
                bulletPoint(title: "Grouping into Containers", text: "Select concepts and press Cmd+G or click the Group button. LiteVUE automatically envelopes the nodes with padding.")
                bulletPoint(title: "Drag-Docking", text: "Drag any concept node over a container. The container border glows green to confirm the drop target. Releasing docks the child.")
                bulletPoint(title: "Atomic Translation", text: "Moving the parent container moves all nested concepts and internal links simultaneously with zero jitter.")
                bulletPoint(title: "Sub-graph Collapsing [-]", text: "Click the [-] toggle on the container header to collapse the entire sub-network into a summary badge (e.g. '[ 5 items ]'). External links re-route automatically to the container boundary.")
                bulletPoint(title: "Cycle Protection", text: "LiteVUE's engine strictly prevents circular nesting loops, keeping the hierarchy mathematically acyclic.")
            }
        }
    }

    @ViewBuilder
    private var linksSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Curved Bézier Links & Pinned Textboxes")
                .font(.system(size: 18, weight: .bold))

            VStack(alignment: .leading, spacing: 10) {
                bulletPoint(title: "Drawing Connections", text: "Select a node and drag out from the blue connection port on its right edge. Drop onto any target node to create a link.")
                bulletPoint(title: "Analytical Ray-Casting", text: "Links never overlap node interiors; endpoints are dynamically computed using mathematical ray-casting against node perimeters.")
                bulletPoint(title: "Interactive Curvature Handles", text: "Selecting a link displays tangent guide lines and two control handles. Drag them to customize the spline arc around obstacles.")
                bulletPoint(title: "Pinned Label Textboxes", text: "Links feature an editable text annotation pill centered along the curve. The pill masks the underlying line so text is always 100% legible.")
                bulletPoint(title: "Directional Arrowheads", text: "Use the Inspector to toggle between Target arrow, Source arrow, Bidirectional, or Non-directed links.")
            }
        }
    }

    @ViewBuilder
    private var migrationSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Importing Tufts VUE Maps (.vue)")
                .font(.system(size: 18, weight: .bold))

            Text("LiteVUE includes a built-in XML importer designed to read legacy Tufts VUE maps without requiring Java.")
                .font(.system(size: 13))
                .foregroundColor(Color.secondary)

            VStack(alignment: .leading, spacing: 10) {
                bulletPoint(title: "How to Import", text: "Click the 'Import .vue' button on the toolbar and select your .vue file.")
                bulletPoint(title: "Automatic Migration", text: "The importer parses <LW-MAP>, <child xsi:type='node'>, and <child xsi:type='link'> tags, mapping coordinates, dimensions, background colors, shapes, and Bézier curves.")
                bulletPoint(title: "Preamble Sanitization", text: "Older VUE maps often contain comments before the XML declaration. LiteVUE automatically strips preambles for zero-error imports.")
            }
        }
    }

    // MARK: - Helper Views

    private func featureCard(icon: String, title: String, desc: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 18))
                .foregroundColor(Color.blue)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                Text(desc)
                    .font(.system(size: 11))
                    .foregroundColor(Color.secondary)
            }
        }
        .padding(12)
        .background(Color.primary.opacity(0.04))
        .cornerRadius(10)
    }

    private func shortcutRow(key: String, desc: String) -> some View {
        HStack {
            Text(key)
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.08)))
            Text(desc)
                .font(.system(size: 12))
                .foregroundColor(Color.secondary)
            Spacer()
        }
    }

    private func bulletPoint(title: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Circle()
                .fill(Color.blue)
                .frame(width: 5, height: 5)
                .padding(.top, 6)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                Text(text)
                    .font(.system(size: 12))
                    .foregroundColor(Color.secondary)
            }
        }
    }
}
