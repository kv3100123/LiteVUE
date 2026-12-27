import AppKit
import CoreGraphics

/// High-resolution vector PDF and bitmap PNG export engine for LiteVUE documents
public struct ExportEngine {

    public static func computeBounds(for document: DocumentModel, padding: CGFloat = 60.0) -> CGRect {
        guard !document.nodes.isEmpty else {
            return CGRect(x: 0, y: 0, width: 800, height: 600)
        }
        var minX: CGFloat = .greatestFiniteMagnitude
        var minY: CGFloat = .greatestFiniteMagnitude
        var maxX: CGFloat = -.greatestFiniteMagnitude
        var maxY: CGFloat = -.greatestFiniteMagnitude
        var visibleCount = 0

        for (_, node) in document.nodes {
            if ContainmentEngine.isHidden(nodeID: node.id, in: document) { continue }
            visibleCount += 1
            let r = node.effectiveRect
            minX = min(minX, r.minX)
            minY = min(minY, r.minY)
            maxX = max(maxX, r.maxX)
            maxY = max(maxY, r.maxY)
        }

        // Also account for curved links and control points so wide curves are fully captured
        for item in ContainmentEngine.visibleLinks(in: document) {
            guard let src = document.nodes[item.sourceID], let dst = document.nodes[item.targetID] else { continue }
            let link = item.link
            let geometry = LinkGeometry(item, source: src, target: dst)
            let curve = geometry.bezier

            minX = min(minX, curve.p0.x, curve.p3.x, curve.p1.x, curve.p2.x)
            minY = min(minY, curve.p0.y, curve.p3.y, curve.p1.y, curve.p2.y)
            maxX = max(maxX, curve.p0.x, curve.p3.x, curve.p1.x, curve.p2.x)
            maxY = max(maxY, curve.p0.y, curve.p3.y, curve.p1.y, curve.p2.y)

            if !link.label.isEmpty {
                let labelRect = geometry.labelRect(for: link.label)
                minX = min(minX, labelRect.minX)
                minY = min(minY, labelRect.minY)
                maxX = max(maxX, labelRect.maxX)
                maxY = max(maxY, labelRect.maxY)
            }
        }

        guard visibleCount > 0 else {
            return CGRect(x: 0, y: 0, width: 800, height: 600)
        }

        return CGRect(
            x: minX - padding,
            y: minY - padding,
            width: max(500, (maxX - minX) + padding * 2),
            height: max(400, (maxY - minY) + padding * 2)
        )
    }

    /// Renders the concept map into a high-resolution PNG image at the given scale (e.g. 2.0x for Retina)
    public static func renderToPNG(document: DocumentModel, scale: CGFloat = 2.0) -> Data? {
        let exportRect = computeBounds(for: document)
        let pixelWidth = Int(exportRect.width * scale)
        let pixelHeight = Int(exportRect.height * scale)

        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil,
                  width: pixelWidth,
                  height: pixelHeight,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else { return nil }

        // Scale for high DPI
        context.scaleBy(x: scale, y: scale)

        // Translate so exportRect.origin matches (0, 0) in CoreGraphics coordinate space
        context.translateBy(x: -exportRect.origin.x, y: exportRect.origin.y + exportRect.height)
        context.scaleBy(x: 1.0, y: -1.0)

        // Draw canvas contents
        drawCanvas(document: document, in: exportRect, context: context)

        guard let cgImage = context.makeImage() else { return nil }
        let bitmapRep = NSBitmapImageRep(cgImage: cgImage)
        return bitmapRep.representation(using: .png, properties: [:])
    }

    /// Renders the concept map into an infinite-resolution vector PDF file
    public static func renderToPDF(document: DocumentModel, to destinationURL: URL) -> Bool {
        let exportRect = computeBounds(for: document)
        var pageRect = CGRect(x: 0, y: 0, width: exportRect.width, height: exportRect.height)
        guard let consumer = CGDataConsumer(url: destinationURL as CFURL),
              let context = CGContext(consumer: consumer, mediaBox: &pageRect, nil) else {
            return false
        }

        context.beginPDFPage(nil)

        // CoreGraphics PDF space is standard lower-left origin
        // Map exportRect (minX, minY, width, height) to pageRect (0, 0, width, height) with flipped Y
        context.saveGState()
        context.translateBy(x: -exportRect.minX, y: exportRect.height + exportRect.minY)
        context.scaleBy(x: 1.0, y: -1.0)

        drawCanvas(document: document, in: exportRect, context: context)

        context.restoreGState()
        context.endPDFPage()
        context.closePDF()
        return true
    }

    // MARK: - Core Drawing Pipeline

    private static func drawCanvas(document: DocumentModel, in rect: CGRect, context: CGContext) {
        // 1. Draw clean paper white / neutral background
        context.setFillColor(CGColor(red: 0.98, green: 0.98, blue: 0.99, alpha: 1.0))
        context.fill(rect)

        // 2. Draw subtle light dot grid
        context.setFillColor(CGColor(red: 0.75, green: 0.78, blue: 0.84, alpha: 0.45))
        let step: CGFloat = 28.0
        var gx = floor(rect.minX / step) * step
        while gx <= rect.maxX {
            var gy = floor(rect.minY / step) * step
            while gy <= rect.maxY {
                context.fillEllipse(in: CGRect(x: gx - 1.0, y: gy - 1.0, width: 2.0, height: 2.0))
                gy += step
            }
            gx += step
        }

        // 3. Collect Ordered Nodes (Containers first, then children)
        var orderedNodes: [NodeModel] = []
        var visited = Set<UUID>()
        func addHierarchy(id: UUID) {
            guard !visited.contains(id), let node = document.nodes[id] else { return }
            visited.insert(id)
            if !ContainmentEngine.isHidden(nodeID: id, in: document) {
                orderedNodes.append(node)
            }
            for cID in node.childIDs {
                addHierarchy(id: cID)
            }
        }
        for nID in document.nodeOrder {
            guard let node = document.nodes[nID] else { continue }
            if node.parentID == nil || document.nodes[node.parentID!] == nil {
                addHierarchy(id: nID)
            }
        }
        for nID in document.nodes.keys {
            if !visited.contains(nID) {
                addHierarchy(id: nID)
            }
        }

        // Layer 1: Draw Expanded Containers (Container background cards & frames behind links)
        for n in orderedNodes.filter({ $0.isContainer && !$0.isCollapsed }) {
            drawNode(n, in: context)
        }

        // Layer 2: Draw Links in document.linkOrder (Splines, arrowheads & labels on top of container backgrounds)
        let lines = HiddenLines.visibleLinks(in: document)
        for item in lines {
            guard let src = document.nodes[item.sourceID], let dst = document.nodes[item.targetID] else { continue }
            let link = item.link

            let geometry = LinkGeometry(item, source: src, target: dst)
            let bezier = geometry.bezier
            let startP = geometry.start
            let endP = geometry.end

            let linkColor = NSColor(hex: link.strokeColorHex) ?? NSColor(calibratedRed: 0.60, green: 0.68, blue: 0.80, alpha: 0.85)

            // Draw Spline
            context.setStrokeColor(linkColor.cgColor)
            context.setLineWidth(link.strokeWidth)
            context.beginPath()
            context.move(to: bezier.p0)
            context.addCurve(to: bezier.p3, control1: bezier.p1, control2: bezier.p2)
            context.strokePath()

            // Draw Arrowhead
            if link.arrowState == .target || link.arrowState == .both {
                drawArrowhead(at: endP, tangent: bezier.tangent(at: 1.0), color: linkColor.cgColor, in: context)
            }
            if link.arrowState == .source || link.arrowState == .both {
                let revTangent = CGPoint(x: -bezier.tangent(at: 0.0).x, y: -bezier.tangent(at: 0.0).y)
                drawArrowhead(at: startP, tangent: revTangent, color: linkColor.cgColor, in: context)
            }

            // Draw Pinned Label Pill (360° rotationally-invariant Golden Ratio position)
            if !link.label.isEmpty {
                drawLabelPill(text: link.label, center: geometry.labelPoint, fontSize: geometry.labelFontSize, in: context)
            }
        }

        // Layer 3: Draw Leaf Nodes & Collapsed Containers (Rendered on top of links)
        for n in orderedNodes.filter({ !$0.isContainer || $0.isCollapsed }) {
            drawNode(n, in: context)
        }

        // Layer 4: where a unit lies over a line, the line shows through
        for item in lines where !item.hidden.isEmpty {
            guard let source = document.nodes[item.sourceID], let target = document.nodes[item.targetID] else { continue }
            let curve = LinkGeometry(item, source: source, target: target).bezier, width = item.link.strokeWidth
            let color = NSColor(hex: item.link.strokeColorHex) ?? NSColor(calibratedRed: 0.60, green: 0.68, blue: 0.80, alpha: 0.85)
            for hidden in item.hidden {
                let part = curve.part(hidden.range), color = hidden.isOnDark ? NSColor(hex: HiddenLineStyle.colorOnDark) ?? color : color
                func stroke(_ color: NSColor, _ width: CGFloat) {
                    context.setStrokeColor(color.cgColor)
                    context.setLineWidth(width)
                    context.beginPath()
                    context.move(to: part.p0)
                    context.addCurve(to: part.p3, control1: part.p1, control2: part.p2)
                    context.strokePath()
                }
                stroke(color.withAlphaComponent(HiddenLineStyle.opacity), width * HiddenLineStyle.width)
                context.saveGState()
                context.setLineDash(phase: 0, lengths: [HiddenLineStyle.dash, HiddenLineStyle.dash])
                stroke(color, width * HiddenLineStyle.dotWidth)
                context.restoreGState()
            }
        }
    }

    private static func drawArrowhead(at point: CGPoint, tangent: CGPoint, color: CGColor, in context: CGContext) {
        let angle = atan2(tangent.y, tangent.x)
        let arrowLength: CGFloat = 12.0
        let arrowAngle: CGFloat = .pi / 6.0

        let a1 = CGPoint(
            x: point.x - arrowLength * cos(angle - arrowAngle),
            y: point.y - arrowLength * sin(angle - arrowAngle)
        )
        let a2 = CGPoint(
            x: point.x - arrowLength * cos(angle + arrowAngle),
            y: point.y - arrowLength * sin(angle + arrowAngle)
        )

        context.setFillColor(color)
        context.beginPath()
        context.move(to: point)
        context.addLine(to: a1)
        context.addLine(to: a2)
        context.closePath()
        context.fillPath()
    }

    private static func drawLabelPill(text: String, center: CGPoint, fontSize: CGFloat, in context: CGContext) {
        let font = NSFont.systemFont(ofSize: fontSize, weight: .semibold), k = fontSize / 11 // same size as on the canvas
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .center
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor(calibratedRed: 0.12, green: 0.16, blue: 0.24, alpha: 1.0),
            .paragraphStyle: paragraphStyle
        ]
        let str = NSAttributedString(string: text, attributes: attrs)
        let bounds = str.boundingRect(with: CGSize(width: 480, height: 1000), options: [.usesLineFragmentOrigin, .usesFontLeading])
        let pillRect = CGRect(
            x: center.x - bounds.width / 2.0 - 12 * k,
            y: center.y - bounds.height / 2.0 - 5 * k,
            width: bounds.width + 24 * k,
            height: bounds.height + 10 * k
        )

        // Pill background
        context.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.96))
        let cornerRadius = min(pillRect.height / 2.0, 12.0)
        let path = CGPath(roundedRect: pillRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
        context.addPath(path)
        context.fillPath()

        // Pill border
        context.setStrokeColor(CGColor(red: 0.23, green: 0.51, blue: 0.96, alpha: 0.65))
        context.setLineWidth(1.0)
        context.addPath(path)
        context.strokePath()

        // Draw text
        let textRect = CGRect(
            x: center.x - bounds.width / 2.0,
            y: center.y - bounds.height / 2.0,
            width: bounds.width,
            height: bounds.height
        )

        let graphicsContext = NSGraphicsContext(cgContext: context, flipped: true)
        let old = NSGraphicsContext.current
        NSGraphicsContext.current = graphicsContext
        str.draw(with: textRect, options: [.usesLineFragmentOrigin, .usesFontLeading])
        NSGraphicsContext.current = old
    }

    private static func drawChildCountBadge(count: Int, in rect: CGRect, headerH: CGFloat, color: NSColor = .secondaryLabelColor, context: CGContext) {
        let badgeText = "\(count)"
        let badgeFont = NSFont.monospacedSystemFont(ofSize: 9.5, weight: .bold)
        let badgeAttrs: [NSAttributedString.Key: Any] = [
            .font: badgeFont,
            .foregroundColor: color
        ]
        let badgeStr = NSAttributedString(string: badgeText, attributes: badgeAttrs)
        let bSize = badgeStr.size()
        let badgePillRect = CGRect(
            x: rect.maxX - bSize.width - 20.0,
            y: rect.minY + (headerH - bSize.height - 4.0) / 2.0,
            width: bSize.width + 10.0,
            height: bSize.height + 4.0
        )
        context.setFillColor(color.withAlphaComponent(0.12).cgColor)
        let badgePath = CGPath(roundedRect: badgePillRect, cornerWidth: badgePillRect.height / 2.0, cornerHeight: badgePillRect.height / 2.0, transform: nil)
        context.addPath(badgePath)
        context.fillPath()
        let badgeTextRect = CGRect(
            x: badgePillRect.origin.x + 5.0,
            y: badgePillRect.origin.y + 2.0,
            width: bSize.width,
            height: bSize.height
        )
        badgeStr.draw(in: badgeTextRect)
    }

    private static func drawNode(_ node: NodeModel, in context: CGContext) {
        let isTextNote = (node.isTextNote && node.shape == .rectangle)
        let rect = node.effectiveRect
        let nsFill = NSColor(hex: node.fillColorHex) ?? NSColor.systemBlue
        let nsStroke = NSColor(hex: node.strokeColorHex) ?? NSColor(calibratedWhite: 0.65, alpha: 0.6)

        // Expanded containers: lighter body; the header band (drawn below) keeps the node's own color, as on canvas
        let isExpandedContainer = node.isContainer && !node.isCollapsed
        let finalFillColor = isTextNote
            ? nsFill.withAlphaComponent(isExpandedContainer ? 0.42 : 0.88).cgColor
            : (isExpandedContainer ? nsFill.withAlphaComponent(0.18).cgColor : nsFill.cgColor)
        let finalStrokeColor = isTextNote ? nsStroke.withAlphaComponent(0.40).cgColor : (node.isContainer ? nsStroke.withAlphaComponent(0.75).cgColor : nsStroke.cgColor)
        let finalStrokeWidth: CGFloat = isTextNote ? 0.75 : max(1.75, node.strokeWidth)

        context.setFillColor(finalFillColor)
        context.setStrokeColor(finalStrokeColor)
        context.setLineWidth(finalStrokeWidth)

        let path: CGPath
        switch node.shape {
        case .roundedRect:
            let cr: CGFloat = node.isContainer ? 18 : 14
            path = CGPath(roundedRect: rect, cornerWidth: cr, cornerHeight: cr, transform: nil)
        case .ellipse:
            path = CGPath(ellipseIn: rect, transform: nil)
        case .capsule:
            let cr = min(rect.width, rect.height) / 2.0
            path = CGPath(roundedRect: rect, cornerWidth: cr, cornerHeight: cr, transform: nil)
        case .rectangle:
            if isTextNote {
                path = CGPath(roundedRect: rect, cornerWidth: 2, cornerHeight: 2, transform: nil)
            } else {
                path = CGPath(rect: rect, transform: nil)
            }
        case .diamond:
            let mPath = CGMutablePath()
            mPath.move(to: CGPoint(x: rect.midX, y: rect.minY))
            mPath.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            mPath.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            mPath.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
            mPath.closeSubpath()
            path = mPath
        }

        context.addPath(path)
        context.fillPath()

        if isExpandedContainer {
            let bandH = ContainmentEngine.headerBandHeight(for: node)
            context.saveGState()
            context.addPath(path)
            context.clip()
            context.setFillColor(isTextNote ? nsFill.withAlphaComponent(0.88).cgColor : nsFill.cgColor)
            context.fill(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: min(bandH, rect.height)))
            context.restoreGState()
        }

        context.addPath(path)
        context.strokePath()

        if isTextNote {
            // Draw flush 2.5pt hairline left accent strip
            context.saveGState()
            context.addPath(path)
            context.clip()
            context.setFillColor(nsStroke.withAlphaComponent(0.55).cgColor)
            context.fill(CGRect(x: rect.minX, y: rect.minY, width: 2.5, height: rect.height))
            context.restoreGState()
        }

        // 1. Concept Container Header Bar, Title & Badge
        if node.isContainer && !node.isCollapsed && !isTextNote {
            let headerH = ContainmentEngine.headerBandHeight(for: node) // the band drawn above, so the title sits in its middle

            // Header Title
            let textColor = NSColor(hex: node.textColorHex) ?? NSColor(calibratedRed: 0.12, green: 0.16, blue: 0.24, alpha: 1.0)
            let pStyle = NSMutableParagraphStyle()
            pStyle.alignment = .left
            pStyle.lineBreakMode = .byTruncatingTail
            let font = NSFont.systemFont(ofSize: CGFloat(node.fontSize), weight: .bold)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: textColor,
                .paragraphStyle: pStyle
            ]
            let str = NSAttributedString(string: node.label, attributes: attrs)
            let badgeReserve: CGFloat = node.childIDs.isEmpty ? 16.0 : 48.0
            let titleW = max(20.0, rect.width - 24.0 - badgeReserve)
            let titleH = str.boundingRect(with: CGSize(width: titleW, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading]).height
            let titleRect = CGRect(
                x: rect.minX + 12.0,
                y: rect.minY + (headerH - titleH) / 2.0,
                width: titleW,
                height: titleH
            )
            let graphicsContext = NSGraphicsContext(cgContext: context, flipped: true)
            let old = NSGraphicsContext.current
            NSGraphicsContext.current = graphicsContext
            str.draw(with: titleRect, options: [.usesLineFragmentOrigin, .usesFontLeading])

            // Child Count Badge (Option C: clean minimal count pill)
            if !node.childIDs.isEmpty {
                drawChildCountBadge(count: node.childIDs.count, in: rect, headerH: headerH, color: textColor.withAlphaComponent(0.75), context: context)
            }

            // No hairline: the edge of the colored header band (drawn with the fill) separates header from body

            NSGraphicsContext.current = old
            return
        }

        // 2. Text Note (Standalone OR Text Note Container: Top-Left Aligned, Apple Notes Markdown Hierarchy, Clean Word Wrapping)
        if isTextNote {
            guard !node.label.isEmpty else { return }
            let textColor = NSColor(hex: node.textColorHex) ?? NSColor(calibratedRed: 0.44, green: 0.25, blue: 0.07, alpha: 1.0)
            let hPad: CGFloat = 8.0
            let baseW = max(20.0, rect.width - hPad * 2.0)
            let lines = node.label.components(separatedBy: "\n")
            var currY = rect.minY + 6.0

            let graphicsContext = NSGraphicsContext(cgContext: context, flipped: true)
            let old = NSGraphicsContext.current
            NSGraphicsContext.current = graphicsContext

            let options: NSString.DrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]

            if node.isContainer && node.isCollapsed {
                // Collapsed Text Note Container: draw single title line and count pill
                let firstLine = lines.first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) ?? node.label
                let font = NSFont.systemFont(ofSize: CGFloat(node.fontSize), weight: .bold)
                let pStyle = NSMutableParagraphStyle()
                pStyle.alignment = .left
                pStyle.lineBreakMode = .byTruncatingTail
                let attr = NSAttributedString(string: firstLine.strippedFormattingPrefix, attributes: [.font: font, .foregroundColor: textColor, .paragraphStyle: pStyle])
                let lineRect = CGRect(x: rect.minX + hPad + 14.0, y: rect.minY + (rect.height - font.pointSize * 1.3) / 2.0, width: rect.width - hPad * 2.0 - 50.0, height: font.pointSize * 1.3)
                attr.draw(with: lineRect, options: [.usesLineFragmentOrigin, .usesFontLeading])

                // Draw child count badge pill
                if !node.childIDs.isEmpty {
                    drawChildCountBadge(count: node.childIDs.count, in: rect, headerH: rect.height, context: context)
                }
                NSGraphicsContext.current = old
                return
            }

            for (index, line) in lines.enumerated() {
                if line.isEmpty {
                    currY += 12.0
                    continue
                }
                let lineMaxW = (index == 0 && node.isContainer) ? max(20.0, baseW - 44.0) : baseW
                let (lineFont, displayLine) = parseNoteLine(line: line, baseFontSize: CGFloat(node.fontSize))
                let pStyle = NSMutableParagraphStyle()
                pStyle.alignment = .left
                pStyle.lineBreakMode = .byWordWrapping
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: lineFont,
                    .foregroundColor: textColor,
                    .paragraphStyle: pStyle
                ]
                let attrStr = NSAttributedString(string: displayLine, attributes: attrs)
                let measured = attrStr.boundingRect(with: CGSize(width: lineMaxW, height: .greatestFiniteMagnitude), options: options)
                let lineH = ceil(measured.height)
                let lineRect = CGRect(x: rect.minX + hPad, y: currY, width: lineMaxW, height: lineH)
                attrStr.draw(with: lineRect, options: options)
                currY += lineH + 3.0
            }

            // If Text Note Container, draw top-right count pill and subtle hairline divider
            if node.isContainer {
                if !node.childIDs.isEmpty {
                    drawChildCountBadge(count: node.childIDs.count, in: rect, headerH: 26.0, context: context)
                }

                // Draw hairline divider line
                let dividerY = currY + 5.0
                context.setStrokeColor(textColor.withAlphaComponent(0.18).cgColor)
                context.setLineWidth(0.75)
                context.beginPath()
                context.move(to: CGPoint(x: rect.minX + 8.0, y: dividerY))
                context.addLine(to: CGPoint(x: rect.maxX - 8.0, y: dividerY))
                context.strokePath()
            }

            NSGraphicsContext.current = old
            return
        }

        // 3. Concept Node (Clean, Bold, Word-Wrapped, Vertically Centered)
        guard !node.label.isEmpty else { return }
        let cleanConceptText = node.label.components(separatedBy: "\n")
            .map { $0.strippedFormattingPrefix }
            .joined(separator: "\n")

        let textColor = NSColor(hex: node.textColorHex) ?? NSColor(calibratedRed: 0.12, green: 0.16, blue: 0.24, alpha: 1.0)
        let font = NSFont.systemFont(ofSize: CGFloat(node.fontSize), weight: .bold)

        let pStyle = NSMutableParagraphStyle()
        pStyle.alignment = .center
        pStyle.lineBreakMode = .byWordWrapping

        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: textColor,
            .paragraphStyle: pStyle
        ]
        let attrStr = NSAttributedString(string: cleanConceptText, attributes: attrs)

        let hPad: CGFloat = (node.shape == .capsule || node.shape == .ellipse) ? 14.0 : (node.shape == .diamond ? rect.width * 0.16 : 8.0)
        let maxW = max(20.0, rect.width - hPad * 2.0)
        let options: NSString.DrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]
        let measured = attrStr.boundingRect(with: CGSize(width: maxW, height: .greatestFiniteMagnitude), options: options)
        let textH = ceil(measured.height)

        // Label and note are centered as one block, as on the canvas
        let noteH = node.notes.isEmpty ? 0 : ceil(NSAttributedString(string: node.notes, attributes: [.font: NSFont.systemFont(ofSize: 10)])
            .boundingRect(with: CGSize(width: maxW, height: .greatestFiniteMagnitude), options: options).height) + 2.0
        let textY: CGFloat
        if textH + noteH < rect.height - 8.0 {
            textY = rect.midY - (textH + noteH) / 2.0
        } else {
            textY = rect.minY + 4.0
        }

        let textRect = CGRect(x: rect.minX + hPad, y: textY, width: maxW, height: textH)

        let graphicsContext = NSGraphicsContext(cgContext: context, flipped: true)
        let old = NSGraphicsContext.current
        NSGraphicsContext.current = graphicsContext
        attrStr.draw(with: textRect, options: options)

        // Secondary notes if present
        if !node.notes.isEmpty {
            let notesFont = NSFont.systemFont(ofSize: 10, weight: .regular)
            let nStyle = NSMutableParagraphStyle()
            nStyle.alignment = .center
            nStyle.lineBreakMode = .byWordWrapping
            let notesAttrs: [NSAttributedString.Key: Any] = [
                .font: notesFont,
                .foregroundColor: textColor.withAlphaComponent(0.75),
                .paragraphStyle: nStyle
            ]
            let notesStr = NSAttributedString(string: node.notes, attributes: notesAttrs)
            let notesMeasured = notesStr.boundingRect(with: CGSize(width: maxW, height: .greatestFiniteMagnitude), options: options)
            let notesRect = CGRect(
                x: rect.minX + hPad,
                y: min(rect.maxY - notesMeasured.height - 3.0, textRect.maxY + 2.0),
                width: maxW,
                height: ceil(notesMeasured.height)
            )
            notesStr.draw(with: notesRect, options: options)
        }
        NSGraphicsContext.current = old
    }

    private static func parseNoteLine(line: String, baseFontSize: CGFloat) -> (NSFont, String) {
        if line.hasPrefix("# ") {
            let text = String(line.dropFirst(2))
            return (NSFont.systemFont(ofSize: GeometryMath.noteFontSize(for: .heading1, base: baseFontSize), weight: .bold), text)
        } else if line.hasPrefix("## ") {
            let text = String(line.dropFirst(3))
            return (NSFont.systemFont(ofSize: GeometryMath.noteFontSize(for: .heading2, base: baseFontSize), weight: .semibold), text)
        } else if line.hasPrefix("• ") {
            return (NSFont.systemFont(ofSize: baseFontSize, weight: .regular), line)
        } else if let _ = line.range(of: #"^\d+\.\s+"#, options: .regularExpression) {
            return (NSFont.systemFont(ofSize: baseFontSize, weight: .regular), line)
        } else {
            return (NSFont.systemFont(ofSize: baseFontSize, weight: .regular), line)
        }
    }

    // MARK: - Markdown Outline (LiteVUE Outline format)

    /// The map as an indented Markdown outline: containers hold their children, notes follow as `>`
    /// lines, attached links as `<url>`, and connections are listed as `A -> B : label`.
    /// Reading order is top-to-bottom, then left-to-right. Written in the LiteVUE Outline format
    /// (requirements/SPECIAL_NESTED_SCALE_AND_SIZE_LEVELS_DESIGN.md §5.1), so people and AI can read it.
    public static func markdownOutline(for document: DocumentModel) -> String {
        func readingOrder(_ ids: [UUID]) -> [UUID] {
            ids.filter { document.nodes[$0] != nil }.sorted {
                let a = document.nodes[$0]!, b = document.nodes[$1]!
                return (a.y, a.x) < (b.y, b.x)
            }
        }
        func firstLine(_ node: NodeModel) -> String {
            node.label.components(separatedBy: "\n").first.map { $0.strippedFormattingPrefix }?
                .trimmingCharacters(in: .whitespaces) ?? ""
        }
        // A name that appears twice is written as Parent/Name so links stay unambiguous
        var nameCount: [String: Int] = [:]
        for node in document.nodes.values { nameCount[firstLine(node), default: 0] += 1 }
        func reference(_ id: UUID) -> String {
            guard let node = document.nodes[id] else { return "?" }
            let name = firstLine(node)
            if (nameCount[name] ?? 0) > 1, let p = node.parentID, let parent = document.nodes[p] {
                return firstLine(parent) + "/" + name
            }
            return name
        }

        var out = "# \(document.title)\n\n"
        var visited = Set<UUID>()
        func write(_ id: UUID, depth: Int) {
            guard !visited.contains(id), let node = document.nodes[id] else { return }
            visited.insert(id)
            let indent = String(repeating: "  ", count: depth)
            var line = indent + "- " + firstLine(node)
            if let url = node.resourceURL?.absoluteString ?? node.resource { line += " <\(url)>" }
            out += line + "\n"
            let extraLines = node.label.components(separatedBy: "\n").dropFirst()
                .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            for text in extraLines + (node.notes.isEmpty ? [] : node.notes.components(separatedBy: "\n")) {
                out += indent + "  > " + text + "\n"
            }
            for child in readingOrder(node.childIDs.filter { document.nodes[$0]?.parentID == id }) {
                write(child, depth: depth + 1)
            }
        }
        let roots = document.nodes.values.filter { $0.parentID == nil || document.nodes[$0.parentID!] == nil }.map(\.id)
        for id in readingOrder(roots) { write(id, depth: 0) }

        let links = document.linkOrder.compactMap { document.links[$0] }
        if !links.isEmpty {
            out += "\n## Links\n\n"
            for link in links {
                let arrow: String
                switch link.arrowState {
                case .both: arrow = "<->"
                case .none: arrow = "--"
                case .source: arrow = "<-"
                default: arrow = "->"
                }
                var line = "\(reference(link.sourceNodeID)) \(arrow) \(reference(link.targetNodeID))"
                let label = link.label.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
                if !label.isEmpty { line += " : " + label }
                out += line + "\n"
            }
        }
        return out
    }

}
