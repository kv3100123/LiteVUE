import SwiftUI

/// The glow of the selected units, on its own layer under the links so that arrow tips stay visible: a light gap, a
/// blue ring and one blur. Its strength follows `CanvasViewModel.selectionCrowding`; it never gets smaller on screen
/// when zooming out. It draws nothing inside the unit's own outline, so open boxes keep their colours.
struct SelectionGlowView: View {
    let node: NodeModel
    /// 0 = calm surroundings, 1 = crowded.
    let crowding: CGFloat
    let zoom: CGFloat

    var body: some View {
        let rect = node.effectiveRect, size = CGSize(width: rect.width * zoom, height: rect.height * zoom)
        let u = max(1, min(zoom, 2)), gap = 2.5 * u, ring = (1.6 + 1.8 * crowding) * u
        let outline = NodeOutline(node: node, zoom: zoom, outset: 0)
        ZStack {
            NodeOutline(node: node, zoom: zoom, outset: gap + ring)
                .fill(Color.blue)
                .shadow(color: Color.blue.opacity(0.55 + 0.45 * crowding), radius: (8 + 14 * crowding) * u)
            NodeOutline(node: node, zoom: zoom, outset: gap)
                .fill(Color(NSColor.windowBackgroundColor))
        }
        .frame(width: size.width, height: size.height)
        .clipShape(Outside(outline: outline, reach: 80 * u), style: FillStyle(eoFill: true))
        .offset(x: rect.minX * zoom, y: rect.minY * zoom)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Everything around an outline, but not what is inside it.
    private struct Outside: Shape {
        let outline: NodeOutline
        let reach: CGFloat
        func path(in rect: CGRect) -> Path {
            var path = Path(rect.insetBy(dx: -reach, dy: -reach))
            path.addPath(outline.path(in: rect))
            return path
        }
    }
}

/// The outline `NodeView` draws for a unit, moved outwards by `outset`.
private struct NodeOutline: Shape {
    let node: NodeModel
    let zoom: CGFloat
    let outset: CGFloat

    func path(in rect: CGRect) -> Path {
        let box = rect.insetBy(dx: -outset, dy: -outset)
        func rounded(_ radius: CGFloat) -> Path {
            Path(roundedRect: box, cornerRadius: min(radius * zoom + outset, min(box.width, box.height) / 2))
        }
        if node.isContainer { return rounded(node.isTextNote ? 2 : 18) }
        switch node.shape {
        case .roundedRect: return rounded(14)
        case .rectangle: return rounded(2)
        case .ellipse: return Ellipse().path(in: box)
        case .capsule: return Capsule().path(in: box)
        case .diamond:
            // The sides move outwards by `outset`, so the corners move further
            let side = hypot(rect.width, rect.height)
            return DiamondShape().path(in: rect.insetBy(dx: -outset * side / max(rect.height, 1), dy: -outset * side / max(rect.width, 1)))
        }
    }
}
