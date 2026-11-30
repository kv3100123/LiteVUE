import Foundation
import CoreGraphics
#if canImport(AppKit)
import AppKit
#endif

/// Importer that translates legacy Tufts VUE XML (.vue) files into LiteVUE DocumentModel
public final class LegacyVUEImporter: NSObject, XMLParserDelegate, @unchecked Sendable {
    private var document: DocumentModel = DocumentModel()
    private var legacyIDToUUID: [String: UUID] = [:]
    
    // Parser state
    private var currentElement: String = ""
    private var currentText: String = ""
    
    // Node parsing state
    private var currentNodeID: UUID?
    private var currentLinkID: UUID?
    private var currentParentStack: [UUID] = []
    private var childStack: [(id: UUID, isContainerNode: Bool)] = []
    
    private var pendingEndpoints: [UUID: (sourceID: String?, targetID: String?)] = [:]
    private var tempControlPoints: [CGPoint] = []
    private var pendingControlPoints: [UUID: [CGPoint]] = [:]
    private var linkParseOrder: [UUID] = []

    /// A VUE pathway as read from the file. Node IDs resolve once the whole map has been parsed.
    private struct PendingPathway {
        var label: String
        var entries: [(legacyID: String, notes: String)] = []
        var notesByLegacyID: [String: String] = [:]
    }
    private var pendingPathways: [PendingPathway] = []
    private var isInsidePathway = false
    private var currentPathEntryIndex: Int?
    /// Nodes whose file set a fill or text color. VUE's default is black text on no fill, which
    /// must not fall through to LiteVUE's new-node defaults of white text on blue.
    private var nodesWithFill = Set<UUID>()
    private var nodesWithTextColor = Set<UUID>()

    public static func importVUE(from data: Data, title: String = "Imported VUE Map") -> Result<DocumentModel, Error> {
        let importer = LegacyVUEImporter()
        importer.document.title = title
        
        // Tufts VUE files often have comments before <?xml ... ?>, which triggers NSXMLParser error 111.
        // Sanitize by starting from <?xml or <LW-MAP
        var parseData = data
        if let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .ascii) {
            if let xmlRange = text.range(of: "<?xml") {
                let sanitized = String(text[xmlRange.lowerBound...])
                if let d = sanitized.data(using: .utf8) { parseData = d }
            } else if let mapRange = text.range(of: "<LW-MAP") {
                let sanitized = String(text[mapRange.lowerBound...])
                if let d = sanitized.data(using: .utf8) { parseData = d }
            }
        }

        let parser = XMLParser(data: parseData)
        parser.delegate = importer
        if parser.parse() {
            // Post-process links to wire up source and target UUIDs
            importer.applyVUEColorDefaults()
            importer.widenNodesToFitLabels()
            importer.layOutNestedChildren()
            importer.resolveLinkEndpoints()
            importer.resolvePathways()
            return .success(importer.document)
        } else if let error = parser.parserError {
            return .failure(error)
        } else {
            return .failure(NSError(domain: "LiteVUE", code: -1, userInfo: [NSLocalizedDescriptionKey: "Unknown XML parsing error"]))
        }
    }

    public static func importVUE(fromFile path: String) -> Result<DocumentModel, Error> {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else {
            return .failure(NSError(domain: "LiteVUE", code: -2, userInfo: [NSLocalizedDescriptionKey: "Failed to read file at \(path)"]))
        }
        let filename = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
        return importVUE(from: data, title: filename)
    }

    // MARK: - XMLParserDelegate

    public func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        currentElement = elementName
        currentText = ""

        if elementName == "pathway" {
            isInsidePathway = true
            pendingPathways.append(PendingPathway(label: decodeVUEText(attributeDict["label"] ?? "")))
        } else if isInsidePathway {
            // Current files use <pathEntry nodeID="5">; older ones list <id>5</id> and keep the
            // notes in <ElementPropertyList id="5" pathwayNotes="..."/>
            if elementName == "pathEntry", let legacyID = attributeDict["nodeID"], !pendingPathways.isEmpty {
                pendingPathways[pendingPathways.count - 1].entries.append((legacyID, ""))
                currentPathEntryIndex = pendingPathways[pendingPathways.count - 1].entries.count - 1
            } else if elementName == "ElementPropertyList", let legacyID = attributeDict["id"],
                      let notes = attributeDict["pathwayNotes"], !pendingPathways.isEmpty {
                pendingPathways[pendingPathways.count - 1].notesByLegacyID[legacyID] = decodeVUEText(notes)
            }
        } else if elementName == "child" {
            let type = attributeDict["xsi:type"] ?? ""
            let legacyID = attributeDict["ID"] ?? UUID().uuidString
            let uuid = UUID()
            legacyIDToUUID[legacyID] = uuid

            if type == "node" || type == "group" {
                var node = NodeModel(id: uuid)
                node.label = decodeVUEText(attributeDict["label"] ?? (type == "group" ? "Container" : "Node"))
                if let xStr = attributeDict["x"], let x = Double(xStr) { node.x = CGFloat(x) }
                if let yStr = attributeDict["y"], let y = Double(yStr) { node.y = CGFloat(y) }
                if let wStr = attributeDict["width"], let w = Double(wStr) { node.width = max(CGFloat(w), 60.0) }
                if let hStr = attributeDict["height"], let h = Double(hStr) { node.height = max(CGFloat(h), 30.0) }
                if let swStr = attributeDict["strokeWidth"], let sw = Double(swStr) { node.strokeWidth = CGFloat(sw) }
                if type == "group" { node.isContainer = true }

                // Check parent hierarchy (nesting)
                if let currentParent = currentParentStack.last {
                    node.parentID = currentParent
                    if var parentNode = document.nodes[currentParent] {
                        parentNode.childIDs.append(uuid)
                        parentNode.isContainer = true
                        document.nodes[currentParent] = parentNode
                    }
                }

                currentParentStack.append(uuid)
                childStack.append((id: uuid, isContainerNode: true))
                currentNodeID = uuid
                document.nodes[uuid] = node
                document.nodeOrder.append(uuid)
            } else if type == "link" {
                var arrow: LinkArrowState = .target
                if let arrowStr = attributeDict["arrowState"], let arrowInt = Int(arrowStr) {
                    switch arrowInt {
                    case 1: arrow = .source // VUE ARROW_HEAD (point 1 / source)
                    case 2: arrow = .target // VUE ARROW_TAIL (point 2 / target)
                    case 3: arrow = .both   // VUE ARROW_BOTH
                    default: arrow = .none  // VUE ARROW_NONE
                    }
                }

                let link = LinkModel(
                    id: uuid,
                    label: decodeVUEText(attributeDict["label"] ?? ""),
                    sourceNodeID: UUID(), // Resolved later
                    targetNodeID: UUID(),
                    arrowState: arrow,
                    strokeColorHex: "#404040",
                    strokeWidth: attributeDict["strokeWidth"].flatMap(Double.init).map { max(CGFloat($0), 1.0) } ?? 1.0
                )
                currentLinkID = uuid
                linkParseOrder.append(uuid)
                pendingEndpoints[uuid] = (nil, nil)
                tempControlPoints.removeAll()
                childStack.append((id: uuid, isContainerNode: false))
                document.links[uuid] = link
            } else {
                childStack.append((id: uuid, isContainerNode: false))
            }
        } else if elementName == "shape" {
            if let nodeID = currentNodeID, var node = document.nodes[nodeID] {
                let shapeType = attributeDict["xsi:type"] ?? ""
                if shapeType == "roundRect" {
                    node.shape = .roundedRect
                } else if shapeType == "diamond" {
                    node.shape = .diamond
                } else if shapeType == "oval" || shapeType == "ellipse" {
                    node.shape = .ellipse
                } else if shapeType == "rectangle" {
                    node.shape = .rectangle
                } else {
                    node.shape = .roundedRect
                }
                document.nodes[nodeID] = node
            }
        } else if elementName == "resource", let top = childStack.last, top.isContainerNode,
                  document.nodes[top.id] != nil, let spec = attributeDict["spec"] {
            // VUE's attached link or file. Only the node's own resource (not an image child's), and not
            // VUE-internal "resource:/" files, which cannot be opened outside VUE.
            let trimmed = spec.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty && !trimmed.hasPrefix("resource:") {
                document.nodes[top.id]?.resource = trimmed
            }
        } else if elementName == "ctrlPoint0" || elementName == "ctrlPoint1" {
            if let xStr = attributeDict["x"], let yStr = attributeDict["y"],
               let x = Double(xStr), let y = Double(yStr) {
                tempControlPoints.append(CGPoint(x: CGFloat(x), y: CGFloat(y)))
            }
        }
    }

    public func parser(_ parser: XMLParser, foundCharacters string: String) {
        currentText += string
    }

    public func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        let trimmed = currentText.trimmingCharacters(in: .whitespacesAndNewlines)

        if isInsidePathway {
            let last = pendingPathways.count - 1
            switch elementName {
            case "pathway":
                isInsidePathway = false
            case "pathEntry":
                currentPathEntryIndex = nil
            case "id" where last >= 0 && !trimmed.isEmpty:
                pendingPathways[last].entries.append((trimmed, ""))
            case "notes" where last >= 0:
                if let entryIndex = currentPathEntryIndex {
                    pendingPathways[last].entries[entryIndex].notes = decodeVUEText(trimmed)
                }
            default:
                break
            }
            return
        }

        // A link nested in a group sits inside that node's element, so the link claims its own fields
        if currentLinkID == nil, let nodeID = currentNodeID, var node = document.nodes[nodeID] {
            switch elementName {
            case "fillColor":
                node.fillColorHex = cleanHex(trimmed)
                nodesWithFill.insert(nodeID)
            case "strokeColor":
                node.strokeColorHex = cleanHex(trimmed)
            case "textColor":
                node.textColorHex = cleanHex(trimmed)
                nodesWithTextColor.insert(nodeID)
            case "notes":
                node.notes = decodeVUEText(trimmed)
            case "font":
                if let size = fontSize(fromVUEFont: trimmed) {
                    node.fontSize = size
                }
            default:
                break
            }
            document.nodes[nodeID] = node
        }

        if let linkID = currentLinkID, var link = document.links[linkID] {
            switch elementName {
            case "ID1":
                let old = pendingEndpoints[linkID]
                pendingEndpoints[linkID] = (sourceID: trimmed, targetID: old?.targetID)
            case "ID2":
                let old = pendingEndpoints[linkID]
                pendingEndpoints[linkID] = (sourceID: old?.sourceID, targetID: trimmed)
            case "label":
                link.label = decodeVUEText(trimmed)
            case "strokeColor":
                link.strokeColorHex = cleanHex(trimmed)
            default:
                break
            }
            document.links[linkID] = link
        }

        if elementName == "child" {
            if let endedChild = childStack.popLast() {
                if endedChild.isContainerNode {
                    if let lastParent = currentParentStack.last, lastParent == endedChild.id {
                        currentParentStack.removeLast()
                        currentNodeID = currentParentStack.last
                    }
                }
            }

            if let linkID = currentLinkID {
                pendingControlPoints[linkID] = tempControlPoints
                currentLinkID = nil
            }
        }
    }

    private func resolveLinkEndpoints() {
        var validLinks: [UUID: LinkModel] = [:]
        var validLinkOrder: [UUID] = []
        for linkID in linkParseOrder {
            guard var link = document.links[linkID],
                  let endpoints = pendingEndpoints[linkID],
                  let sID = endpoints.sourceID,
                  let tID = endpoints.targetID,
                  let sourceUUID = legacyIDToUUID[sID],
                  let targetUUID = legacyIDToUUID[tID] else {
                continue
            }
            link.sourceNodeID = sourceUUID
            link.targetNodeID = targetUUID
            applyCurve(from: pendingControlPoints[linkID] ?? [], to: &link)
            validLinks[linkID] = link
            validLinkOrder.append(linkID)
        }
        document.links = validLinks
        document.linkOrder = validLinkOrder

        // Parallel links that VUE stacked on one line get their own lanes
        var balancedPairs = Set<Set<UUID>>()
        for link in validLinkOrder.compactMap({ validLinks[$0] }) {
            if balancedPairs.insert([link.sourceNodeID, link.targetNodeID]).inserted {
                GeometryMath.rebalanceLinkBundle(nodeAID: link.sourceNodeID, nodeBID: link.targetNodeID, in: &document)
            }
        }
    }

    /// Keeps pathways that still reach a node. VUE pathways can also stop on links, which LiteVUE
    /// pathways cannot, so those stops are left out.
    private func resolvePathways() {
        for pending in pendingPathways {
            let entries = pending.entries.compactMap { item -> PathwayEntry? in
                guard let nodeID = legacyIDToUUID[item.legacyID], document.nodes[nodeID] != nil else { return nil }
                let notes = item.notes.isEmpty ? (pending.notesByLegacyID[item.legacyID] ?? "") : item.notes
                return PathwayEntry(nodeID: nodeID, notes: notes)
            }
            guard !entries.isEmpty else { continue }
            document.pathways.append(PathwayModel(title: pending.label.isEmpty ? "Imported Pathway" : pending.label, entries: entries))
        }
        document.activePathwayID = document.pathways.first?.id
    }

    /// Converts VUE's absolute control points to a curvature offset, which stays valid when nodes
    /// move. One control point is a quadratic curve, whose apex lies halfway to the control point;
    /// the cubic offset that puts the apex at the same place is 2/3 of the perpendicular distance.
    private func applyCurve(from controlPoints: [CGPoint], to link: inout LinkModel) {
        guard !controlPoints.isEmpty,
              let source = document.nodes[link.sourceNodeID],
              let target = document.nodes[link.targetNodeID] else { return }
        let start = GeometryMath.linkAnchor(for: source, toward: target.center)
        let end = GeometryMath.linkAnchor(for: target, toward: source.center)
        let delta = end - start
        let normal = CGPoint(x: -delta.y, y: delta.x).normalized

        let distances = controlPoints.prefix(2).map { point -> CGFloat in
            let fromStart = point - start
            return fromStart.x * normal.x + fromStart.y * normal.y
        }
        let average = distances.reduce(0.0, +) / CGFloat(distances.count)
        link.curvatureOffset = distances.count == 1 ? average * 2.0 / 3.0 : average
        link.isCurvatureManual = abs(link.curvatureOffset) > 0.01
    }

    private func applyVUEColorDefaults() {
        for id in document.nodes.keys {
            guard var node = document.nodes[id] else { continue }
            if !nodesWithFill.contains(id) {
                node.fillColorHex = "#FFFFFF"
                if node.strokeColorHex == NodeModel(id: id).strokeColorHex {
                    node.strokeColorHex = "#94A3B8"
                }
            }
            if !nodesWithTextColor.contains(id) {
                node.textColorHex = "#000000"
            }
            document.nodes[id] = node
        }
    }

    /// Node sizes in the file were measured with VUE's own fonts, and LiteVUE draws labels in a
    /// wider bold face. Widens about the center so a label is not broken mid-word.
    private func widenNodesToFitLabels() {
        #if canImport(AppKit)
        for id in document.nodes.keys {
            guard var node = document.nodes[id] else { continue }
            let font = NSFont.systemFont(ofSize: node.fontSize, weight: .bold)
            let widestLine = node.label.components(separatedBy: "\n")
                .map { ceil(($0 as NSString).size(withAttributes: [.font: font]).width) }
                .max() ?? 0.0
            let neededWidth = widestLine + 24.0
            if neededWidth > node.width {
                node.x -= (neededWidth - node.width) / 2.0
                node.width = neededWidth
                document.nodes[id] = node
            }
        }
        #endif
    }

    /// VUE stacks children in a column under the parent's label, while LiteVUE keeps them below a
    /// header. Innermost parents go first so that outer containers fit around their final size.
    private func layOutNestedChildren() {
        func depth(of id: UUID) -> Int {
            var count = 0
            var current = document.nodes[id]?.parentID
            while let parentID = current {
                count += 1
                current = document.nodes[parentID]?.parentID
            }
            return count
        }
        let parents = document.nodes.values
            .filter { !$0.childIDs.isEmpty }
            .map(\.id)
            .sorted { depth(of: $0) > depth(of: $1) }
        for parentID in parents {
            ContainmentEngine.autoLayoutContainerChildren(containerID: parentID, columns: 1, in: &document)
        }
    }

    /// VUE writes line breaks in text as the literal entity `%nl;`.
    private func decodeVUEText(_ text: String) -> String {
        text.replacingOccurrences(of: "%nl;", with: "\n")
    }

    /// Reads the size from a VUE font descriptor such as `SansSerif-bold-14`.
    private func fontSize(fromVUEFont descriptor: String) -> CGFloat? {
        guard let last = descriptor.split(separator: "-").last, let size = Double(last), size > 0 else { return nil }
        return CGFloat(size)
    }

    private func cleanHex(_ hex: String) -> String {
        if hex.hasPrefix("#") { return hex }
        return "#" + hex
    }
}
