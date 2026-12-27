import CoreGraphics
import Foundation

/// A link as it is shown: ends inside a closed box are drawn at that box, and several links that then run
/// between the same two units are drawn as one ("3 links"). Canvas, presentation, export and layout all use this.
public struct RenderableLink: Identifiable, Sendable {
    public var id: UUID { link.id }
    public private(set) var link: LinkModel
    public let sourceID: UUID
    public let targetID: UUID
    /// The links of the map that this line stands for.
    public let ids: [UUID]
    public var isMerged: Bool { ids.count > 1 }
    /// Where arrows at a busy unit were moved to (`LinkSpacing`)
    public internal(set) var ends = LinkEnds()
    /// Where units lie over it (`HiddenLines`; set for drawing only)
    public internal(set) var hidden: [HiddenPart] = []

    func lying(in loop: LinkLoop?) -> RenderableLink { var line = self; line.link.loop = loop; return line }

    /// `links` must not be empty; the first one gives the line its curve, colour and direction.
    init(_ links: [LinkModel], sourceID: UUID, targetID: UUID, reversed: [Bool]) {
        var line = links[0]
        if links.count > 1 {
            line.label = "\(links.count) links"
            // Bit 1 = arrow at the target, bit 2 = at the source; a link running the other way swaps them
            let arrows = zip(links, reversed).reduce(0) { sum, item in
                let raw = item.0.arrowState.rawValue
                return sum | (item.1 ? (raw & 1) << 1 | (raw & 2) >> 1 : raw)
            }
            line.arrowState = LinkArrowState(rawValue: arrows) ?? .both
        }
        link = line
        ids = links.map(\.id)
        self.sourceID = sourceID
        self.targetID = targetID
    }

    /// The same line after its links changed (cheap: no tree walk, used on every drag frame).
    func refreshed(from document: DocumentModel) -> RenderableLink {
        guard let updated = document.links[id] else { return self }
        var line = self
        guard isMerged else {
            line.link = updated
            return line.lying(in: updated.loop ?? link.loop)
        }
        line.link.curvatureOffset = updated.curvatureOffset
        line.link.way = updated.way
        return line.lying(in: updated.loop ?? link.loop)
    }
}

extension ContainmentEngine {
    public static func visibleLinks(in document: DocumentModel) -> [RenderableLink] {
        struct Line { var links: [LinkModel]; var source: UUID; var target: UUID; var reversed: [Bool] }
        var lines: [Line] = [], shared: [Set<UUID>: Int] = [:], shown: [UUID: UUID] = [:]
        func visible(_ id: UUID) -> UUID {
            if let known = shown[id] { return known }
            let found = visibleAncestor(for: id, in: document)
            shown[id] = found
            return found
        }
        for link in document.linkOrder.compactMap({ document.links[$0] }) {
            let source = visible(link.sourceNodeID), target = visible(link.targetNodeID)
            // Both ends in one closed box: not shown. A unit linked to itself is shown while the unit is.
            if source == target && (link.sourceNodeID != link.targetNodeID || source != link.sourceNodeID) { continue }
            // Only lines that end at a stand-in are merged: links drawn between two open units stay separate
            guard source != link.sourceNodeID || target != link.targetNodeID else {
                lines.append(Line(links: [link], source: source, target: target, reversed: [false]))
                continue
            }
            if let i = shared[[source, target]] {
                lines[i].links.append(link)
                lines[i].reversed.append(lines[i].source != source)
            } else {
                shared[[source, target]] = lines.count
                lines.append(Line(links: [link], source: source, target: target, reversed: [false]))
            }
        }
        let drawn = lines.map { RenderableLink($0.links, sourceID: $0.source, targetID: $0.target, reversed: $0.reversed) }
        return LinkSpacing.keepingDistance(LayoutEngine.layingLoops(drawn, in: document), in: document)
    }
}
