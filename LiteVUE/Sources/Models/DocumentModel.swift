import Foundation
import CoreGraphics

// MARK: - Layout Constants

public struct LayoutConstants {
    public static let containerPadding: CGFloat = 12.0 // Shrunk margin for tighter visual layout
    public static let containerHeaderHeight: CGFloat = 22.0 // Smallest title band; see ContainmentEngine.conceptHeaderHeight
    public static let collapsedContainerHeight: CGFloat = 30.0 // Compact collapsed height
    public static let minNodeWidth: CGFloat = 36.0
    public static let minNodeHeight: CGFloat = 22.0
    /// Half the side of a resize handle's press/hover square, in screen points at every zoom
    /// (the drawn square is 8 pt). One value for the view's hit area, the cursor and `CanvasViewModel.resizeHandle(at:)`.
    public static let resizeHandleHitRadius: CGFloat = 9.0
}

// MARK: - Rough Position

/// "Put it near that one." A wish for automatic layout, never a coordinate; dragging a unit by hand is unaffected.
public struct PlaceHint: Codable, Sendable, Equatable {
    public enum Side: String, Codable, Sendable, CaseIterable { case near, above, below, left, right }
    public var anchorID: UUID
    public var side: Side
    public init(anchorID: UUID, side: Side) { self.anchorID = anchorID; self.side = side }
}

// MARK: - Node Model

public struct NodeModel: Identifiable, Codable, Sendable, Equatable {
    public var id: UUID
    public var label: String
    public var notes: String
    public var x: CGFloat
    public var y: CGFloat
    public var width: CGFloat
    public var height: CGFloat
    public var shape: NodeShapeType
    public var fillColorHex: String
    public var strokeColorHex: String
    public var textColorHex: String
    public var strokeWidth: CGFloat
    /// The font size drawn on screen and in exports.
    public var fontSize: CGFloat
    /// The font size the user picked, restored when the node leaves a container (nesting may have
    /// shown it smaller). nil in older files, where `fontSize` is the choice.
    public var chosenFontSize: CGFloat?
    /// A web link or file attached to the node (VUE's "resource"): `https://…`, `file:///…` or an absolute path.
    public var resource: String?
    /// What the unit is ("decision", "done", …). `LookTable` turns this into a shape and colour.
    public var tags: [String] = []
    /// Optional short name used by the text language (`Payment service #pay`), needed when two units share a label.
    public var shortName: String?
    /// True once a tagged unit was recoloured or reshaped by hand: `LookTable` then leaves it alone.
    public var hasOwnLook: Bool = false
    /// Which unit automatic layout should keep this one beside.
    public var placeHint: PlaceHint?
    /// Marked by the person as worth a look, with their words ("" for none). nil when not marked.
    public var mark: String?

    // Hierarchical Nesting / Containment
    public var parentID: UUID?
    public var childIDs: [UUID]
    public var isContainer: Bool
    public var isCollapsed: Bool
    public var isTextNote: Bool

    public var rect: CGRect {
        get { CGRect(x: x, y: y, width: width, height: height) }
        set {
            x = newValue.origin.x
            y = newValue.origin.y
            width = newValue.size.width
            height = newValue.size.height
        }
    }

    /// The attached resource as something the system can open, or nil when there is none or it is not
    /// a usable address. Paths (`/…`, `~/…`) become file URLs; a bare `example.com` becomes https.
    public var resourceURL: URL? {
        guard let raw = resource?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        if raw.hasPrefix("/") || raw.hasPrefix("~") {
            return URL(fileURLWithPath: (raw as NSString).expandingTildeInPath)
        }
        if let url = URL(string: raw), let scheme = url.scheme, !scheme.isEmpty, url.host != nil || scheme == "file" || scheme == "mailto" {
            return url
        }
        if !raw.contains(" "), raw.contains("."), let url = URL(string: "https://" + raw), url.host != nil {
            return url
        }
        return nil
    }

    public var effectiveRect: CGRect {
        if isContainer && isCollapsed {
            // A closed box is as wide as its title needs; `width` keeps the size it opens to
            let title = ContainmentEngine.headerMinimumWidth(for: self)
            return CGRect(x: x, y: y, width: title > 0 ? min(width, title) : width, height: LayoutConstants.collapsedContainerHeight)
        }
        return rect
    }

    public var center: CGPoint {
        let r = effectiveRect
        return CGPoint(x: r.origin.x + r.width / 2.0, y: r.origin.y + r.height / 2.0)
    }

    enum CodingKeys: String, CodingKey {
        case id, label, notes, x, y, width, height, shape
        case fillColorHex, strokeColorHex, textColorHex, strokeWidth, fontSize, chosenFontSize, resource
        case parentID, childIDs, isContainer, isCollapsed, isTextNote
        case tags, shortName, hasOwnLook, placeHint, mark
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        label = try container.decode(String.self, forKey: .label)
        notes = try container.decodeIfPresent(String.self, forKey: .notes) ?? ""
        x = try container.decode(CGFloat.self, forKey: .x)
        y = try container.decode(CGFloat.self, forKey: .y)
        width = try container.decode(CGFloat.self, forKey: .width)
        height = try container.decode(CGFloat.self, forKey: .height)
        shape = try container.decode(NodeShapeType.self, forKey: .shape)
        fillColorHex = try container.decode(String.self, forKey: .fillColorHex)
        strokeColorHex = try container.decode(String.self, forKey: .strokeColorHex)
        textColorHex = try container.decode(String.self, forKey: .textColorHex)
        strokeWidth = try container.decode(CGFloat.self, forKey: .strokeWidth)
        fontSize = try container.decode(CGFloat.self, forKey: .fontSize)
        chosenFontSize = try container.decodeIfPresent(CGFloat.self, forKey: .chosenFontSize)
        resource = try container.decodeIfPresent(String.self, forKey: .resource)
        parentID = try container.decodeIfPresent(UUID.self, forKey: .parentID)
        childIDs = try container.decodeIfPresent([UUID].self, forKey: .childIDs) ?? []
        isContainer = try container.decodeIfPresent(Bool.self, forKey: .isContainer) ?? false
        isCollapsed = try container.decodeIfPresent(Bool.self, forKey: .isCollapsed) ?? false
        isTextNote = try container.decodeIfPresent(Bool.self, forKey: .isTextNote) ?? false
        tags = try container.decodeIfPresent([String].self, forKey: .tags) ?? []
        shortName = try container.decodeIfPresent(String.self, forKey: .shortName)
        hasOwnLook = try container.decodeIfPresent(Bool.self, forKey: .hasOwnLook) ?? false
        placeHint = try container.decodeIfPresent(PlaceHint.self, forKey: .placeHint)
        mark = try container.decodeIfPresent(String.self, forKey: .mark)
    }

    public init(
        id: UUID = UUID(),
        label: String = "Concept",
        notes: String = "",
        x: CGFloat = 100,
        y: CGFloat = 100,
        width: CGFloat = 115,
        height: CGFloat = 44,
        shape: NodeShapeType = .roundedRect,
        fillColorHex: String = "#3B82F6",
        strokeColorHex: String = "#1D4ED8",
        textColorHex: String = "#FFFFFF",
        strokeWidth: CGFloat = 2.0,
        fontSize: CGFloat = 14.0,
        parentID: UUID? = nil,
        childIDs: [UUID] = [],
        isContainer: Bool = false,
        isCollapsed: Bool = false,
        isTextNote: Bool = false
    ) {
        self.id = id
        self.label = label
        self.notes = notes
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.shape = shape
        self.fillColorHex = fillColorHex
        self.strokeColorHex = strokeColorHex
        self.textColorHex = textColorHex
        self.strokeWidth = strokeWidth
        self.fontSize = fontSize
        self.parentID = parentID
        self.childIDs = childIDs
        self.isContainer = isContainer
        self.isCollapsed = isCollapsed
        self.isTextNote = isTextNote
    }
}

// MARK: - Link Model

public enum LinkArrowState: Int, Codable, Sendable {
    case none = 0
    case target = 1
    case source = 2
    case both = 3
}

/// Which edge a loop goes out through.
public enum LoopSide: Int, Codable, Sendable, CaseIterable { case right, bottom, left, top }

/// How the loop of a link lies: one from a unit to a box it is in, or to itself.
public struct LinkLoop: Codable, Sendable, Equatable {
    public var side: LoopSide
    /// How far the turn lies outside the edge, and how far from the middle of the unit along that edge.
    public var reach: CGFloat = 24
    public var along: CGFloat = 0
}

/// A curve with two bends, relative to the line between the middles of its two units, so that it follows them.
/// `curvatureOffset` is the middle of the two bends, so dragging the handle moves the whole curve and keeps its form.
public struct LinkWay: Codable, Sendable, Equatable {
    /// The first bend is `curvatureOffset + skew` to the side, the second `curvatureOffset - skew`
    public var skew: CGFloat
    /// Where the bends are between the two units, 0...1
    public var from: CGFloat
    public var to: CGFloat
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
    public var labelPosition: CGFloat // Parameter t in [0.1, 0.9]
    public var strokeColorHex: String
    public var strokeWidth: CGFloat
    /// True once a curve has been shaped by hand, which takes it out of automatic lane routing.
    public var isCurvatureManual: Bool
    /// Where the person laid the loop; nil = LiteVUE finds a free place. Unused while the link is not drawn as a loop.
    public var loop: LinkLoop?
    /// The way LiteVUE found around units and titles; nil = straight or one plain bend of `curvatureOffset`.
    public var way: LinkWay?
    /// Marked by the person as worth a look, as in `NodeModel.mark`.
    public var mark: String?

    /// Whether bundle rebalancing may assign this link's curvature.
    public var usesAutomaticCurvature: Bool {
        !isCurvatureManual && controlPoint1 == nil && controlPoint2 == nil
    }

    enum CodingKeys: String, CodingKey {
        case id, label, sourceNodeID, targetNodeID, controlPoint1, controlPoint2, curvatureOffset
        case arrowState, labelPosition, strokeColorHex, strokeWidth, isCurvatureManual, loop, way, mark
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        label = try container.decodeIfPresent(String.self, forKey: .label) ?? ""
        sourceNodeID = try container.decode(UUID.self, forKey: .sourceNodeID)
        targetNodeID = try container.decode(UUID.self, forKey: .targetNodeID)
        controlPoint1 = try container.decodeIfPresent(CGPoint.self, forKey: .controlPoint1)
        controlPoint2 = try container.decodeIfPresent(CGPoint.self, forKey: .controlPoint2)
        curvatureOffset = try container.decodeIfPresent(CGFloat.self, forKey: .curvatureOffset) ?? 0.0
        arrowState = try container.decodeIfPresent(LinkArrowState.self, forKey: .arrowState) ?? .target
        labelPosition = try container.decodeIfPresent(CGFloat.self, forKey: .labelPosition) ?? 0.5
        strokeColorHex = try container.decodeIfPresent(String.self, forKey: .strokeColorHex) ?? "#64748B"
        strokeWidth = try container.decodeIfPresent(CGFloat.self, forKey: .strokeWidth) ?? 2.0
        isCurvatureManual = try container.decodeIfPresent(Bool.self, forKey: .isCurvatureManual) ?? false
        loop = try container.decodeIfPresent(LinkLoop.self, forKey: .loop)
        way = try container.decodeIfPresent(LinkWay.self, forKey: .way)
        mark = try container.decodeIfPresent(String.self, forKey: .mark)
    }

    public init(
        id: UUID = UUID(),
        label: String = "",
        sourceNodeID: UUID,
        targetNodeID: UUID,
        controlPoint1: CGPoint? = nil,
        controlPoint2: CGPoint? = nil,
        curvatureOffset: CGFloat = 0.0,
        arrowState: LinkArrowState = .target,
        labelPosition: CGFloat = 0.5,
        strokeColorHex: String = "#64748B",
        strokeWidth: CGFloat = 2.0,
        isCurvatureManual: Bool = false
    ) {
        self.id = id
        self.label = label
        self.sourceNodeID = sourceNodeID
        self.targetNodeID = targetNodeID
        self.controlPoint1 = controlPoint1
        self.controlPoint2 = controlPoint2
        self.curvatureOffset = curvatureOffset
        self.arrowState = arrowState
        self.labelPosition = labelPosition
        self.strokeColorHex = strokeColorHex
        self.strokeWidth = strokeWidth
        self.isCurvatureManual = isCurvatureManual
    }
}

// MARK: - Pathway Model (Presentation Walkthrough)

public struct PathwayEntry: Identifiable, Codable, Sendable, Equatable {
    public var id: UUID
    public var nodeID: UUID
    public var label: String
    public var notes: String

    public init(id: UUID = UUID(), nodeID: UUID, label: String = "", notes: String = "") {
        self.id = id
        self.nodeID = nodeID
        self.label = label
        self.notes = notes
    }
}

public struct PathwayModel: Identifiable, Codable, Sendable, Equatable {
    public var id: UUID
    public var title: String
    public var entries: [PathwayEntry]

    public init(id: UUID = UUID(), title: String = "Main Pathway", entries: [PathwayEntry] = []) {
        self.id = id
        self.title = title
        self.entries = entries
    }
}

// MARK: - Document Model

public struct DocumentModel: Identifiable, Codable, Sendable, Equatable {
    public var id: UUID
    public var title: String
    public var version: String
    public var nodes: [UUID: NodeModel]
    public var links: [UUID: LinkModel]
    public var pathways: [PathwayModel]
    public var activePathwayID: UUID?
    public var nodeOrder: [UUID]
    public var linkOrder: [UUID]

    public init(
        id: UUID = UUID(),
        title: String = "Untitled Map",
        version: String = "1.0",
        nodes: [UUID: NodeModel] = [:],
        links: [UUID: LinkModel] = [:],
        pathways: [PathwayModel] = [],
        activePathwayID: UUID? = nil,
        nodeOrder: [UUID]? = nil,
        linkOrder: [UUID]? = nil
    ) {
        self.id = id
        self.title = title
        self.version = version
        self.nodes = nodes
        self.links = links
        self.pathways = pathways
        self.activePathwayID = activePathwayID
        self.nodeOrder = nodeOrder ?? nodes.values.sorted { n1, n2 in
            if n1.y == n2.y { return n1.x < n2.x }
            return n1.y < n2.y
        }.map(\.id)
        self.linkOrder = linkOrder ?? Array(links.keys)
    }

    enum CodingKeys: String, CodingKey {
        case id, title, version, nodes, links, pathways, activePathwayID, nodeOrder, linkOrder
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        version = try container.decode(String.self, forKey: .version)
        nodes = try container.decode([UUID: NodeModel].self, forKey: .nodes)
        links = try container.decode([UUID: LinkModel].self, forKey: .links)
        pathways = try container.decodeIfPresent([PathwayModel].self, forKey: .pathways) ?? []
        activePathwayID = try container.decodeIfPresent(UUID.self, forKey: .activePathwayID)
        
        if let savedNodeOrder = try container.decodeIfPresent([UUID].self, forKey: .nodeOrder) {
            nodeOrder = savedNodeOrder
        } else {
            nodeOrder = nodes.values.sorted { n1, n2 in
                if n1.y == n2.y { return n1.x < n2.x }
                return n1.y < n2.y
            }.map(\.id)
        }

        if let savedLinkOrder = try container.decodeIfPresent([UUID].self, forKey: .linkOrder) {
            linkOrder = savedLinkOrder
        } else {
            linkOrder = Array(links.keys)
        }

        repairOrderingAndReferences()
    }

    /// Links and nodes render only through the order arrays, so a file whose arrays and dictionaries
    /// disagree would silently hide content. Reconciles them and drops links to missing nodes.
    private mutating func repairOrderingAndReferences() {
        let existingNodes = nodes
        links = links.filter { existingNodes[$0.value.sourceNodeID] != nil && existingNodes[$0.value.targetNodeID] != nil }

        var seenLinks = Set<UUID>()
        let existingLinks = links
        linkOrder = linkOrder.filter { existingLinks[$0] != nil && seenLinks.insert($0).inserted }
        linkOrder.append(contentsOf: links.keys.filter { !seenLinks.contains($0) }.sorted { $0.uuidString < $1.uuidString })

        var seenNodes = Set<UUID>()
        nodeOrder = nodeOrder.filter { existingNodes[$0] != nil && seenNodes.insert($0).inserted }
        nodeOrder.append(contentsOf: nodes.keys.filter { !seenNodes.contains($0) }.sorted { $0.uuidString < $1.uuidString })
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(version, forKey: .version)
        try container.encode(nodes, forKey: .nodes)
        try container.encode(links, forKey: .links)
        try container.encode(pathways, forKey: .pathways)
        try container.encode(activePathwayID, forKey: .activePathwayID)
        try container.encode(nodeOrder, forKey: .nodeOrder)
        try container.encode(linkOrder, forKey: .linkOrder)
    }

    /// Serializes document to UTF-8 JSON data
    public func toJSONData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    /// Deserializes document from UTF-8 JSON data
    public static func fromJSONData(_ data: Data) throws -> DocumentModel {
        let decoder = JSONDecoder()
        var document = try decoder.decode(DocumentModel.self, from: data)
        // Meaning is stored, look is derived: tagged units follow today's LookTable
        for (id, node) in document.nodes where !node.tags.isEmpty {
            var styled = node
            LookTable.current.apply(to: &styled)
            document.nodes[id] = styled
        }
        return document
    }
}

// MARK: - String Formatting Extensions

extension String {
    /// Strips leading markdown headings (#, ##), bullets (•, -, *), and numbered list prefixes (1., 2.)
    public var strippedFormattingPrefix: String {
        return self.replacingOccurrences(of: #"^(#+\s*|[•\-*]\s*|\d+\.\s*)"#, with: "", options: .regularExpression)
    }
}
