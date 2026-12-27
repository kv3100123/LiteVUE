import Foundation

/// Meaning → look, in one place. A unit stores what it *is* (`NodeModel.tags`, e.g. "decision", "done");
/// this table alone decides how that is drawn. Change a colour, a shape or add a tag by editing one line of
/// `standard`: the text language, the Inspector, the AI rules and the drawing all read it from here.
///
/// The owner can override lines without rebuilding: `~/Library/Application Support/LiteVUE/Looks.txt`,
/// same format, only the lines that differ. Looks are applied when a map is opened, so old maps follow the table.
public struct LookTable: Sendable, Equatable {
    public static let standard = """
    // tag      group   shape        colour     ("-" = leave as it is)
    unit        base    roundedRect  #D5E3F8
    box         base    roundedRect  #1E293B
    start       kind    capsule      -
    end         kind    capsule      -
    decision    kind    diamond      -
    idea        kind    ellipse      -
    note        kind    -            #FEF08A
    todo        status  -            #E2E8F0
    doing       status  -            #FEF08A
    done        status  -            #BBF7D0
    blocked     status  -            #FECACA
    """

    public struct Look: Sendable, Equatable {
        public var tag: String
        public var group: String
        public var shape: NodeShapeType?
        public var fillHex: String?
    }

    public private(set) var looks: [Look] = []
    /// Lines that could not be read, so a typo in Looks.txt is told instead of silently ignored.
    public private(set) var problems: [String] = []

    public init(_ text: String, over base: LookTable? = nil) {
        looks = base?.looks ?? []
        for (index, raw) in text.components(separatedBy: "\n").enumerated() {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("//") { continue }
            let cells = line.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
            guard cells.count == 4, ["base", "kind", "status"].contains(cells[1]),
                  cells[2] == "-" || NodeShapeType(rawValue: cells[2]) != nil,
                  cells[3] == "-" || cells[3].range(of: "^#[0-9A-Fa-f]{6}$", options: .regularExpression) != nil else {
                problems.append("line \(index + 1): “\(line)” is not “tag group shape colour”")
                continue
            }
            let look = Look(tag: cells[0].lowercased(), group: cells[1], shape: NodeShapeType(rawValue: cells[2]),
                            fillHex: cells[3] == "-" ? nil : cells[3].uppercased())
            if let old = looks.firstIndex(where: { $0.tag == look.tag }) { looks[old] = look } else { looks.append(look) }
        }
    }

    public static var overrideURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("LiteVUE/Looks.txt")
    }

    nonisolated(unsafe) public static var current: LookTable = {
        let base = LookTable(standard)
        guard let url = overrideURL, let own = try? String(contentsOf: url, encoding: .utf8) else { return base }
        return LookTable(own, over: base)
    }()

    // MARK: - Reading the table

    /// Tags of one group ("kind" or "status"), in table order.
    public func tags(in group: String) -> [String] { looks.filter { $0.group == group }.map(\.tag) }
    /// The group of a usable tag, or nil when `tag` is just a word.
    public func group(of tag: String) -> String? {
        looks.first { $0.tag == tag.lowercased() && $0.group != "base" }?.group
    }
    private func look(_ tag: String) -> Look? { looks.first { $0.tag == tag } }

    public var unitFill: String { look("unit")?.fillHex ?? "#D5E3F8" }
    public var boxFill: String { look("box")?.fillHex ?? "#1E293B" }
    public var noteFill: String { look("note")?.fillHex ?? "#FEF08A" }

    public static func isLight(_ hex: String) -> Bool {
        guard let value = Int(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) else { return true }
        let r = Double((value >> 16) & 0xFF), g = Double((value >> 8) & 0xFF), b = Double(value & 0xFF)
        return (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255.0 > 0.55
    }

    // MARK: - Applying it

    /// Draws `node` as its tags say. Does nothing to a node without tags, or one the owner restyled by hand.
    public func apply(to node: inout NodeModel) {
        guard !node.tags.isEmpty, !node.hasOwnLook else { return }
        for look in node.tags.compactMap({ look($0) }) {
            if let shape = look.shape, !node.isContainer, !node.isTextNote { node.shape = shape }
            if let fill = look.fillHex { setFill(fill, on: &node) }
        }
    }

    /// Back to the plain unit or box look, then the tags on top. Used when the tags themselves change.
    public func restyle(_ node: inout NodeModel) {
        node.hasOwnLook = false
        guard !node.isTextNote else { return }
        if !node.isContainer { node.shape = look("unit")?.shape ?? .roundedRect }
        setFill(node.isContainer ? boxFill : unitFill, on: &node)
        apply(to: &node)
    }

    /// True when the unit does not look the way its meaning says, so somebody chose its colour or shape by hand.
    public func looksChosen(_ node: NodeModel) -> Bool {
        var plain = node
        restyle(&plain)
        return node.hasOwnLook || (!node.isTextNote && (plain.fillColorHex.uppercased() != node.fillColorHex.uppercased() || plain.shape != node.shape))
    }

    private func setFill(_ fill: String, on node: inout NodeModel) {
        node.fillColorHex = fill
        let light = Self.isLight(fill)
        node.strokeColorHex = light || node.isContainer ? "#475569" : "#1D4ED8"
        node.textColorHex = light ? "#1E293B" : "#FFFFFF"
    }

    /// Tags cleaned to at most one per group (the last one wins), in "kind, status" order.
    public func normalized(_ tags: [String]) -> [String] {
        ["kind", "status"].compactMap { group in tags.last { self.group(of: $0) == group }?.lowercased() }
    }
}
