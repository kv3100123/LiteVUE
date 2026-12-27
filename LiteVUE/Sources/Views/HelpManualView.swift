import SwiftUI

public struct HelpManualView: View {
    public let onDismiss: () -> Void

    @State private var selectedTab: Int

    /// From Info.plist, so it never drifts from the build.
    private static let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"

    public init(tab: Int = 0, onDismiss: @escaping () -> Void) {
        self.onDismiss = onDismiss
        _selectedTab = State(initialValue: tab)
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Header Bar
            HStack(spacing: 12) {
                Image(systemName: "questionmark.circle.fill")
                    .font(.system(size: 22))
                    .foregroundColor(Color.blue)

                VStack(alignment: .leading, spacing: 2) {
                    Text("LiteVUE Quick Manual")
                        .font(.system(size: 16, weight: .bold))
                    Text("The essentials. The complete guide is in the Help menu.")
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
                Text("Start").tag(0)
                Text("Links").tag(1)
                Text("Containers").tag(2)
                Text("AI").tag(3)
                Text("Present & Files").tag(4)
                Text("Shortcuts").tag(5)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)

            // Content Area
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    switch selectedTab {
                    case 1: linksSection
                    case 2: containersSection
                    case 3: aiSection
                    case 4: filesSection
                    case 5: shortcutsSection
                    default: startSection
                    }
                }
                .padding(24)
            }
            .frame(maxHeight: 520)

            Divider()

            // Footer
            HStack {
                Text("LiteVUE \(Self.version) • Works offline • Your maps stay on this Mac")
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

    private var startSection: some View {
        section("Your first map") {
            bulletPoint(title: "1. Add a concept", text: "Double-click the empty canvas, type a name and press Return. Add a second one beside it.")
            bulletPoint(title: "2. Link them", text: "Press L and drag from one to the other. Type how they relate, such as \"leads to\". Press V to go back to selecting.")
            bulletPoint(title: "3. Group them", text: "Drag around both and press ⌘G. They are now inside a container.")
            bulletPoint(title: "4. Move around", text: "Two fingers move the view, pinch zooms, ⌘1 shows the whole map.")
            bulletPoint(title: "5. Change the look", text: "Select something and use the Inspector on the right (⌘I), or right-click it.")
            bulletPoint(title: "Text notes", text: "Press T and click for a card with longer text. Start a line with # for a title, ## for a heading, - for a bullet.")
            bulletPoint(title: "Something went wrong?", text: "⌘Z takes back up to 30 steps.")
        }
    }

    private var linksSection: some View {
        section("Links") {
            bulletPoint(title: "Draw", text: "Press L and drag from one concept to another. Let go over the empty canvas to create a new, linked concept.")
            bulletPoint(title: "Write", text: "Double-click a link to change its words. Good words make a sentence: Customer, adds items to, Cart.")
            bulletPoint(title: "Direction", text: "Select a link and click the small dashed circle: one way, both ways, none, the other way.")
            bulletPoint(title: "Lines find their own way", text: "Links go around concepts and titles. Put a concept on a line, and the line moves aside. If no way is free, the line shows through as dots.")
            bulletPoint(title: "Bend a line yourself", text: "Drag its round handle. LiteVUE never changes a line you shaped. Double-click the handle to give it back.")
            bulletPoint(title: "Loops", text: "A link from a concept to itself, or to the container around it, is drawn as a loop. Drag its handle to another side.")
        }
    }

    private var containersSection: some View {
        section("Containers") {
            bulletPoint(title: "Put in", text: "Drag a concept onto another one. A green glow shows where it will go. Or select several and press ⌘G.")
            bulletPoint(title: "Take out", text: "Drag it outside its container. ⇧⌘G removes the container and keeps what is inside.")
            bulletPoint(title: "Move", text: "Drag the coloured title band. Everything inside comes along.")
            bulletPoint(title: "Close and open", text: "Click − or + in the title. ⌘K closes or opens all.")
            bulletPoint(title: "Tidy up", text: "⇧A arranges what is inside, ⇧F fits the size. Edit ▸ Auto-Layout Whole Map arranges everything.")
            bulletPoint(title: "Red target", text: "Up to 4 levels fit inside a top container. A deeper drop is refused.")
        }
    }

    private var aiSection: some View {
        section("Working with an AI") {
            bulletPoint(title: "Any AI chat", text: "AI ▸ Copy Map as Text, paste it into the chat and say what you want. Copy the answer and choose AI ▸ Update Map from Text. Your positions, colours and words stay.")
            bulletPoint(title: "Draw a new map", text: "AI ▸ Paste Text as Map draws an AI's answer or a Mermaid flowchart.")
            bulletPoint(title: "AI apps on this Mac", text: "AI ▸ Export Guide for AI… saves one file that teaches an AI app to draw and change maps by itself.")
            bulletPoint(title: "See what changed", text: "Changes are orange. Step through them with ‹ and › in the bar at the bottom. One undo takes the whole update back.")
            bulletPoint(title: "Show the AI something", text: "Select it and press M. Add a few words in the Inspector. The AI is told when you copy the map as text.")
        }
    }

    private var filesSection: some View {
        section("Present, save and export") {
            bulletPoint(title: "Present", text: "Press P on each concept you want to show, in order. Then ⌘P. Space or → goes on, ← goes back, O shows the whole map, Esc ends.")
            bulletPoint(title: "Save", text: "⌘S saves your .lvue file. LiteVUE also keeps a recovery copy in case it stops before you saved.")
            bulletPoint(title: "Export", text: "⌘E for a picture (PNG), ⇧⌘E for a sharp PDF, File ▸ Export Outline for a list in Markdown.")
            bulletPoint(title: "Tufts VUE maps", text: "File ▸ Import Tufts VUE opens .vue maps. The original file is never changed.")
        }
    }

    private var shortcutsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            shortcutGroup("Tools", [
                ("V  N  L  T  H", "Select, Node, Link, Text, Pan"),
                ("Space (hold)", "Pan"),
                ("G", "Group the selection into a container"),
                ("P", "Add to the pathway, or take out"),
                ("M", "Mark, or remove the mark"),
                ("F", "Show the whole map"),
                ("⇧F  ⇧A", "Fit the size to the contents, arrange a container"),
            ])
            shortcutGroup("Mouse", [
                ("Double-click", "New concept, or edit the text"),
                ("⌥-drag", "Copy a concept"),
                ("⇧-drag", "Selection frame, also on top of a concept"),
                ("⇧-click  ⌘-click", "Add to the selection, or take out"),
                ("⌘-scroll, pinch", "Zoom"),
            ])
            shortcutGroup("Edit", [
                ("⌘N  ⇧⌘C", "New concept, new container"),
                ("⌘Z  ⇧⌘Z", "Undo, redo"),
                ("⌘D", "Duplicate"),
                ("⌘G  ⇧⌘G", "Group, ungroup"),
                ("⌘]  ⌘[", "Bigger, smaller font level"),
                ("⌥⌘C  ⌥⌘V", "Copy style, paste style"),
                ("⌘F", "Find"),
                ("Arrow keys", "Move by 2 points, with ⇧ by 10"),
                ("Return", "Edit the text. While typing: Return finishes, ⇧Return starts a new line"),
                ("Esc", "Cancel, or clear the selection"),
            ])
            shortcutGroup("View and files", [
                ("⌘=  ⌘-", "Zoom in, zoom out"),
                ("⌘0  ⌘1", "100%, whole map"),
                ("⌘K", "Close or open all containers"),
                ("⌘I", "Inspector"),
                ("⌘P", "Present"),
                ("⌃⌘F", "Full screen"),
                ("⇧⌘N  ⌘O", "New map, open"),
                ("⌘S  ⇧⌘S", "Save, save as"),
                ("⌘E  ⇧⌘E", "Export PNG, export PDF"),
                ("⌘?", "This manual"),
            ])
        }
    }

    // MARK: - Helper Views

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 18, weight: .bold))
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func shortcutGroup(_ title: String, _ rows: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(Color.blue)
            ForEach(rows, id: \.0) { shortcutRow(key: $0.0, desc: $0.1) }
        }
        .padding(.bottom, 8)
    }

    private func shortcutRow(key: String, desc: String) -> some View {
        HStack {
            Text(key)
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.08)))
                .frame(width: 170, alignment: .leading)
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
