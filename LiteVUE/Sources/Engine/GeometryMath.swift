import Foundation
import CoreGraphics
#if canImport(AppKit)
import AppKit
#endif

// MARK: - Vector & Point Extensions

public extension CGPoint {
    static func + (lhs: CGPoint, rhs: CGPoint) -> CGPoint {
        CGPoint(x: lhs.x + rhs.x, y: lhs.y + rhs.y)
    }

    static func - (lhs: CGPoint, rhs: CGPoint) -> CGPoint {
        CGPoint(x: lhs.x - rhs.x, y: lhs.y - rhs.y)
    }

    static func * (lhs: CGPoint, rhs: CGFloat) -> CGPoint {
        CGPoint(x: lhs.x * rhs, y: lhs.y * rhs)
    }

    static func / (lhs: CGPoint, rhs: CGFloat) -> CGPoint {
        CGPoint(x: lhs.x / rhs, y: lhs.y / rhs)
    }

    func distance(to other: CGPoint) -> CGFloat {
        hypot(x - other.x, y - other.y)
    }

    var length: CGFloat {
        hypot(x, y)
    }

    var normalized: CGPoint {
        let len = length
        guard len > 0.0001 else { return .zero }
        return CGPoint(x: x / len, y: y / len)
    }

    func lerp(to other: CGPoint, t: CGFloat) -> CGPoint {
        CGPoint(x: x + (other.x - x) * t, y: y + (other.y - y) * t)
    }
}

// MARK: - Cubic Bezier Curve Math

public struct CubicBezier: Sendable {
    public var p0: CGPoint // Start anchor
    public var p1: CGPoint // Control point 1
    public var p2: CGPoint // Control point 2
    public var p3: CGPoint // End anchor

    public init(p0: CGPoint, p1: CGPoint, p2: CGPoint, p3: CGPoint) {
        self.p0 = p0
        self.p1 = p1
        self.p2 = p2
        self.p3 = p3
    }

    /// Evaluates point on cubic Bezier curve at parameter t in [0, 1]
    public func point(at t: CGFloat) -> CGPoint {
        let u = 1.0 - t
        let tt = t * t
        let uu = u * u
        let uuu = uu * u
        let ttt = tt * t

        // B(t) = (1-t)^3*P0 + 3(1-t)^2*t*P1 + 3(1-t)*t^2*P2 + t^3*P3
        let x = uuu * p0.x + 3 * uu * t * p1.x + 3 * u * tt * p2.x + ttt * p3.x
        let y = uuu * p0.y + 3 * uu * t * p1.y + 3 * u * tt * p2.y + ttt * p3.y
        return CGPoint(x: x, y: y)
    }

    /// Evaluates velocity/tangent vector on curve at parameter t in [0, 1]
    public func tangent(at t: CGFloat) -> CGPoint {
        let u = 1.0 - t
        // B'(t) = 3(1-t)^2*(P1-P0) + 6(1-t)t*(P2-P1) + 3t^2*(P3-P2)
        let c1 = 3 * u * u
        let c2 = 6 * u * t
        let c3 = 3 * t * t

        let dx = c1 * (p1.x - p0.x) + c2 * (p2.x - p1.x) + c3 * (p3.x - p2.x)
        let dy = c1 * (p1.y - p0.y) + c2 * (p2.y - p1.y) + c3 * (p3.y - p2.y)
        return CGPoint(x: dx, y: dy).normalized
    }

    /// Computes normal vector (perpendicular to tangent)
    public func normal(at t: CGFloat) -> CGPoint {
        let tan = tangent(at: t)
        return CGPoint(x: -tan.y, y: tan.x)
    }

    /// Approximates arc length using piecewise linear integration
    public func approximateLength(subdivisions: Int = 20) -> CGFloat {
        var total: CGFloat = 0.0
        var prev = p0
        for i in 1...subdivisions {
            let t = CGFloat(i) / CGFloat(subdivisions)
            let curr = point(at: t)
            total += prev.distance(to: curr)
            prev = curr
        }
        return total
    }

    /// Computes minimum distance from a point to the cubic Bezier curve
    public func distance(to pt: CGPoint, samples: Int = 30) -> CGFloat {
        var minDistance: CGFloat = .infinity
        var prev = point(at: 0)
        for i in 1...samples {
            let t = CGFloat(i) / CGFloat(samples)
            let curr = point(at: t)
            let segDist = distanceToSegment(p: pt, a: prev, b: curr)
            if segDist < minDistance {
                minDistance = segDist
            }
            prev = curr
        }
        return minDistance
    }

    private func distanceToSegment(p: CGPoint, a: CGPoint, b: CGPoint) -> CGFloat {
        let ab = b - a
        let ap = p - a
        let abLenSq = ab.x * ab.x + ab.y * ab.y
        if abLenSq < 0.0001 { return p.distance(to: a) }
        let t = max(0, min(1, (ap.x * ab.x + ap.y * ab.y) / abLenSq))
        let proj = a + ab * t
        return p.distance(to: proj)
    }

    /// Auto-computes smooth default curvature control points between two endpoints
    public static func defaultCurvature(from start: CGPoint, to end: CGPoint, curvatureOffset: CGFloat = 0.0) -> (p1: CGPoint, p2: CGPoint) {
        let delta = end - start
        let norm = CGPoint(x: -delta.y, y: delta.x).normalized

        let offset = norm * curvatureOffset
        let p1 = start.lerp(to: end, t: 0.33) + offset
        let p2 = start.lerp(to: end, t: 0.66) + offset
        return (p1, p2)
    }

    /// Computes the parameter t along a cubic Bezier connector spline for placing the link label.
    /// Bounded by the Golden Ratio (0.382 to 0.618, with limit ratio 1.618), centered at 0.500 when straight.
    public static func goldenLabelParameter(curvatureOffset: CGFloat, basePosition: CGFloat = 0.5) -> CGFloat {
        GeometryMath.goldenLabelParameter(curvatureOffset: curvatureOffset, basePosition: basePosition)
    }
}

// MARK: - Node Shape & Boundary Intersections (Ray-Casting)

public enum NodeShapeType: String, Codable, Sendable, CaseIterable {
    case rectangle
    case roundedRect
    case ellipse
    case diamond
    case capsule
}

public struct GeometryMath {
    /// Finds the exact intersection point where a ray from node center toward targetPoint exits the node boundary.
    public static func perimeterIntersection(
        nodeRect: CGRect,
        shape: NodeShapeType,
        targetPoint: CGPoint,
        cornerRadius: CGFloat? = nil
    ) -> CGPoint {
        let center = CGPoint(x: nodeRect.midX, y: nodeRect.midY)
        let ray = targetPoint - center
        guard ray.length > 0.001 else { return center }

        switch shape {
        case .ellipse:
            return ellipseIntersection(center: center, a: nodeRect.width / 2.0, b: nodeRect.height / 2.0, ray: ray)
        case .diamond:
            return diamondIntersection(rect: nodeRect, center: center, target: targetPoint)
        case .rectangle:
            return rectIntersection(rect: nodeRect, center: center, target: targetPoint)
        case .roundedRect:
            return roundedRectIntersection(rect: nodeRect, radius: cornerRadius ?? 14.0, center: center, target: targetPoint)
        case .capsule:
            return roundedRectIntersection(rect: nodeRect, radius: min(nodeRect.width, nodeRect.height) / 2.0, center: center, target: targetPoint)
        }
    }

    /// Link attachment point on the outline a node is actually drawn with. Mirrors NodeView:
    /// concept containers always render as an 18pt rounded rect, whatever their `shape` says,
    /// and collapsed containers use their reduced `effectiveRect`.
    public static func linkAnchor(for node: NodeModel, toward point: CGPoint) -> CGPoint {
        let rect = node.effectiveRect
        if node.isContainer {
            if node.isTextNote && node.shape == .rectangle {
                return perimeterIntersection(nodeRect: rect, shape: .rectangle, targetPoint: point)
            }
            return perimeterIntersection(nodeRect: rect, shape: .roundedRect, targetPoint: point, cornerRadius: 18.0)
        }
        return perimeterIntersection(nodeRect: rect, shape: node.shape, targetPoint: point)
    }

    /// Accurate point-in-shape testing for all NodeShapeTypes
    public static func contains(point: CGPoint, in node: NodeModel) -> Bool {
        let r = node.effectiveRect
        guard r.contains(point) else { return false }

        switch node.shape {
        case .rectangle:
            return true
        case .roundedRect:
            let radius: CGFloat = 14.0
            // Check if point is in corner regions
            let inLeft = point.x < (r.minX + radius)
            let inRight = point.x > (r.maxX - radius)
            let inTop = point.y < (r.minY + radius)
            let inBottom = point.y > (r.maxY - radius)

            if inLeft && inTop {
                return hypot(point.x - (r.minX + radius), point.y - (r.minY + radius)) <= radius
            } else if inRight && inTop {
                return hypot(point.x - (r.maxX - radius), point.y - (r.minY + radius)) <= radius
            } else if inLeft && inBottom {
                return hypot(point.x - (r.minX + radius), point.y - (r.maxY - radius)) <= radius
            } else if inRight && inBottom {
                return hypot(point.x - (r.maxX - radius), point.y - (r.maxY - radius)) <= radius
            }
            return true
        case .ellipse:
            let rx = r.width / 2.0
            let ry = r.height / 2.0
            guard rx > 0 && ry > 0 else { return false }
            let dx = (point.x - r.midX) / rx
            let dy = (point.y - r.midY) / ry
            return (dx * dx + dy * dy) <= 1.0
        case .diamond:
            let halfW = r.width / 2.0
            let halfH = r.height / 2.0
            guard halfW > 0 && halfH > 0 else { return false }
            return (abs(point.x - r.midX) / halfW + abs(point.y - r.midY) / halfH) <= 1.0
        case .capsule:
            let radius = min(r.width, r.height) / 2.0
            if r.width >= r.height {
                // Horizontal capsule: two semicircles on left and right
                if point.x < (r.minX + radius) {
                    return hypot(point.x - (r.minX + radius), point.y - r.midY) <= radius
                } else if point.x > (r.maxX - radius) {
                    return hypot(point.x - (r.maxX - radius), point.y - r.midY) <= radius
                }
                return true
            } else {
                // Vertical capsule: two semicircles on top and bottom
                if point.y < (r.minY + radius) {
                    return hypot(point.x - r.midX, point.y - (r.minY + radius)) <= radius
                } else if point.y > (r.maxY - radius) {
                    return hypot(point.x - r.midX, point.y - (r.maxY - radius)) <= radius
                }
                return true
            }
        }
    }

    /// Analytical ray-ellipse intersection
    private static func ellipseIntersection(center: CGPoint, a: CGFloat, b: CGFloat, ray: CGPoint) -> CGPoint {
        guard a > 0 && b > 0 else { return center }
        let angle = atan2(ray.y, ray.x)
        let cosA = cos(angle)
        let sinA = sin(angle)
        let r = (a * b) / sqrt(b * b * cosA * cosA + a * a * sinA * sinA)
        return CGPoint(x: center.x + r * cosA, y: center.y + r * sinA)
    }

    /// Ray-box intersection (Liang-Barsky slab algorithm)
    private static func rectIntersection(rect: CGRect, center: CGPoint, target: CGPoint) -> CGPoint {
        let dx = target.x - center.x
        let dy = target.y - center.y
        guard abs(dx) > 0.0001 || abs(dy) > 0.0001 else { return center }

        let halfW = rect.width / 2.0
        let halfH = rect.height / 2.0

        let scaleX = halfW / abs(dx)
        let scaleY = halfH / abs(dy)
        let scale = min(scaleX, scaleY)

        return CGPoint(x: center.x + dx * scale, y: center.y + dy * scale)
    }

    /// Ray vs rounded rectangle: the plain box hit unless it lands in a corner zone, where the ray
    /// exits through the corner arc instead (otherwise links stop short of the visible outline).
    private static func roundedRectIntersection(rect: CGRect, radius: CGFloat, center: CGPoint, target: CGPoint) -> CGPoint {
        let boxHit = rectIntersection(rect: rect, center: center, target: target)
        let r = max(0.0, min(radius, rect.width / 2.0, rect.height / 2.0))
        guard r > 0.0 else { return boxHit }

        let inCornerZone = abs(boxHit.x - center.x) > rect.width / 2.0 - r &&
                           abs(boxHit.y - center.y) > rect.height / 2.0 - r
        guard inCornerZone else { return boxHit }

        let arcCenter = CGPoint(
            x: boxHit.x > center.x ? rect.maxX - r : rect.minX + r,
            y: boxHit.y > center.y ? rect.maxY - r : rect.minY + r
        )
        let dir = (target - center).normalized
        let toCenter = center - arcCenter
        let b = toCenter.x * dir.x + toCenter.y * dir.y
        let c = toCenter.x * toCenter.x + toCenter.y * toCenter.y - r * r
        let discriminant = b * b - c
        guard discriminant >= 0.0 else { return boxHit }
        return center + dir * (-b + sqrt(discriminant))
    }

    /// Ray-diamond intersection
    private static func diamondIntersection(rect: CGRect, center: CGPoint, target: CGPoint) -> CGPoint {
        let top = CGPoint(x: rect.midX, y: rect.minY)
        let right = CGPoint(x: rect.maxX, y: rect.midY)
        let bottom = CGPoint(x: rect.midX, y: rect.maxY)
        let left = CGPoint(x: rect.minX, y: rect.midY)

        // Extend past the outline so a target inside the diamond (overlapping nodes) still hits an edge.
        let farPoint = center + (target - center).normalized * (rect.width + rect.height)

        let segments = [(top, right), (right, bottom), (bottom, left), (left, top)]
        for (p1, p2) in segments {
            if let hit = lineSegmentIntersection(p1: center, p2: farPoint, p3: p1, p4: p2) {
                return hit
            }
        }
        return rectIntersection(rect: rect, center: center, target: target)
    }

    /// Computes 2D segment-segment intersection
    public static func lineSegmentIntersection(p1: CGPoint, p2: CGPoint, p3: CGPoint, p4: CGPoint) -> CGPoint? {
        let d = (p2.x - p1.x) * (p4.y - p3.y) - (p2.y - p1.y) * (p4.x - p3.x)
        guard abs(d) > 0.00001 else { return nil }

        let u = ((p3.x - p1.x) * (p4.y - p3.y) - (p3.y - p1.y) * (p4.x - p3.x)) / d
        let v = ((p3.x - p1.x) * (p2.y - p1.y) - (p3.y - p1.y) * (p2.x - p1.x)) / d

        if u >= 0.0 && u <= 1.0 && v >= 0.0 && v <= 1.0 {
            return CGPoint(x: p1.x + u * (p2.x - p1.x), y: p1.y + u * (p2.y - p1.y))
        }
        return nil
    }

    /// Rebalances all links between two nodes into distinct, non-overlapping lanes.
    /// Uses canonical endpoint orientation to ensure back-and-forth links bow symmetrically
    /// and never overlap, even if created repeatedly.
    public static func rebalanceLinkBundle(
        nodeAID: UUID,
        nodeBID: UUID,
        in document: inout DocumentModel,
        laneSpacing: CGFloat = 36.0
    ) {
        guard nodeAID != nodeBID else { return }

        // Find all links between these two nodes in stable document.linkOrder
        let bundleLinkIDs = document.linkOrder.filter { id in
            guard let link = document.links[id] else { return false }
            return (link.sourceNodeID == nodeAID && link.targetNodeID == nodeBID) ||
                   (link.sourceNodeID == nodeBID && link.targetNodeID == nodeAID)
        }

        guard !bundleLinkIDs.isEmpty else { return }

        // If only 1 link and it was never shaped by hand, make it straight
        if bundleLinkIDs.count == 1 {
            let id = bundleLinkIDs[0]
            if var link = document.links[id], link.usesAutomaticCurvature {
                link.curvatureOffset = 0.0
                document.links[id] = link
            }
            return
        }

        // Canonical axis: node1 is alphabetically smaller UUID, node2 is larger
        let canonicalNode1 = nodeAID.uuidString < nodeBID.uuidString ? nodeAID : nodeBID

        // Only auto-routed links take a lane; curves the user shaped by hand stay exactly as drawn
        let autoLinks = bundleLinkIDs.filter { document.links[$0]?.usesAutomaticCurvature == true }

        let k = autoLinks.count
        guard k > 0 else { return }

        for (i, linkID) in autoLinks.enumerated() {
            guard var link = document.links[linkID] else { continue }
            // Assign canonical lane offset centered around 0
            // For k = 2: [-35, +35] (clean symmetric dual lanes)
            let laneOffset: CGFloat
            if k == 2 {
                laneOffset = (i == 0 ? -35.0 : 35.0)
            } else {
                laneOffset = (CGFloat(i) - CGFloat(k - 1) / 2.0) * laneSpacing
            }

            // If link direction is canonical (node1 -> node2), offset is +laneOffset
            // If link direction is reversed (node2 -> node1), local normal is inverted,
            // so local curvature must be -laneOffset to bow into the same physical lane!
            let isForward = (link.sourceNodeID == canonicalNode1)
            link.curvatureOffset = isForward ? laneOffset : -laneOffset
            document.links[linkID] = link
        }
    }

    /// Computes the parameter t along a cubic Bezier connector spline for placing the link label.
    /// Invariance:
    /// - Straight line (curvatureOffset = 0): returns exact midpoint 0.500.
    /// - Positive curvature (bending left): shifts monotonically toward the golden section (0.618),
    ///   smoothly placing the label along the curve such that the apex handle dot remains to the left of the label box.
    /// - Negative curvature (bending right): shifts monotonically toward the conjugate golden section (0.382),
    ///   smoothly placing the label along the curve such that the apex handle dot remains to the right of the label box.
    /// - Limit ratio: The asymptotic limit bounds the segment division to the Golden Ratio Phi = 1.618 (0.618 / 0.382 = 1.618).
    /// - Fully 360-degree rotationally invariant because it operates along the intrinsic spline parameter t.
    public static func goldenLabelParameter(curvatureOffset: CGFloat, basePosition: CGFloat = 0.5) -> CGFloat {
        guard basePosition == 0.5 else {
            return basePosition
        }
        let k = tanh(curvatureOffset / 50.0)
        let delta = 0.118 * k
        return 0.500 + delta
    }

    /// Computes the layout size needed for a link label (accommodating single-line or multi-line text).
    /// Width of the widest line of `text` in the bold system font (container titles).
    public static func boldTextLineWidth(_ text: String, fontSize: CGFloat) -> CGFloat {
        let lines = text.components(separatedBy: "\n")
        #if canImport(AppKit)
        let font = NSFont.systemFont(ofSize: fontSize, weight: .bold)
        return lines.map { ceil(($0 as NSString).size(withAttributes: [.font: font]).width) }.max() ?? 0
        #else
        return CGFloat(lines.map { $0.count }.max() ?? 0) * fontSize * 0.62
        #endif
    }

    public static func linkLabelSize(for label: String, fontSize: CGFloat = 11.0) -> CGSize {
        guard !label.isEmpty else {
            return CGSize(width: 56.0, height: 26.0)
        }
        let lines = label.components(separatedBy: "\n")
        #if canImport(AppKit)
        let font = NSFont.systemFont(ofSize: fontSize, weight: .semibold)
        let attrs: [NSAttributedString.Key: Any] = [.font: font]
        var maxLineWidth: CGFloat = 0.0
        for line in lines {
            let width = (line as NSString).size(withAttributes: attrs).width
            if width > maxLineWidth {
                maxLineWidth = width
            }
        }
        let lineHeight = max(font.ascender - font.descender + font.leading, 15.0)
        #else
        var maxLineWidth: CGFloat = 0.0
        for line in lines {
            let width = CGFloat(line.count) * (fontSize * 0.62)
            if width > maxLineWidth {
                maxLineWidth = width
            }
        }
        let lineHeight = fontSize * 1.35
        #endif
        let textHeight = CGFloat(lines.count) * lineHeight
        let totalWidth = max(maxLineWidth + 32.0, 56.0)
        let totalHeight = max(textHeight + 12.0, 26.0)
        return CGSize(width: totalWidth, height: totalHeight)
    }

    /// Computes the bounding rectangle for a link label centered at `center`.
    public static func linkLabelRect(center: CGPoint, label: String, fontSize: CGFloat = 11.0) -> CGRect {
        let size = linkLabelSize(for: label, fontSize: fontSize)
        return CGRect(
            x: center.x - size.width / 2.0,
            y: center.y - size.height / 2.0,
            width: size.width,
            height: size.height
        )
    }

    /// Text note typography, one source for canvas, measurement and export. Everything scales with the
    /// note's font (11 pt default): `# ` heading 14/11, `## ` heading 12/11, body and lists 1.0.
    public enum NoteLineRole { case blank, heading1, heading2, bullet, numbered, body }
    public static func noteLineRole(_ line: String) -> NoteLineRole {
        if line.isEmpty { return .blank }
        if line.hasPrefix("# ") { return .heading1 }
        if line.hasPrefix("## ") { return .heading2 }
        if line.hasPrefix("• ") { return .bullet }
        if line.range(of: #"^\d+\.\s+"#, options: .regularExpression) != nil { return .numbered }
        return .body
    }
    public static func noteFontSize(for role: NoteLineRole, base: CGFloat) -> CGFloat {
        switch role {
        case .heading1: return (base * 14.0 / 11.0).rounded()
        case .heading2: return (base * 12.0 / 11.0).rounded()
        default: return base
        }
    }

    /// Computes the unpadded, unconstrained measured text height of a text note's multiline body.
    public static func textNoteMeasuredTextHeight(for label: String, fontSize: CGFloat = 11.0, width: CGFloat = 160.0) -> CGFloat {
        guard !label.isEmpty else { return 18.0 }
        let hPad: CGFloat = 8.0
        let baseAvailableWidth = max(40.0, width - hPad * 2.0)
        let lines = label.components(separatedBy: "\n")
        var totalH: CGFloat = 0.0
        #if canImport(AppKit)
        let options: NSString.DrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]
        for (index, line) in lines.enumerated() {
            let lineScale = fontSize / 11.0
            if line.isEmpty {
                totalH += 14.0 * lineScale
                continue
            }
            var lineWidth = (index == 0) ? max(40.0, baseAvailableWidth - 46.0) : baseAvailableWidth
            let font: NSFont
            let displayLine: String
            if line.hasPrefix("# ") {
                font = NSFont.systemFont(ofSize: noteFontSize(for: .heading1, base: fontSize), weight: .bold)
                displayLine = String(line.dropFirst(2))
            } else if line.hasPrefix("## ") {
                font = NSFont.systemFont(ofSize: noteFontSize(for: .heading2, base: fontSize), weight: .semibold)
                displayLine = String(line.dropFirst(3))
            } else if line.hasPrefix("• ") {
                font = NSFont.systemFont(ofSize: fontSize, weight: .regular)
                displayLine = String(line.dropFirst(2))
                lineWidth = max(30.0, lineWidth - 16.0)
            } else if let match = line.range(of: #"^\d+\.\s+"#, options: .regularExpression) {
                font = NSFont.systemFont(ofSize: fontSize, weight: .regular)
                let numPrefix = String(line[match])
                displayLine = String(line.dropFirst(numPrefix.count))
                lineWidth = max(30.0, lineWidth - 24.0)
            } else {
                font = NSFont.systemFont(ofSize: fontSize, weight: .regular)
                displayLine = line
            }
            let pStyle = NSMutableParagraphStyle()
            pStyle.lineBreakMode = .byWordWrapping
            pStyle.lineSpacing = 2.0
            let attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .paragraphStyle: pStyle
            ]
            let attrStr = NSAttributedString(string: displayLine, attributes: attrs)
            let rect = attrStr.boundingRect(
                with: CGSize(width: lineWidth, height: .greatestFiniteMagnitude),
                options: options
            )
            let lineH = ceil(rect.height)
            totalH += max(15.0 * lineScale, lineH) + 3.0
        }
        #else
        for line in lines {
            let lineH = line.hasPrefix("# ") ? 18.0 : (line.hasPrefix("## ") ? 16.0 : 15.0)
            totalH += lineH + 3.0
        }
        #endif
        return ceil(totalH)
    }

    /// Computes the content height needed to render a text note's full multiline body.
    public static func textNoteContentHeight(for label: String, fontSize: CGFloat = 11.0, width: CGFloat = 160.0) -> CGFloat {
        guard !label.isEmpty else { return 50.0 }
        let totalH = textNoteMeasuredTextHeight(for: label, fontSize: fontSize, width: width)
        let topPad: CGFloat = 6.0
        let bottomPad: CGFloat = 4.0
        return max(50.0, ceil(totalH + topPad + bottomPad))
    }
}

// MARK: - Link Geometry (single source of truth)

/// Everything needed to draw, hit-test or export one link. The canvas, the hit-tester and the
/// export engine must all resolve links here so what is clicked always matches what is drawn.
public struct LinkGeometry: Sendable {
    public let bezier: CubicBezier
    public let labelParameter: CGFloat
    public let labelPoint: CGPoint

    public var start: CGPoint { bezier.p0 }
    public var end: CGPoint { bezier.p3 }
    public var midPoint: CGPoint { bezier.point(at: 0.5) }

    /// True when `inner` sits inside the body (below the header band) of an expanded container.
    private static func enclosesInsideBody(_ container: NodeModel, _ inner: NodeModel) -> Bool {
        guard container.isContainer && !container.isCollapsed else { return false }
        let outer = container.effectiveRect
        guard outer.contains(inner.center) else { return false }
        let headerBottomY = outer.minY + ContainmentEngine.headerBandHeight(for: container)
        return inner.center.y > headerBottomY
    }

    /// Anchor along the bottom edge of an expanded container's header band. Used when the other
    /// endpoint of a link is nested inside that container, so the link connects cleanly to the
    /// container's header instead of shooting past the child to the far outer perimeter.
    private static func containerHeaderAnchor(for container: NodeModel, alignedTo x: CGFloat) -> CGPoint {
        let rect = container.effectiveRect
        let inset = min(18.0, rect.width * 0.25)
        let clampedX = min(max(x, rect.minX + inset), rect.maxX - inset)
        let headerBottomY = rect.minY + ContainmentEngine.headerBandHeight(for: container)
        return CGPoint(x: clampedX, y: headerBottomY)
    }

    public init(link: LinkModel, source: NodeModel, target: NodeModel) {
        let targetEnclosesSource = Self.enclosesInsideBody(target, source)
        let sourceEnclosesTarget = !targetEnclosesSource && Self.enclosesInsideBody(source, target)

        let chordStart: CGPoint
        let chordEnd: CGPoint
        if targetEnclosesSource {
            chordEnd = Self.containerHeaderAnchor(for: target, alignedTo: source.center.x)
            chordStart = GeometryMath.linkAnchor(for: source, toward: chordEnd)
        } else if sourceEnclosesTarget {
            chordStart = Self.containerHeaderAnchor(for: source, alignedTo: target.center.x)
            chordEnd = GeometryMath.linkAnchor(for: target, toward: chordStart)
        } else {
            chordStart = GeometryMath.linkAnchor(for: source, toward: target.center)
            chordEnd = GeometryMath.linkAnchor(for: target, toward: source.center)
        }

        let defaults = CubicBezier.defaultCurvature(from: chordStart, to: chordEnd, curvatureOffset: link.curvatureOffset)
        let p1 = link.controlPoint1 ?? defaults.p1
        let p2 = link.controlPoint2 ?? defaults.p2

        // Curved links leave each node toward their own control point, so links in a bundle fan
        // out along the perimeter instead of stacking their ends and arrowheads on one point.
        let isCurved = abs(link.curvatureOffset) > 0.5 || link.controlPoint1 != nil || link.controlPoint2 != nil
        let p0: CGPoint
        let p3: CGPoint
        if isCurved {
            p0 = sourceEnclosesTarget
                ? Self.containerHeaderAnchor(for: source, alignedTo: p1.x)
                : GeometryMath.linkAnchor(for: source, toward: p1)
            p3 = targetEnclosesSource
                ? Self.containerHeaderAnchor(for: target, alignedTo: p2.x)
                : GeometryMath.linkAnchor(for: target, toward: p2)
        } else {
            p0 = chordStart
            p3 = chordEnd
        }

        bezier = CubicBezier(p0: p0, p1: p1, p2: p2, p3: p3)
        labelParameter = GeometryMath.goldenLabelParameter(curvatureOffset: link.curvatureOffset, basePosition: link.labelPosition)
        labelPoint = bezier.point(at: labelParameter)
    }

    /// Where the curvature handle sits. Normally the curve midpoint, but a straight link's label
    /// is centered there too, so the handle steps aside rather than covering the label.
    public func curvatureHandlePoint(displayLabel: String) -> CGPoint {
        let handleRadius: CGFloat = 13.0
        let mid = midPoint
        let labelRect = GeometryMath.linkLabelRect(center: labelPoint, label: displayLabel)
        guard labelRect.insetBy(dx: -handleRadius, dy: -handleRadius).contains(mid) else { return mid }

        let normal = bezier.normal(at: 0.5)
        let halfExtent = abs(normal.x) * labelRect.width / 2.0 + abs(normal.y) * labelRect.height / 2.0
        return labelPoint - normal * (halfExtent + handleRadius + 2.0)
    }

    /// Where the arrow-direction cycler sits: on the curve just short of the target. On the
    /// perimeter itself it would hide the arrowhead and half of it would sit under the node.
    public var arrowCyclerPoint: CGPoint {
        let length = max(bezier.approximateLength(), 1.0)
        return bezier.point(at: 1.0 - min(0.4, 26.0 / length))
    }
}

// MARK: - 8-Handle Resizing Engine (Tufts VUE Standard)

public enum ResizeHandlePosition: Int, CaseIterable, Identifiable, Sendable {
    case topLeft = 0      // NW (index 0)
    case top = 1          // N  (index 1)
    case topRight = 2     // NE (index 2)
    case right = 3        // E  (index 3)
    case bottomRight = 4  // SE (index 4)
    case bottom = 5       // S  (index 5)
    case bottomLeft = 6   // SW (index 6)
    case left = 7         // W  (index 7)

    public var id: Int { rawValue }

    /// Drawing order: edges first, corners last (on top). Where squares overlap on a small node the corner
    /// wins, in the view (topmost answers) and in `CanvasViewModel.resizeHandle(at:)` (checks in reverse).
    public static let drawOrder: [ResizeHandlePosition] = [.top, .right, .bottom, .left, .topLeft, .topRight, .bottomRight, .bottomLeft]

    public func point(in size: CGSize) -> CGPoint {
        switch self {
        case .topLeft: return CGPoint(x: 0, y: 0)
        case .top: return CGPoint(x: size.width / 2.0, y: 0)
        case .topRight: return CGPoint(x: size.width, y: 0)
        case .right: return CGPoint(x: size.width, y: size.height / 2.0)
        case .bottomRight: return CGPoint(x: size.width, y: size.height)
        case .bottom: return CGPoint(x: size.width / 2.0, y: size.height)
        case .bottomLeft: return CGPoint(x: 0, y: size.height)
        case .left: return CGPoint(x: 0, y: size.height / 2.0)
        }
    }

    public func calculateNewRect(
        initialRect: CGRect,
        delta: CGPoint,
        minWidth: CGFloat = LayoutConstants.minNodeWidth,
        minHeight: CGFloat = LayoutConstants.minNodeHeight
    ) -> CGRect {
        var x = initialRect.origin.x
        var y = initialRect.origin.y
        var w = initialRect.width
        var h = initialRect.height

        switch self {
        case .topLeft:
            w = max(initialRect.width - delta.x, minWidth)
            x = initialRect.maxX - w
            h = max(initialRect.height - delta.y, minHeight)
            y = initialRect.maxY - h
        case .top:
            h = max(initialRect.height - delta.y, minHeight)
            y = initialRect.maxY - h
        case .topRight:
            w = max(initialRect.width + delta.x, minWidth)
            h = max(initialRect.height - delta.y, minHeight)
            y = initialRect.maxY - h
        case .right:
            w = max(initialRect.width + delta.x, minWidth)
        case .bottomRight:
            w = max(initialRect.width + delta.x, minWidth)
            h = max(initialRect.height + delta.y, minHeight)
        case .bottom:
            h = max(initialRect.height + delta.y, minHeight)
        case .bottomLeft:
            w = max(initialRect.width - delta.x, minWidth)
            x = initialRect.maxX - w
            h = max(initialRect.height + delta.y, minHeight)
        case .left:
            w = max(initialRect.width - delta.x, minWidth)
            x = initialRect.maxX - w
        }

        return CGRect(x: x, y: y, width: w, height: h)
    }
}
